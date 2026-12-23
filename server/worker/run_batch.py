"""Renders one batch written by worker.main. Runs in the vision environment, possibly while other GPU jobs are paused."""
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import tarfile
import time
from pathlib import Path

from pipeline.core import load_config
from pipeline.run import run_batch

SERVER = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("NEXTFIT_DATA", SERVER / "data"))
if len(sys.argv) == 2 and (link := SERVER / "data/batches" / sys.argv[1]).is_symlink():
    # A test with its own data folder: the pause command drops the environment, so the worker leaves this link.
    DATA = link.resolve().parents[1]
    os.environ["NEXTFIT_DATA"] = str(DATA)


def vault(mode, path, data=b""):
    """Encryption lives in the API environment."""
    return subprocess.run([SERVER / "envs/api/.venv/bin/python", "-m", "api.vault_cli", mode, path], cwd=SERVER, input=data, capture_output=True, check=True).stdout


def problem(rec):
    for s in rec["steps"]:
        if s["status"] not in ("ok", "skipped"):  # skipped: a touch such as the watch was left out
            return f"The {s['slot']} could not be drawn"
    return ""


def main(batch):
    folder = DATA / "batches" / batch
    spec = json.loads((folder / "spec.json").read_text())
    ram = Path(f"/dev/shm/nextfit-{os.getuid()}-{batch}")  # memory only: the plain body photo never touches the disk
    ram.mkdir(mode=0o700)
    results = {}
    try:
        person = ram / "person"
        if spec.get("demo_person"):  # a public demo photo (test_render.py --person): nothing to decrypt, nothing kept
            body, ready = Path(spec["demo_person"]), None
        else:
            body = ram / f"body{spec['suffix']}"
            body.write_bytes(vault("read", DATA / "mannequin" / f"{spec['mannequin']}.photo"))
            ready = DATA / "mannequin" / f"{spec['mannequin']}.prepared"
        if ready and ready.exists():
            with tarfile.open(fileobj=io.BytesIO(vault("read", ready))) as t:
                t.extractall(person, filter="data")
        cfg = load_config({"runtime": {"wait_for_vram_min": 2}})  # the worker made sure of the room; do not hold a pause for nothing
        groups = [[o for o in spec["outfits"] if o["kind"] == k] for k in ("shoe", "outfit")]
        for group in groups:
            if not group:
                continue
            kind, t0 = group[0]["kind"], time.time()
            use = cfg if kind == "outfit" else load_config({"runtime": {"wait_for_vram_min": 2}, "finish": {"face_paste_back": False, "upscale": "off"}})
            outfits = [{k: v for k, v in o.items() if k != "kind"} for o in group]
            recs = run_batch(body, spec["garments"], outfits, use, ram / "out", DATA / "cache", person_cache=person)
            if ready and not ready.exists():
                buf = io.BytesIO()
                with tarfile.open(fileobj=buf, mode="w") as t:
                    t.add(person, ".")
                vault("write", ready, buf.getvalue())
            for id, rec in recs.items():
                why, src = problem(rec), ram / "out" / id
                results[id] = {"ok": not why, "why": why, "seconds": rec["model_seconds"], "peak_vram_gb": rec["peak_vram_gb"],
                               "models": {s["slot"]: s.get("model") for s in rec["steps"]}}
                if kind == "outfit":
                    tries = [p for g in ("*_garment.png", "forearms_*.png", "cuff_*.png", "watch_*.png") for p in (src / "steps").glob(g) if not p.name.endswith("_labels.png")]
                    keep(src, DATA / "steps" / id, [f"steps/{p.name}" for p in tries] + ["record.json"])  # the sleeve tries too: they are judged by eye
                    if not why:
                        keep(src, DATA / "renders" / id, ["master.png", "phone.webp", "thumb.webp"])
            (folder / "result.tmp").write_text(json.dumps(results))  # shoes count even if the outfits after them are cut off
            os.replace(folder / "result.tmp", folder / "result.json")
            print(f"DONE {len(group)} {kind}(s) in {time.time() - t0:.0f} s", flush=True)
    finally:
        shutil.rmtree(ram, ignore_errors=True)


def keep(src, dst, names):
    tmp = dst.with_name(dst.name + ".new")
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    for n in names:
        shutil.copy2(src / n, tmp / Path(n).name)
    shutil.rmtree(dst, ignore_errors=True)
    tmp.rename(dst)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))  # at the time limit: still wipe the memory copy of the photo
    main(sys.argv[1])
