"""Shared harness for all runners: common CLI, timing, VRAM tracking, result sidecar.

Each runner calls main(load, infer, slots, steps, repo). One process = one run.
"""
import argparse
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]  # ~/project_playground/NextFit/server
MODELS = ROOT / "models"
SIZE = (768, 1024)

# Everything is loaded from verified local files; never reach for the network or a stale token.
for _v in ("HF_TOKEN", "HUGGING_FACE_HUB_TOKEN"):
    os.environ.pop(_v, None)
os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1",
                  TOKENIZERS_PARALLELISM="false")
os.environ.setdefault("OMP_NUM_THREADS", "16")


class VramSampler(threading.Thread):
    """Samples this process's GPU memory from nvidia-smi (other users share the GPU)."""

    def __init__(self):
        super().__init__(daemon=True)
        self.peak_mib = 0
        self.stop = threading.Event()

    def run(self):
        while not self.stop.is_set():
            try:
                out = subprocess.run(
                    ["nvidia-smi", "--query-compute-apps=pid,used_memory", "--format=csv,noheader,nounits"],
                    capture_output=True, text=True, timeout=10).stdout
                for line in out.splitlines():
                    pid, mem = (x.strip() for x in line.split(","))
                    if int(pid) == os.getpid() and mem.isdigit():
                        self.peak_mib = max(self.peak_mib, int(mem))
            except (ValueError, subprocess.SubprocessError):
                pass
            self.stop.wait(0.5)


def use_repo(model, *subdirs, chdir=False):
    """Put the cloned repo first on sys.path; run in it or in a private work folder."""
    repo = MODELS / model / "repo"
    for p in [*(repo / s for s in subdirs), repo]:
        sys.path.insert(0, str(p))
    work = repo if chdir else ROOT / "logs" / "work" / f"{model}-{os.getpid()}"
    work.mkdir(parents=True, exist_ok=True)
    os.chdir(work)
    return repo


def to_canvas(im):
    """Scale a same-shaped result to 768x1024; refuse anything that would be distorted."""
    im = im.convert("RGB")
    if abs(im.width / im.height - SIZE[0] / SIZE[1]) > 0.02:
        raise RuntimeError(f"output is {im.width}x{im.height}, not 3:4")
    from PIL import Image
    return im if im.size == SIZE else im.resize(SIZE, Image.LANCZOS)


JOB = {}  # the job being run; runners read optional keys such as description or keep_mask


def run_jobs(load, infer, slots, steps, jobs_file):
    """Load the model once, then run every job. Each job: person, garments, slot, seed, out (+ optional keys).

    The output keeps the model's native size. One failed job does not stop the others.
    """
    import traceback

    from PIL import Image
    jobs = json.loads(Path(jobs_file).read_text())
    sampler = VramSampler()
    sampler.start()
    import torch
    t0 = time.perf_counter()
    ctx = load()
    torch.cuda.synchronize()
    load_s, failed = time.perf_counter() - t0, 0
    for n, job in enumerate(jobs, 1):
        try:
            if job["slot"] not in slots:
                raise ValueError(f"unsupported slot {job['slot']}")
            JOB.clear()
            JOB.update(job)
            torch.cuda.reset_peak_memory_stats()
            t1 = time.perf_counter()
            image = infer(ctx, Image.open(job["person"]).convert("RGB"), [Image.open(g).convert("RGB") for g in job["garments"]],
                          job["slot"], job["seed"])
            torch.cuda.synchronize()
            out = Path(job["out"])
            tmp = out.with_name(out.stem + ".tmp.png")
            image.convert("RGB").save(tmp)
            meta = {"steps": steps[job["slot"]] if isinstance(steps, dict) else steps, "resolution": f"{image.width}x{image.height}",
                    "seed": job["seed"], "load_time_s": round(load_s, 1), "infer_time_s": round(time.perf_counter() - t1, 1),
                    "peak_vram_gb_torch": round(torch.cuda.max_memory_allocated() / 2**30, 2),
                    "peak_vram_gb_nvidiasmi": round(sampler.peak_mib / 1024, 2)}
            out.with_suffix(".json").write_text(json.dumps(meta))
            os.replace(tmp, out)
            print(f"JOB {n}/{len(jobs)} OK {json.dumps(meta)}", flush=True)
        except Exception:
            failed += 1
            print(f"JOB {n}/{len(jobs)} FAILED\n{traceback.format_exc()}", flush=True)
    sampler.stop.set()
    print("RESULT", json.dumps({"jobs": len(jobs), "failed": failed}), flush=True)
    sys.exit(1 if failed else 0)


def main(load, infer, slots, steps):
    ap = argparse.ArgumentParser()
    ap.add_argument("--person")
    ap.add_argument("--garment", action="append", default=[],
                    help="repeat for --slot outfit, in the order bottom, top, shoe")
    ap.add_argument("--slot", choices=["top", "bottom", "shoe", "outfit", "person", "sleeves", "watch"])
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--out")
    ap.add_argument("--jobs", help="JSON list of jobs; the model is loaded once")
    ap.add_argument("--check-imports", action="store_true", help="import the model code, then exit (no GPU)")
    a = ap.parse_args()
    if a.check_imports:
        load(check_only=True)
        print("IMPORTS OK")
        return
    if a.jobs:
        run_jobs(load, infer, slots, steps, a.jobs)
    if not (a.person and a.garment and a.slot and a.out):
        ap.error("--person, --garment, --slot and --out are required")
    if a.slot not in slots:
        ap.error(f"this model supports {slots}, not {a.slot}")
    if len(a.garment) != (3 if a.slot == "outfit" else 1):
        ap.error("wrong number of --garment values for this slot")

    from PIL import Image
    out = Path(a.out).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    person = Image.open(a.person).convert("RGB")
    garments = [Image.open(g).convert("RGB") for g in a.garment]

    sampler = VramSampler()
    sampler.start()
    import torch
    t0 = time.perf_counter()
    ctx = load()
    torch.cuda.synchronize()
    t1 = time.perf_counter()
    image = infer(ctx, person, garments, a.slot, a.seed)
    torch.cuda.synchronize()
    t2 = time.perf_counter()
    sampler.stop.set()
    sampler.join(5)

    native = image.size
    tmp = out.with_name(out.stem + ".tmp.png")
    to_canvas(image).save(tmp)
    meta = {
        "steps": steps[a.slot] if isinstance(steps, dict) else steps,
        "resolution": f"{native[0]}x{native[1]}",
        "load_time_s": round(t1 - t0, 1),
        "infer_time_s": round(t2 - t1, 1),
        "peak_vram_gb_torch": round(torch.cuda.max_memory_allocated() / 2**30, 2),
        "peak_vram_gb_nvidiasmi": round(sampler.peak_mib / 1024, 2),
    }
    out.with_suffix(".json").write_text(json.dumps(meta))
    os.replace(tmp, out)
    print("RESULT", json.dumps(meta), flush=True)
