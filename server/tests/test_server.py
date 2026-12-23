"""Fast tests: no GPU and no models. The photo helper and the render batch are replaced by small stand-ins."""
import hashlib
import importlib
import io
import json
import sys
import time
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))


def png(colour=(20, 30, 80), size=(400, 600)):
    b = io.BytesIO()
    Image.new("RGB", size, colour).save(b, "PNG")
    return b.getvalue()


@pytest.fixture
def env(tmp_path, monkeypatch):
    monkeypatch.setenv("NEXTFIT_DATA", str(tmp_path))
    monkeypatch.setenv("NEXTFIT_MIN_DISK_GB", "0")
    for m in [m for m in sys.modules if m.split(".")[0] in ("api", "worker")]:
        del sys.modules[m]
    main, wm = importlib.import_module("api.main"), importlib.import_module("worker.main")
    (tmp_path / "token.sha256").write_text(hashlib.sha256(b"secret").hexdigest())
    (tmp_path / "items").mkdir()

    def helper(op, **a):
        if op == "check_body":
            return {"problems": [], "size": [1000, 1500]}
        Path(a["out"], "cutout.webp").write_bytes(b"x")
        slot = a["slot"] or "top"
        return {"slot": slot, "type": "shirt", "description": f"a navy {slot}", "tone": "dark", "colour_lab": [18, 6, -26]}
    helper.stop = lambda: None
    monkeypatch.setattr(main, "helper", helper)
    monkeypatch.setattr(wm, "GPU_COMMAND", str(tmp_path / "no-such-command"))
    monkeypatch.setattr(wm, "PAUSE_STATE", tmp_path / "state.json")
    monkeypatch.setattr(wm, "pause_running", lambda: False)  # a real test render may be pausing the GPU right now
    monkeypatch.setattr(wm, "SHM", tmp_path / "shm")  # never the real one: a batch may be running on this machine
    with TestClient(main.app, headers={"Authorization": "Bearer secret"}) as c:
        yield c, main, wm, tmp_path


def add(c, id, slot, colour=(1, 2, 3)):
    assert c.post("/items/ingest", files={"photo": ("a.png", png(colour))}, data={"id": id, "slot": slot}).status_code == 200
    r = c.put(f"/items/{id}", json={"slot": slot, "description": f"a navy {slot}", "details": {"name": id}})
    assert r.status_code == 200, r.text


def wardrobe(c):
    for i, (id, slot) in enumerate((("top-1", "top"), ("top-2", "top"), ("pants-1", "bottom"), ("shoe-1", "footwear"))):
        add(c, id, slot, (i * 20, 10, 10))
    assert c.post("/mannequin", files={"photo": ("me.png", png())}).status_code == 200


def outfit(top="top-1", date="2026-12-28", **kw):
    return {"date": date, "topId": top, "bottomId": "pants-1", "footwearId": "shoe-1", **kw}


def jobs(env):
    with env[2].db.connect() as c:
        return {r["id"]: dict(r) for r in c.execute("SELECT * FROM jobs")}


def fake_run(env, ok=True, code=0, seen=None):
    _, _, wm, tmp = env

    def run(cmd, minutes):
        if seen is not None:
            seen.append((cmd, minutes))
        spec = json.loads((tmp / "batches" / cmd[-1] / "spec.json").read_text())
        if ok:
            for o in spec["outfits"]:
                if o["kind"] == "outfit":
                    d = tmp / "renders" / o["id"]
                    d.mkdir(parents=True, exist_ok=True)
                    [(d / n).write_bytes(b"img") for n in ("phone.webp", "master.png", "thumb.webp")]
            (tmp / "batches" / cmd[-1] / "result.json").write_text(json.dumps({o["id"]: {"ok": True, "why": "", "seconds": 9, "peak_vram_gb": 19, "models": {}} for o in spec["outfits"]}))
        return code
    return run


def step(wm):
    with wm.db.connect() as c:
        c.execute("UPDATE jobs SET not_before=0")
        chosen, shoes = wm.pick(c)
    if chosen:
        wm.do_batch(chosen, shoes)
    return [r["kind"] for r, _ in chosen]


def test_every_route_needs_the_token(env):
    c, main, *_ = env
    for r in main.app.routes:
        for m in getattr(r, "methods", ()):
            for h in ({"Authorization": "Bearer wrong"}, {"Authorization": ""}):
                assert c.request(m, r.path.replace("{id}", "abcd").replace("{which}", "photo").replace("{job}", "abcd"), headers=h).status_code == 401, r.path


def test_bad_uploads_are_refused_with_a_reason(env):
    c, *_ = env
    assert c.post("/items/ingest", files={"photo": ("a.png", b"not a picture")}, data={"id": "item-1"}).status_code == 422
    assert c.post("/items/ingest", files={"photo": ("a.png", png())}, data={"id": "../../etc"}).status_code == 422
    assert c.post("/items/ingest", files={"photo": ("a.png", b"0" * 27 * 2**20)}, data={"id": "item-1"}).status_code == 413


def test_body_photo_is_encrypted(env):
    c, main, _, tmp = env
    data = png((9, 99, 199))
    c.post("/mannequin", files={"photo": ("me.png", data)})
    f = next((tmp / "mannequin").glob("*.photo"))
    assert data[:200] not in f.read_bytes() and b"PNG" not in f.read_bytes()[:50]
    assert main.vault.read(f) == data
    assert (tmp / "vault.key").stat().st_mode & 0o77 == 0


def test_render_flow_shares_and_reuses_pictures(env, monkeypatch):
    c, _, wm, _ = env
    wardrobe(c)
    monkeypatch.setattr(wm, "free_gb", lambda: 40)
    seen = []
    monkeypatch.setattr(wm, "run", fake_run(env, seen=seen))
    a, b = c.post("/render", json={"outfits": [outfit(), outfit("top-2", "2026-12-29")]}).json()["jobs"]
    again = c.post("/render", json={"outfits": [outfit()]}).json()["jobs"][0]
    assert again["jobId"] == a["jobId"] and a["status"] == "queued"
    assert step(wm) == ["shoe", "outfit", "outfit"]
    assert c.get(f"/render/status/{a['jobId']}").json()["ready"] and c.get(f"/render/{b['jobId']}/image").content == b"img"
    assert c.post("/render", json={"outfits": [outfit(date="2027-01-15")]}).json()["jobs"][0]["ready"]
    # The shoe is known now, so the next outfit is smaller and quicker.
    add(c, "pants-1", "bottom", (77, 1, 1))
    c.post("/render", json={"outfits": [outfit()]})
    assert step(wm) == ["outfit"]
    assert seen[1][1] < seen[0][1]


def test_nearest_day_first_and_at_most_six(env, monkeypatch):
    c, _, wm, _ = env
    wardrobe(c)
    for i in range(8):
        add(c, f"t-{i:03}", "top", (i, 200, 7))
    c.post("/render", json={"outfits": [outfit(f"t-{i:03}", f"2026-12-{31 - i}") for i in range(8)]})
    with wm.db.connect() as con:
        chosen, _ = wm.pick(con)
    dates = [r["date"] for r, _ in chosen]
    assert len(chosen) == 6 and dates == sorted(dates) and dates[1] == "2026-12-24"


def test_busy_gpu_pauses_others_with_a_limit(env, monkeypatch, tmp_path):
    c, _, wm, tmp = env
    wardrobe(c)
    monkeypatch.setattr(wm, "free_gb", lambda: 8)
    c.post("/render", json={"outfits": [outfit()]})
    step(wm)  # the command is not installed: wait, and say why
    assert {j["status"] for j in jobs(env).values()} == {"waiting"} and "not set up" in list(jobs(env).values())[0]["note"]
    cmd = tmp / "gpu"
    cmd.write_text("#!/bin/sh\n")
    cmd.chmod(0o755)
    monkeypatch.setattr(wm, "GPU_COMMAND", str(cmd))
    seen = []
    monkeypatch.setattr(wm, "run", fake_run(env, seen=seen))
    step(wm)
    assert seen[0][0][:4] == ["sudo", "-n", str(cmd), "run"] and int(seen[0][0][5]) <= 60
    assert {j["status"] for j in jobs(env).values()} == {"done"}


def test_time_limit_is_never_above_an_hour(env):
    wm = env[2]
    assert all(wm.limit_minutes(s, o) <= 60 for s in range(9) for o in range(9))


def test_failures_retry_then_stop(env, monkeypatch):
    c, _, wm, _ = env
    wardrobe(c)
    monkeypatch.setattr(wm, "free_gb", lambda: 40)
    monkeypatch.setattr(wm, "run", fake_run(env, ok=False, code=1))
    for expected in ("waiting", "waiting", "failed"):
        step(wm)
        assert {j["status"] for j in jobs(env).values()} == {expected}


def test_stop_and_restart_lose_nothing(env, monkeypatch):
    c, _, wm, _ = env
    wardrobe(c)
    monkeypatch.setattr(wm, "free_gb", lambda: 40)
    monkeypatch.setattr(wm, "run", fake_run(env, ok=False, code=130))
    step(wm)
    assert {(j["status"], j["attempts"]) for j in jobs(env).values()} == {("queued", 0)}


def test_replaced_and_missing(env):
    c, *_ = env
    wardrobe(c)
    old = c.post("/render", json={"outfits": [outfit()]}).json()["jobs"][0]["jobId"]
    c.post("/render", json={"outfits": [outfit("top-2", replaces=old)]})
    assert c.get(f"/render/status/{old}").json()["status"] == "cancelled"
    r = c.post("/render", json={"outfits": [outfit("gone-1")]})
    assert r.status_code == 409 and r.json()["detail"]["missing"] == ["gone-1"]


def test_backup_round_trip_is_encrypted_and_keeps_one_year(env):
    c, _, _, tmp = env
    today = time.strftime("%Y-%m-%d")
    c.put("/backup", content=json.dumps({"version": 1, "outfits": [{"date": "2020-01-01"}, {"date": today}], "taste": {"a": 1}}))
    assert b"taste" not in next((tmp / "backups").glob("*.backup")).read_bytes()
    assert c.get("/backup").json() == {"version": 1, "outfits": [{"date": today}], "taste": {"a": 1}}
    assert c.put("/backup", content="nonsense").status_code == 422


def test_many_backups_a_day_do_not_push_out_older_weeks(env):
    c, _, _, tmp = env
    (tmp / "backups").mkdir(exist_ok=True)
    for age in range(1, 60):
        for hour in ("08", "20"):
            day = time.strftime("%Y%m%d", time.localtime(time.time() - age * 86400))
            (tmp / "backups" / f"{day}-{hour}0000.backup").write_bytes(b"x")
    c.put("/backup", content=json.dumps({"version": 1, "outfits": []}))
    left = sorted(f.name for f in (tmp / "backups").glob("*.backup"))
    days = [n[:8] for n in left]
    assert len(set(days)) == len(days), "one per day"
    assert 9 <= len(left) <= 11
    assert days[-1] == time.strftime("%Y%m%d") and all("-20" in n for n in left[:-1])
    oldest = (time.time() - time.mktime(time.strptime(days[0], "%Y%m%d"))) / 86400
    assert oldest >= 14
    assert c.get("/backup").json()["version"] == 1


def test_clean_up_removes_only_old_things(env):
    c, _, wm, tmp = env
    for h, age in (("old", 400), ("new", 10)):
        (tmp / "renders" / h).mkdir()
        with wm.db.connect() as con:
            con.execute("INSERT INTO renders VALUES(?,?,?)", (h, time.time() - age * 86400, 0))
    wm.clean_up()
    assert [p.name for p in (tmp / "renders").iterdir()] == ["new"]


def test_app_update_is_offered_only_when_published(env):
    c, main, _, tmp = env
    assert c.get("/app/latest").status_code == 404
    assert c.get("/app/apk").status_code == 404
    (tmp / "app").mkdir(exist_ok=True)
    apk = b"PK fake apk"
    (tmp / "app" / "nextfit-10.apk").write_bytes(apk)
    (tmp / "app" / "latest.json").write_text(json.dumps({"version": "1.6.0", "build": 10, "sha256": hashlib.sha256(apk).hexdigest(), "size": len(apk), "notes": "New", "file": "nextfit-10.apk", "cert": "ab"}))
    r = c.get("/app/latest")
    assert r.json() == {"version": "1.6.0", "build": 10, "sha256": hashlib.sha256(apk).hexdigest(), "size": len(apk), "notes": "New"}
    r = c.get("/app/apk")
    assert r.content == apk and r.headers["content-type"] == "application/vnd.android.package-archive"
    assert c.get("/app/apk", headers={"Authorization": "Bearer wrong"}).status_code == 401
    (tmp / "app" / "nextfit-10.apk").unlink()
    assert c.get("/app/latest").status_code == 404, "a missing file is never offered"


def test_watch_and_rolled_sleeves_reach_the_batch(env, monkeypatch):
    c, _, wm, _ = env
    wardrobe(c)
    add(c, "watch-1", "watch")
    assert c.put("/items/top-1", json={"slot": "top", "description": "a navy shirt", "details": {"categoryId": "shirt"}}).status_code == 200
    assert c.put("/items/top-2", json={"slot": "top", "description": "a navy t-shirt", "details": {"categoryId": "tshirt"}}).status_code == 200
    monkeypatch.setattr(wm, "free_gb", lambda: 40)
    specs, inner = [], fake_run(env)

    def run(cmd, minutes):
        specs.append(json.loads((env[3] / "batches" / cmd[-1] / "spec.json").read_text()))
        return inner(cmd, minutes)
    monkeypatch.setattr(wm, "run", run)
    with_watch = c.post("/render", json={"outfits": [outfit(watchId="watch-1")]}).json()["jobs"][0]
    without = c.post("/render", json={"outfits": [outfit("top-2")]}).json()["jobs"][0]
    assert with_watch["hash"] != c.post("/render", json={"outfits": [outfit()]}).json()["jobs"][0]["hash"], "the watch is part of the picture"
    step(wm)
    outfits = {o["id"]: o for o in specs[0]["outfits"]}
    a, b = outfits[with_watch["hash"]], outfits[without["hash"]]
    assert a["watch"] == "watch-1-watch" and specs[0]["garments"]["watch-1-watch"]["category"] == "watch"
    assert a.get("roll") is True and "roll" not in b, "only a button-up shirt is rolled up; the kind chosen in the app wins over the guess"


def test_watches_are_silver_or_black():
    from worker.clothing import describe
    assert describe("watch", (70, 1, 2)) == "silver metal link wristwatch"
    assert describe("watch", (15, 0, 0)) == "black metal link wristwatch"
    assert describe("watch", (60, 10, 40)).startswith("khaki") or "silver" not in describe("watch", (60, 10, 40))


def test_fit_of_pants_reaches_the_batch_and_only_changes_non_regular_pictures(env, monkeypatch):
    c, _, wm, _ = env
    wardrobe(c)
    monkeypatch.setattr(wm, "free_gb", lambda: 40)
    specs, inner = [], fake_run(env)

    def run(cmd, minutes):
        specs.append(json.loads((env[3] / "batches" / cmd[-1] / "spec.json").read_text()))
        return inner(cmd, minutes)
    monkeypatch.setattr(wm, "run", run)
    before = c.post("/render", json={"outfits": [outfit()]}).json()["jobs"][0]["hash"]
    bottom = outfit()["bottomId"]
    item = next(i for i in c.get("/items").json() if i["id"] == bottom)
    assert c.put(f"/items/{bottom}", json={"slot": "bottom", "description": item["description"], "details": {"fit": "regular"}}).status_code == 200
    assert c.post("/render", json={"outfits": [outfit()]}).json()["jobs"][0]["hash"] == before, "regular pants keep their picture"
    assert c.put(f"/items/{bottom}", json={"slot": "bottom", "description": item["description"], "details": {"fit": "slim"}}).status_code == 200
    slim = c.post("/render", json={"outfits": [outfit()]}).json()["jobs"][0]["hash"]
    assert slim != before, "a new fit is a new picture"
    step(wm)
    spec = next(s for s in specs if any(o["id"] == slim for o in s["outfits"]))
    o = next(o for o in spec["outfits"] if o["id"] == slim)
    assert spec["garments"][o["bottom"]]["fit"] == "slim"
