"""Real run through the API and the GPU worker with test garments, in a throw-away data folder. Not part of the fast tests.

  envs/api/.venv/bin/python tests/end_to_end.py WORK_DIR      (exit 0 = picture downloaded; run again to continue)"""
import hashlib
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

import httpx

S = Path(__file__).resolve().parents[1]
W, G = Path(sys.argv[1]), S.parent / "validation/dataset"
W.mkdir(parents=True, exist_ok=True)
D = W / "data"
D.mkdir(mode=0o700, exist_ok=True)
(D / "token.sha256").write_text(hashlib.sha256(b"test").hexdigest())
env = {**os.environ, "NEXTFIT_DATA": str(D), "NEXTFIT_RETRY_S": "20"}
py = S / "envs/api/.venv/bin/python"
say = lambda *a: print(time.strftime("%H:%M:%S"), *a, flush=True)


def start(name, *cmd):
    return subprocess.Popen([py, "-m", *cmd], cwd=S, env=env, stdout=open(W / f"{name}.log", "a"), stderr=subprocess.STDOUT)


api = start("api", "uvicorn", "api.main:app", "--host", "127.0.0.1", "--port", "8766")
worker = start("worker", "worker.main")
c = httpx.Client(base_url="http://127.0.0.1:8766", headers={"Authorization": "Bearer test"}, timeout=300)
code = 1
try:
    for _ in range(60):
        try:
            say("health", c.get("/health").json())
            break
        except httpx.HTTPError:
            time.sleep(1)
    have = {i["id"] for i in c.get("/items").json()}
    for id, slot, f in (("shirt-t02", "top", "t02"), ("pants-b06", "bottom", "b06"), ("shoe-s01", "footwear", "s01")):
        if id not in have:
            file = next((G / "garments").glob(f + ".*"))
            t = time.time()
            r = c.post("/items/ingest", files={"photo": (file.name, file.read_bytes())}, data={"id": id, "slot": slot}).raise_for_status().json()
            say("ingest", id, r["detected"]["type"], r["detected"]["tone"], r["description"], f"{time.time() - t:.0f}s")
            c.put(f"/items/{id}", json={"slot": slot, "description": r["description"]}).raise_for_status()
    if not c.get("/health").json()["has_mannequin"]:
        file = next(p for p in sorted((G / "person").iterdir()) if p.suffix.lower() in (".png", ".jpg", ".jpeg", ".webp"))
        r = c.post("/mannequin", files={"photo": (file.name, file.read_bytes())})
        say("mannequin", r.status_code, r.text[:200])
        r.raise_for_status()
    outfit = {"date": "2026-12-28", "topId": "shirt-t02", "bottomId": "pants-b06", "footwearId": "shoe-s01"}
    job = c.post("/render", json={"outfits": [outfit]}).raise_for_status().json()["jobs"][0]
    last, end = None, time.time() + float(os.environ.get("E2E_MINUTES", 40)) * 60
    interrupted = os.environ.get("E2E_INTERRUPT") != "1"
    while time.time() < end:
        s = c.get(f"/render/status/{job['jobId']}").json()
        if (s["status"], s["note"]) != last:
            last = (s["status"], s["note"])
            say(*last)
        if s["status"] == "running" and not interrupted:
            time.sleep(25)
            say("stopping the worker in the middle of the job, then starting it again")
            worker.send_signal(signal.SIGTERM)
            worker.wait(120)
            say("after stop:", c.get(f"/render/status/{job['jobId']}").json()["status"], "| plain photo left in memory:", list(Path("/dev/shm").glob("nextfit-*")))
            worker, interrupted = start("worker", "worker.main"), True
        if s["ready"]:
            for size in ("phone", "thumb", "full"):
                (W / f"result_{size}").write_bytes(c.get(f"/render/{job['jobId']}/image", params={"size": size}).raise_for_status().content)
            say("done", s["seconds"], "model seconds; again:", c.post("/render", json={"outfits": [outfit]}).json()["jobs"][0]["ready"])
            code = 0
            break
        if s["status"] == "failed":
            break
        time.sleep(3)
finally:
    for p in (worker, api):
        p.send_signal(signal.SIGTERM)
        p.wait(150)
sys.exit(code)
