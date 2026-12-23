#!/usr/bin/env python3
"""Draws one outfit on the body photo, outside the app, to try the pipeline.

  cd ~/project_playground/NextFit/server
  envs/api/.venv/bin/python deploy/test_render.py --top ID --bottom ID --shoes ID [--layer ID] [--watch ID_OR_PHOTO] [--top-text "..."]

IDs are item ids (see --list). --person draws on another photo, such as the demo mannequin for the docs, instead of your body photo. --watch also takes a photo file of a watch that is not in the app yet. --top-text tries
another description for the top without changing the item. When the GPU is short of memory, other jobs are paused
with the admin's pause command for at most --minutes. The picture lands in data/renders/test_<time>/; --clean removes
all test pictures again.
"""
import argparse
import json
import shutil
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from api.settings import DATA, GPU_COMMAND, SERVER  # noqa: E402
from worker.main import NEED_GB, fit_of, free_gb, kind_of, pause_left_over, pause_running  # noqa: E402


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for k in ("top", "bottom", "shoes", "layer", "watch", "top-text"):
        a.add_argument(f"--{k}")
    a.add_argument("--fit", choices=("regular", "slim", "straight", "loose"), help="trouser fit (default: the item's own)")
    a.add_argument("--person", help="draw on this photo instead of your body photo, e.g. docs/images/demo-mannequin.jpg")
    a.add_argument("--minutes", type=int, default=25, help="longest pause of other GPU jobs (1-60)")
    a.add_argument("--list", action="store_true", help="show the items and their ids")
    a.add_argument("--clean", action="store_true", help="remove the test pictures")
    o = a.parse_args()
    c = sqlite3.connect(DATA / "nextfit.db")
    c.row_factory = sqlite3.Row
    if o.list:
        for r in c.execute("SELECT id, slot, description FROM items WHERE saved=1 ORDER BY slot"):
            print(f"{r['slot']:9} {r['id']}  {r['description']}")
        return
    if o.clean:
        for d in [*(DATA / "renders").glob("test_*"), *(DATA / "steps").glob("test_*")]:
            shutil.rmtree(d)
        print("Test pictures removed.")
        return
    if not (o.top and o.bottom and o.shoes):
        a.error("--top, --bottom and --shoes are needed (see --list)")
    batch = time.strftime("%m%d_%H%M%S")
    outfit = {"id": f"test_{batch}", "kind": "outfit"}
    if o.person:
        if not Path(o.person).is_file():
            sys.exit(f"No photo {o.person}")
        spec = {"mannequin": "demo", "demo_person": str(Path(o.person).resolve()), "garments": {}, "outfits": [outfit]}
    else:
        body = c.execute("SELECT * FROM mannequin WHERE current=1").fetchone()
        if not body:
            sys.exit("Upload your body photo in the app first.")
        spec = {"mannequin": body["id"], "suffix": body["suffix"], "garments": {}, "outfits": [outfit]}
    rows = {}
    for slot, value in (("top", o.top), ("bottom", o.bottom), ("footwear", o.shoes), ("layer", o.layer), ("watch", o.watch)):
        if not value:
            continue
        row = c.execute("SELECT * FROM items WHERE id=?", (value,)).fetchone()
        if row is None and slot == "watch" and Path(value).is_file():
            spec["garments"]["photo-watch"] = {"file": str(Path(value).resolve()), "category": "watch", "description": "wristwatch"}
            outfit["watch"] = "photo-watch"
            continue
        if row is None:
            sys.exit(f"No item {value} (see --list)")
        text = o.top_text if slot == "top" and o.top_text else row["description"]
        if slot == "layer" and "open" not in text:
            text = f"an open unbuttoned {text.removeprefix('a ')} worn over a t-shirt"
        key = f"{row['id']}-{slot}"
        spec["garments"][key] = {"file": str(DATA / "items" / row["id"] / row["file"]), "category": slot, "description": text}
        if slot == "bottom":
            spec["garments"][key]["fit"] = o.fit or fit_of(row)
        outfit[slot], rows[slot] = key, row
    if kind_of(rows.get("layer") or rows["top"]) == "shirt":
        outfit["roll"] = True
    folder = DATA / "batches" / batch
    folder.mkdir(mode=0o700, parents=True)
    (folder / "spec.json").write_text(json.dumps(spec))
    if pause_running() or pause_left_over():
        sys.exit("A GPU pause is running or was not undone; try again later (sudo -n /usr/local/sbin/nextfit-gpu restore undoes a left-over one).")
    need, free = NEED_GB["outfits"], free_gb()
    cmd = [str(SERVER / "worker/run_batch.sh"), batch] if free >= need else ["sudo", "-n", GPU_COMMAND, "run", str(need), str(o.minutes), batch]
    print(f"Drawing {outfit['id']}: {free:.0f} GB free, need {need}, {'no pause' if cmd[0] != 'sudo' else f'pausing other jobs for at most {o.minutes} min'}."
          " This takes about 5-15 minutes.", flush=True)
    t0 = time.time()
    try:
        code = subprocess.run(cmd, cwd=SERVER).returncode
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    picture = DATA / "renders" / outfit["id"] / "master.png"
    record = DATA / "steps" / outfit["id"] / "record.json"
    if record.exists():
        for s in json.loads(record.read_text())["steps"]:
            print(f"  {s['slot']:9} {s['status']:8} {s.get('model') or ''} {s.get('note') or ''}")
    if code or not picture.exists():
        sys.exit(f"No picture (exit {code}). The log is above.")
    print(f"Done in {(time.time() - t0) / 60:.1f} min: {picture}")


if __name__ == "__main__":
    main()
