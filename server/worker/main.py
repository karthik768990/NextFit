"""The render worker: takes jobs in date order, runs them as one batch, and makes room on the GPU when needed.

  envs/api/.venv/bin/python -m worker.main

Enough free GPU memory: the batch simply runs. Not enough: other jobs are paused by the root-owned nextfit-gpu command
(gpupreempt) for a limited time and continue afterwards. A stopped batch keeps its finished steps and goes on from there."""
import json
import math
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

from api import db
from api.settings import DATA, GPU_COMMAND, KEEP_DAYS, KEEP_STEP_DAYS, MIN_FREE_DISK_GB, PAUSE_STATE, SERVER, make_dirs

BATCH = 6
FITS = ("regular", "slim", "straight", "loose")
NEED_GB = {"shoes": 28, "outfits": 28}  # free memory needed with and without a shoe still to draw; rolled sleeves and the watch use FLUX too
MAX_MINUTES = 60
PER_OUTFIT = 6  # minutes, worst case: the clothes, then FLUX for the sleeves and the watch
MAX_ATTEMPTS = 3
RETRY_S = int(os.environ.get("NEXTFIT_RETRY_S", 300))
stop = threading.Event()


def kind_of(item):
    """The kind the owner chose in the app, else the server's guess."""
    d = json.loads(item["details"] or "{}")
    return d.get("categoryId") or json.loads(item["detected"] or "{}").get("type")


def fit_of(item):
    """Pants: regular, slim, straight or loose, as set in the app. Anything else is drawn regular."""
    fit = json.loads(item["details"] or "{}").get("fit")
    return fit if fit in FITS else "regular"


def limit_minutes(shoes, outfits):
    """Worst-case time: loading, then about 5 minutes measured per new shoe and up to 6 per outfit (FLUX for sleeves and watch), with room to spare."""
    return min(MAX_MINUTES, 5 + 9 * shoes + PER_OUTFIT * outfits)


def free_gb():
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=30, check=True).stdout
    return int(out.splitlines()[0]) / 1024


def pick(c):
    """Next jobs that belong together: at most six, within the time limit, nearest date first. Shoes come before outfits."""
    now, chosen, shoes, body = time.time(), [], set(), c.execute("SELECT id FROM mannequin WHERE current=1").fetchone()
    if not body:
        return [], 0
    ready = {r["photo_hash"] for r in c.execute("SELECT photo_hash FROM shoes_ready WHERE mannequin=?", (body["id"],))}
    for r in c.execute("SELECT * FROM jobs WHERE status IN ('queued','waiting') AND not_before<=? ORDER BY date, created", (now,)).fetchall():
        inputs = json.loads(r["inputs"])
        rows = {s: c.execute("SELECT * FROM items WHERE id=?", (i,)).fetchone() for s, i in inputs.items() if s != "mannequin"}
        if any(x is None for x in rows.values()) or inputs["mannequin"] != body["id"]:
            c.execute("UPDATE jobs SET status='failed', note='An item or the body photo was removed', finished=? WHERE id=?", (now, r["id"]))
            continue
        new = {rows["footwear"]["photo_hash"]} - ready
        if r["kind"] == "shoe" and not new:
            c.execute("UPDATE jobs SET status='done', finished=? WHERE id=?", (now, r["id"]))
            continue
        outfits = sum(x["kind"] == "outfit" for x, _ in chosen) + (r["kind"] == "outfit")
        if chosen and (len(chosen) >= BATCH or 5 + 9 * len(shoes | new) + PER_OUTFIT * outfits > MAX_MINUTES):
            break
        chosen.append((r, rows))
        shoes |= new
    return chosen, len(shoes)


def pause_running():
    """True while a GPU pause runs (ours, or a test render's). The memory it freed is not free: the paused job must get it back."""
    return subprocess.run(["pgrep", "-f", "/usr/local/sbin/gpupreempt"], capture_output=True).returncode == 0


def pause_left_over():
    """True when an earlier pause was never undone. Tries to undo it."""
    if not PAUSE_STATE.exists():
        return False
    subprocess.run(["sudo", "-n", GPU_COMMAND, "restore"], capture_output=True, timeout=900)
    return PAUSE_STATE.exists()


def run(cmd, minutes):
    """Runs the batch. Returns the exit code; 124 = time limit. A stop request ends it and still lets others continue."""
    p = subprocess.Popen(cmd, cwd=SERVER, stdin=subprocess.DEVNULL, start_new_session=True)
    end, asked = time.time() + minutes * 60, None
    while p.poll() is None:
        if asked is None and (stop.is_set() or time.time() > end):
            asked = 130 if stop.is_set() else 124
            try:
                os.killpg(p.pid, signal.SIGTERM)
            except PermissionError:
                p.terminate()  # sudo passes the signal on to gpupreempt, which restores the other jobs first
        with db.connect() as c:
            db.note(c, "worker_alive", "yes")
        time.sleep(1 if stop.is_set() else 2)
    return asked or p.returncode


SHM = Path("/dev/shm")  # tests use their own folder: wiping the real one would destroy a batch that is running


def wipe_memory():
    """A killed batch may leave the plain photo in memory-backed storage."""
    for d in SHM.glob(f"nextfit-{os.getuid()}-*"):
        shutil.rmtree(d, ignore_errors=True)


def do_batch(chosen, shoes):
    batch = f"{time.strftime('%m%d_%H%M%S')}"
    folder = DATA / "batches" / batch
    folder.mkdir(mode=0o700)
    spec, ids = {"mannequin": json.loads(chosen[0][0]["inputs"])["mannequin"], "garments": {}, "outfits": []}, [r["id"] for r, _ in chosen]
    for r, rows in chosen:
        out = {"id": r["hash"], "kind": r["kind"]}
        for slot, x in rows.items():
            # The slot is part of the name: a shirt can be a top in one outfit and the open layer in another.
            text = x["description"]
            if slot == "layer" and "open" not in text:
                text = f"an open unbuttoned {text.removeprefix('a ')} worn over a t-shirt"
            spec["garments"][f"{x['id']}-{slot}"] = {"file": str(DATA / "items" / x["id"] / x["file"]), "category": slot, "description": text,
                                                       **({"fit": fit_of(x)} if slot == "bottom" else {})}
            out[slot] = f"{x['id']}-{slot}"
        shows = rows.get("layer") or rows.get("top")
        if r["kind"] == "outfit" and shows is not None and kind_of(shows) == "shirt":
            out["roll"] = True  # the owner wears button-up shirts with the sleeves rolled up to below the elbow
        spec["outfits"].append(out)
    with db.connect() as c:
        body = c.execute("SELECT * FROM mannequin WHERE id=?", (spec["mannequin"],)).fetchone()
    spec["suffix"] = body["suffix"]
    (folder / "spec.json").write_text(json.dumps(spec))

    outfits = sum(r["kind"] == "outfit" for r, _ in chosen)
    need, minutes, free = NEED_GB["shoes" if shoes else "outfits"], limit_minutes(shoes, outfits), free_gb()
    marks, link = ",".join("?" * len(ids)), None
    # A pause first: what looks free during one belongs to the job that is paused (22 Dec: a batch started in it, and the paused job
    # could not be put back).
    if pause_running():
        return wait(ids, folder, "Another drawing has the GPU paused for now")
    if pause_left_over():
        with db.connect() as c:
            db.note(c, "pause", "Another user's GPU job is still paused. Run: sudo /usr/local/sbin/nextfit-gpu restore")
        return wait(ids, folder, "An earlier pause of another job has not been undone")
    if free >= need:
        cmd = [str(SERVER / "worker/run_batch.sh"), batch]
    elif not os.access(GPU_COMMAND, os.X_OK):
        return wait(ids, folder, f"The GPU is busy ({free:.0f} of {need} GB free) and pausing other jobs is not set up")
    else:
        cmd = ["sudo", "-n", GPU_COMMAND, "run", str(need), str(minutes), batch]
        if DATA != SERVER / "data":  # tests only, see run_batch.py
            link = SERVER / "data/batches" / batch
            link.symlink_to(folder)
    print(f"BATCH {batch}: {len(chosen)} job(s), {shoes} new shoe(s), {free:.0f} GB free, need {need}, limit {minutes} min, {'pausing others' if cmd[0] == 'sudo' else 'no pause'}", flush=True)
    with db.connect() as c:
        c.execute(f"UPDATE jobs SET status='running', note='', started=? WHERE id IN ({marks})", (time.time(), *ids))
    t0 = time.time()
    # The pause command keeps the limit itself; two extra minutes let it put the other jobs back.
    code = run(cmd, minutes + (2 if cmd[0] == "sudo" else 0))
    wipe_memory()
    if link:
        link.unlink(missing_ok=True)
    left = PAUSE_STATE.exists() and cmd[0] == "sudo" and pause_left_over()
    result = json.loads((folder / "result.json").read_text()) if (folder / "result.json").exists() else {}
    with db.connect() as c:
        db.note(c, "pause", "Another user's GPU job is still paused. Run: sudo /usr/local/sbin/nextfit-gpu restore" if left else "")
        for r, rows in chosen:
            settle(c, r, rows, result.get(r["hash"]), code, folder, time.time() - t0)
    print(f"BATCH {batch}: exit {code} after {(time.time() - t0) / 60:.1f} min", flush=True)
    shutil.rmtree(folder, ignore_errors=True)


def settle(c, r, rows, res, code, folder, seconds):
    now = time.time()
    if res and res["ok"]:
        body = json.loads(r["inputs"])["mannequin"]
        c.execute("INSERT OR IGNORE INTO shoes_ready VALUES(?,?)", (body, rows["footwear"]["photo_hash"]))
        if r["kind"] == "outfit":
            c.execute("INSERT OR REPLACE INTO renders VALUES(?,?,?)", (r["hash"], now, now))
        c.execute("UPDATE jobs SET status='done', note='', finished=?, seconds=?, peak_vram=?, models=? WHERE id=?",
                  (now, res["seconds"], res["peak_vram_gb"], json.dumps(res["models"]), r["id"]))
        return
    if stop.is_set() or code == 130:
        c.execute("UPDATE jobs SET status='queued', note='' WHERE id=?", (r["id"],))
        return
    if code != 124:  # the stored shoe may be gone: ask for room to draw it again
        c.execute("DELETE FROM shoes_ready WHERE photo_hash=?", (rows["footwear"]["photo_hash"],))
    tries = r["attempts"] + 1
    why = res["why"] if res else "The time limit was reached" if code == 124 else "The render stopped early"
    if tries >= MAX_ATTEMPTS:
        c.execute("UPDATE jobs SET status='failed', attempts=?, note=?, finished=? WHERE id=?", (tries, why, now, r["id"]))
    else:
        c.execute("UPDATE jobs SET status='waiting', attempts=?, note=?, not_before=? WHERE id=?", (tries, why + ". Trying again", now + RETRY_S * tries, r["id"]))


def wait(ids, folder, why):
    shutil.rmtree(folder, ignore_errors=True)
    print(f"WAIT {why}", flush=True)
    with db.connect() as c:
        c.execute(f"UPDATE jobs SET status='waiting', note=?, not_before=? WHERE id IN ({','.join('?' * len(ids))})", (why, time.time() + RETRY_S, *ids))


def clean_up():
    """Nightly: renders and history older than a year, step images older than two weeks, and leftovers."""
    now = time.time()
    with db.connect() as c:
        old = [r["hash"] for r in c.execute("SELECT hash FROM renders WHERE created<?", (now - KEEP_DAYS * 86400,))]
        c.executemany("DELETE FROM renders WHERE hash=?", [(h,) for h in old])
        c.execute("DELETE FROM jobs WHERE created<? AND status NOT IN ('queued','waiting','running')", (now - KEEP_DAYS * 86400,))
        unsaved = [r["id"] for r in c.execute("SELECT id FROM items WHERE saved=0 AND updated<?", (now - 7 * 86400,))]
        c.executemany("DELETE FROM items WHERE id=?", [(i,) for i in unsaved])
        bodies = {r["id"] for r in c.execute("SELECT id FROM mannequin WHERE current=1")}
    for h in old:
        shutil.rmtree(DATA / "renders" / h, ignore_errors=True)
    for i in unsaved:
        shutil.rmtree(DATA / "items" / i, ignore_errors=True)
    for f in (DATA / "mannequin").iterdir():
        if f.name.split(".")[0] not in bodies and f.stat().st_mtime < now - 86400:
            f.unlink()
    limit = now - KEEP_STEP_DAYS * 86400
    for d in (DATA / "steps").iterdir():
        if d.stat().st_mtime < limit:
            shutil.rmtree(d, ignore_errors=True)
    raw = DATA / "cache/raw"
    for f in raw.iterdir() if raw.exists() else ():
        if not f.name.startswith("omnitry_") and f.stat().st_mtime < limit:  # drawn shoes are what makes later outfits fast
            f.unlink()


def main():
    make_dirs()
    db.init()
    wipe_memory()
    for s in (signal.SIGTERM, signal.SIGINT):
        signal.signal(s, lambda *_: stop.set())
    with db.connect() as c:  # a restart loses nothing: finished steps are cached
        c.execute("UPDATE jobs SET status='queued' WHERE status='running'")
    if pause_left_over():
        with db.connect() as c:
            db.note(c, "pause", "Another user's GPU job is still paused. Run: sudo /usr/local/sbin/nextfit-gpu restore")
    cleaned = None
    while not stop.is_set():
        try:
            if cleaned != time.strftime("%F") and time.localtime().tm_hour >= 1:
                clean_up()
                cleaned = time.strftime("%F")
            with db.connect() as c:
                db.note(c, "worker_alive", "yes")
                chosen, shoes = pick(c) if shutil.disk_usage(DATA).free / 2**30 >= MIN_FREE_DISK_GB else ([], 0)
            if chosen:
                do_batch(chosen, shoes)
                continue
        except Exception as e:  # keep serving: the jobs stay in the queue
            print(f"ERROR {type(e).__name__}: {e}", file=sys.stderr, flush=True)
            with db.connect() as c:
                c.execute("UPDATE jobs SET status='waiting', note=?, not_before=? WHERE status='running'", (f"Internal problem: {e}"[:200], time.time() + RETRY_S))
            stop.wait(30)
        stop.wait(5)


if __name__ == "__main__":
    main()
