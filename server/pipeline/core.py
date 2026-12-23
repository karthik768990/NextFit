"""Shared helpers: config, atomic files, the vision helper process, and model runs in their own process."""
import copy
import hashlib
import ctypes
import json
import os
import select
import shutil
import signal
import subprocess
import threading
import time
from pathlib import Path

import numpy as np
import yaml
from PIL import Image

SERVER = Path(__file__).resolve().parents[1]
HOME = SERVER.parent
LOGS = HOME / "logs"
RUNNERS = SERVER / "pipeline/render/runners"
# model: (runner, env, free GPU memory needed in GiB)
MODELS = {"fashn": ("fashn_vton_masked.py", "fashn-vton", 8), "idm": ("idm_vton.py", "idm-vton", 20),
          "omnitry": ("omnitry.py", "omnitry", 27), "fastfit": ("fastfit.py", "fastfit", 8),
          "sd_upscale": ("sd_upscale.py", "omnitry", 14), "flux_fill": ("flux_fill.py", "omnitry", 27),
          "insert_anything": ("insert_anything.py", "omnitry", 27)}


def log(msg):
    line = f"{time.strftime('%H:%M:%S')} {msg}"
    print(line, flush=True)
    LOGS.mkdir(exist_ok=True)
    with open(LOGS / "pipeline.log", "a") as f:
        f.write(time.strftime("%F ") + line + "\n")


def load_config(overrides=None, path=SERVER / "config/pipeline.yaml"):
    cfg = yaml.safe_load(Path(path).read_text())
    merge(cfg, overrides or {})
    return cfg


def merge(base, extra):
    for k, v in extra.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            merge(base[k], v)
        elif k not in base:
            raise KeyError(f"unknown setting: {k}")
        else:
            base[k] = copy.deepcopy(v)


def digest(*items):
    h = hashlib.sha256()
    for x in items:
        h.update(x.read_bytes() if isinstance(x, Path) else x.tobytes() if isinstance(x, np.ndarray)
                 else json.dumps(x, sort_keys=True, default=str).encode())
        h.update(b"|")
    return h.hexdigest()[:20]


def write_json(path, data):
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_text(json.dumps(data, indent=1))
    os.replace(tmp, path)


def read_rgb(path):
    return np.asarray(Image.open(path).convert("RGB"))


def read_labels(path):
    """A label map or mask as saved: one value per pixel."""
    return np.asarray(Image.open(path))


def save_png(a, path, level=1):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.stem + ".tmp.png")
    Image.fromarray(a).save(tmp, compress_level=level)
    os.replace(tmp, path)
    return path


def free_vram_gib():
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
                         capture_output=True, text=True, timeout=30, check=True).stdout
    return float(out.splitlines()[0]) / 1024


def die_with_parent():
    """Runs in a new child: the kernel kills it when the pipeline dies in any way, so no model is left holding GPU memory."""
    ctypes.CDLL(None).prctl(1, signal.SIGKILL)  # 1 = PR_SET_PDEATHSIG


def wait_for_vram(need, minutes):
    end, said = time.time() + minutes * 60, False
    while (free := free_vram_gib()) < need:
        if time.time() > end:
            raise RuntimeError(f"only {free:.1f} GiB GPU memory free after {minutes} min, need {need}")
        if not said:
            log(f"WAIT {free:.1f} GiB GPU memory free, need {need}")
            said = True
        time.sleep(15)


class Vision:
    """Client for vision_worker.py. A hung or crashed helper is stopped and restarted once per request."""

    def __init__(self, device="cuda"):
        self.p, self.seconds, self.peak, self.device = None, 0.0, 0.0, device

    def start(self):
        LOGS.mkdir(exist_ok=True)
        self.p = subprocess.Popen([SERVER / "envs/vision/.venv/bin/python", SERVER / "pipeline/vision_worker.py"],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(LOGS / "vision_worker.log", "a"),
                                  text=True, bufsize=1, start_new_session=True, preexec_fn=die_with_parent,
                                  env={**os.environ, "NEXTFIT_DEVICE": self.device, "OMP_NUM_THREADS": "8"})

    def close(self):
        if self.p:
            self.p.kill()
            self.p.wait()
            self.p = None

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    def __call__(self, op, timeout=300, **args):
        args = {k: str(v) if isinstance(v, Path) else [str(x) if isinstance(x, Path) else x for x in v] if isinstance(v, list) else v
                for k, v in args.items()}
        for attempt in (1, 2):
            if not self.p or self.p.poll() is not None:
                self.start()
            try:
                self.p.stdin.write(json.dumps({"op": op, **args}) + "\n")
                self.p.stdin.flush()
                if not select.select([self.p.stdout], [], [], timeout)[0]:
                    raise TimeoutError(f"no answer in {timeout} s")
                res = json.loads(self.p.stdout.readline() or '{"ok": false, "error": "helper crashed"}')
            except (OSError, TimeoutError, ValueError) as e:
                res = {"ok": False, "error": str(e)}
            if res["ok"]:
                self.seconds += res["time_s"]
                self.peak = max(self.peak, res["peak_vram_gb"])
                return res
            log(f"WARN vision {op} try {attempt}: {res['error']}")
            self.close()
        raise RuntimeError(f"vision {op} failed: {res['error']}")


def image_problem(path):
    """None when a model output is usable, otherwise the reason."""
    try:
        a = read_rgb(path).astype(np.float32)
    except Exception as e:
        return f"unreadable: {e}"
    if min(a.shape[:2]) < 256:
        return f"wrong size {a.shape[1]}x{a.shape[0]}"
    if a.max() < 12:
        return "black (possible NaN)"
    if a.std() < 6:
        return "blank"
    return None


def run_model(name, jobs, cfg, cache):
    """Run jobs of one model in one process. Finished jobs come from the cache. Returns {job index: (path, meta) or None}."""
    runner, env, need = MODELS[name]
    cache = Path(cache)
    cache.mkdir(parents=True, exist_ok=True)
    code = digest(RUNNERS / runner, *([RUNNERS / "fashn_vton.py"] if name == "fashn" else []))
    for j in jobs:
        files = [Path(j["person"]), *map(Path, j["garments"]), *(Path(j[k]) for k in ("keep_mask", "mask") if j.get(k))]
        j["out"] = str(cache / (name + "_" + digest(code, j["slot"], j["seed"], j.get("description"), j.get("params"), *([j["strength"]] if "strength" in j else []), *files) + ".png"))
    py = SERVER / "envs" / env / ".venv/bin/python"
    rejected = {}
    for attempt in (1, 2):
        todo = {j["out"]: j for j in jobs if not (Path(j["out"]).exists() and Path(j["out"]).with_suffix(".json").exists())}
        if not todo:
            break
        wait_for_vram(need, cfg["runtime"]["wait_for_vram_min"])
        spec = cache / f"jobs_{name}_{os.getpid()}.json"
        spec.write_text(json.dumps(list(todo.values())))
        stamp = time.strftime("%m%d_%H%M%S")
        logfile = LOGS / "runs" / f"{stamp}_{name}.log"
        logfile.parent.mkdir(parents=True, exist_ok=True)
        log(f"RUN  {name}: {len(todo)} image(s), try {attempt}")
        t0 = time.time()
        with open(logfile, "w") as f:
            p = subprocess.Popen([py, RUNNERS / runner, "--jobs", spec, "--slot", next(iter(todo.values()))["slot"]],
                                 stdout=f, stderr=subprocess.STDOUT, start_new_session=True, preexec_fn=die_with_parent)
            try:
                p.wait(cfg["runtime"]["load_timeout_s"] + cfg["runtime"]["job_timeout_s"] * len(todo))
            except subprocess.TimeoutExpired:
                log(f"FAIL {name}: timed out")
            finally:
                if p.poll() is None:
                    os.killpg(p.pid, signal.SIGKILL)
                    p.wait()
        spec.unlink(missing_ok=True)
        for out in todo:
            if Path(out).exists() and (why := image_problem(out)):
                rejected[out] = why
                (LOGS / "rejected").mkdir(exist_ok=True)
                shutil.move(out, LOGS / "rejected" / f"{stamp}_{Path(out).name}")
                log(f"REJECT {name}: {why}")
        missing = sum(not Path(o).exists() for o in todo)
        log(f"{'OK  ' if not missing else 'FAIL'} {name}: {len(todo) - missing}/{len(todo)} in {time.time() - t0:.0f} s" + (f", see logs/runs/{logfile.name}" if missing else ""))
    result = []
    for j in jobs:
        p = Path(j["out"])
        result.append((p, json.loads(p.with_suffix(".json").read_text())) if p.exists() and p.with_suffix(".json").exists() else None)
    return result


class StateFile:
    """validation/state.json or similar: which stage finished with which signature."""

    def __init__(self, path):
        self.path, self.lock = Path(path), threading.Lock()
        self.data = json.loads(self.path.read_text()) if self.path.exists() else {}

    def done(self, key, sig):
        return self.data.get(key, {}).get("sig") == sig

    def set(self, key, sig, **info):
        with self.lock:
            self.data[key] = {"sig": sig, "time": time.strftime("%F %T"), **info}
            write_json(self.path, self.data)
