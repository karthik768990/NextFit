"""NextFit API. Listens on this machine only; Tailscale brings the phone in. Every route needs the token."""
import hashlib
import hmac
import io
import json
import re
import shutil
import subprocess
import time
import uuid
from contextlib import asynccontextmanager
from pathlib import Path

import pillow_heif
from fastapi import Depends, FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse, Response
from PIL import Image
from pydantic import BaseModel, Field

from . import db, vault
from .helper import Helper
from .settings import APP_DIR, DATA, GPU_COMMAND, KEEP_DAYS, MAX_BACKUP, MAX_PIXELS, MAX_UPLOAD, MIN_FREE_DISK_GB, RENDER_VERSION, SLOTS, make_dirs

pillow_heif.register_heif_opener()
Image.MAX_IMAGE_PIXELS = MAX_PIXELS
ID = re.compile(r"[A-Za-z0-9_-]{4,64}")
DATE = r"^\d{4}-\d{2}-\d{2}$"
SHOE_DATE = "0000-00-00"  # sorts before every outfit
helper = Helper()


@asynccontextmanager
async def lifespan(_):
    make_dirs()
    db.init()
    yield
    helper.stop()


def check_token(request: Request):
    f = DATA / "token.sha256"
    given = request.headers.get("authorization", "").removeprefix("Bearer ").strip()
    if not f.exists() or not hmac.compare_digest(hashlib.sha256(given.encode()).hexdigest(), f.read_text().strip()):
        raise HTTPException(401, "Wrong or missing token")


app = FastAPI(title="NextFit", lifespan=lifespan, dependencies=[Depends(check_token)], docs_url=None, redoc_url=None, openapi_url=None)


class BodyLimit:
    """Stops an upload as soon as it passes the limit, before it fills the disk."""

    def __init__(self, inner):
        self.inner = inner

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.inner(scope, receive, send)
        limit = (MAX_BACKUP if scope["path"] == "/backup" else MAX_UPLOAD) + 2**20
        size = int(dict(scope["headers"]).get(b"content-length", b"0") or 0)
        if size > limit:
            return await JSONResponse({"detail": "The file is too large"}, 413)(scope, receive, send)
        seen = 0

        async def counted():
            nonlocal seen
            m = await receive()
            seen += len(m.get("body", b""))
            if seen > limit:
                raise HTTPException(413, "The file is too large")
            return m
        await self.inner(scope, counted, send)


app.add_middleware(BodyLimit)


def good_id(x):
    if not ID.fullmatch(x):
        raise HTTPException(422, "Bad id")
    return x


def read_image(upload: UploadFile):
    """Returns (bytes, suffix) of a real, readable picture. HEIC becomes PNG; everything else is kept as sent."""
    data = upload.file.read(MAX_UPLOAD + 1)
    if len(data) > MAX_UPLOAD:
        raise HTTPException(413, "The photo is larger than 25 MB")
    try:
        with Image.open(io.BytesIO(data)) as im:
            im.load()
            kind = im.format
            if min(im.size) < 64:
                raise HTTPException(422, "The photo is too small")
            if kind in ("JPEG", "MPO", "PNG", "WEBP"):
                return data, {"PNG": ".png", "WEBP": ".webp"}.get(kind, ".jpg")
            if kind in ("HEIF", "HEIC", "AVIF"):
                out = io.BytesIO()
                im.convert("RGB").save(out, "PNG", compress_level=1, icc_profile=im.info.get("icc_profile"))
                return out.getvalue(), ".png"
    except HTTPException:
        raise
    except Exception:
        raise HTTPException(422, "This file is not a photo I can read") from None
    raise HTTPException(422, f"{kind} pictures are not supported")


def free_disk_gb():
    return shutil.disk_usage(DATA).free / 2**30


# ---------------------------------------------------------------- health
@app.get("/health")
def health():
    try:
        name, free, total = subprocess.run(["nvidia-smi", "--query-gpu=name,memory.free,memory.total", "--format=csv,noheader,nounits"],
                                           capture_output=True, text=True, timeout=10, check=True).stdout.splitlines()[0].split(", ")
        gpu = {"name": name, "free_gb": round(int(free) / 1024, 1), "total_gb": round(int(total) / 1024, 1)}
    except (OSError, subprocess.SubprocessError, ValueError, IndexError):
        gpu = None
    with db.connect() as c:
        counts = {r["status"]: r["n"] for r in c.execute("SELECT status, count(*) n FROM jobs WHERE status IN ('queued','waiting','running') GROUP BY status")}
        warnings = [r["text"] for r in c.execute("SELECT text FROM notes WHERE key != 'worker_alive' ORDER BY at")]
        beat = c.execute("SELECT at FROM notes WHERE key='worker_alive'").fetchone()
        body = c.execute("SELECT id FROM mannequin WHERE current=1").fetchone()
    disk = round(free_disk_gb(), 1)
    if disk < MIN_FREE_DISK_GB:
        warnings.append(f"Only {disk} GB of disk is free on the server. New pictures are paused.")
    alive = bool(beat and time.time() - beat["at"] < 120)
    if not alive:
        warnings.append("The render worker is not running.")
    return {"ok": True, "gpu": gpu, "queue": counts, "worker_running": alive, "can_pause_others": Path(GPU_COMMAND).exists(),
            "disk_free_gb": disk, "has_mannequin": bool(body), "warnings": warnings}


# ---------------------------------------------------------------- wardrobe
@app.post("/items/ingest")
def ingest(photo: UploadFile = File(), id: str = Form(), slot: str | None = Form(None)):
    good_id(id)
    if slot and slot not in SLOTS:
        raise HTTPException(422, "Unknown slot")
    data, suffix = read_image(photo)
    digest = hashlib.sha256(data).hexdigest()[:20]
    folder = DATA / "items" / id
    folder.mkdir(parents=True, exist_ok=True)
    name = f"{digest}{suffix}"
    tmp = folder / (name + ".tmp")
    tmp.write_bytes(data)
    tmp.replace(folder / name)
    try:
        found = helper("ingest", photo=str(folder / name), out=str(folder), slot=slot)
    except RuntimeError as e:
        raise HTTPException(503, f"Could not process the photo: {e}") from e
    with db.connect() as c:
        old = c.execute("SELECT file FROM items WHERE id=?", (id,)).fetchone()
        c.execute("INSERT INTO items(id,slot,description,file,photo_hash,detected,updated) VALUES(?,?,?,?,?,?,?) "
                  "ON CONFLICT(id) DO UPDATE SET slot=excluded.slot, description=excluded.description, file=excluded.file, "
                  "photo_hash=excluded.photo_hash, detected=excluded.detected, updated=excluded.updated",
                  (id, found["slot"], found["description"], name, digest, json.dumps(found), time.time()))
        row = c.execute("SELECT * FROM items WHERE id=?", (id,)).fetchone()
    if old and old["file"] != name:
        (folder / old["file"]).unlink(missing_ok=True)
    return db.item_json(row)


class ItemIn(BaseModel):
    slot: str
    description: str = Field(min_length=3, max_length=300)
    active: bool = True
    details: dict = {}


@app.put("/items/{id}")
def save_item(id: str, item: ItemIn):
    if item.slot not in SLOTS:
        raise HTTPException(422, "Unknown slot")
    if len(json.dumps(item.details)) > 20_000:
        raise HTTPException(413, "Too many details")
    with db.connect() as c:
        done = c.execute("UPDATE items SET slot=?, description=?, active=?, details=?, saved=1, updated=? WHERE id=?",
                         (item.slot, item.description, item.active, json.dumps(item.details), time.time(), good_id(id))).rowcount
        if not done:
            raise HTTPException(404, "Send the photo first")
        row = c.execute("SELECT * FROM items WHERE id=?", (id,)).fetchone()
        if item.slot == "footwear" and item.active:
            queue_shoe(c, row)
    return db.item_json(row)


@app.get("/items")
def items():
    with db.connect() as c:
        return [db.item_json(r) for r in c.execute("SELECT * FROM items WHERE saved=1 ORDER BY updated")]


@app.delete("/items/{id}")
def delete_item(id: str):
    with db.connect() as c:
        c.execute("DELETE FROM items WHERE id=?", (good_id(id),))
    shutil.rmtree(DATA / "items" / id, ignore_errors=True)
    return {"ok": True}


@app.get("/items/{id}/{which}")
def item_image(id: str, which: str):
    with db.connect() as c:
        row = c.execute("SELECT file FROM items WHERE id=?", (good_id(id),)).fetchone()
    if not row or which not in ("photo", "cutout"):
        raise HTTPException(404, "Not found")
    f = DATA / "items" / id / (row["file"] if which == "photo" else "cutout.webp")
    if not f.exists():
        raise HTTPException(404, "Not found")
    return FileResponse(f)


# ---------------------------------------------------------------- body photo
@app.post("/mannequin")
def mannequin(photo: UploadFile = File()):
    data, suffix = read_image(photo)
    id = hashlib.sha256(data).hexdigest()[:20]
    work = Path("/dev/shm") / f"nextfit-check-{uuid.uuid4().hex}"  # memory only: the plain photo never touches the disk
    work.mkdir(mode=0o700)
    try:
        (work / f"body{suffix}").write_bytes(data)
        res = helper("check_body", photo=str(work / f"body{suffix}"), work=str(work))
    except RuntimeError as e:
        raise HTTPException(503, f"Could not check the photo: {e}") from e
    finally:
        shutil.rmtree(work, ignore_errors=True)
    if res["problems"]:
        raise HTTPException(422, " ".join(res["problems"]))
    vault.write(DATA / "mannequin" / f"{id}.photo", data)
    with db.connect() as c:
        c.execute("UPDATE mannequin SET current=0")
        c.execute("INSERT OR REPLACE INTO mannequin(id,suffix,created,current) VALUES(?,?,?,1)", (id, suffix, time.time()))
        c.execute("UPDATE jobs SET status='cancelled', note='The body photo was replaced' WHERE status IN ('queued','waiting')")
        for r in c.execute("SELECT * FROM items WHERE slot='footwear' AND active=1 AND saved=1").fetchall():
            queue_shoe(c, r)
    return {"ok": True, "id": id, "size": res["size"]}


# ---------------------------------------------------------------- renders
class OutfitIn(BaseModel):
    date: str = Field(pattern=DATE)
    topId: str
    bottomId: str
    footwearId: str
    layerId: str | None = None
    watchId: str | None = None
    replaces: str | None = None


class RenderIn(BaseModel):
    outfits: list[OutfitIn] = Field(min_length=1, max_length=14)


def outfit_hash(person, parts):
    """Same inputs, same picture. The fit of pants counts only when it is not regular, so regular pants keep their hash."""
    def part(s, r):
        fit = json.loads(r["details"] or "{}").get("fit", "regular") if s == "bottom" else "regular"
        return (r["photo_hash"], r["description"]) + ((fit,) if fit != "regular" else ())
    key = [RENDER_VERSION, person, {s: part(s, r) for s, r in parts.items()}]
    return hashlib.sha256(json.dumps(key, sort_keys=True).encode()).hexdigest()[:24]


def add_job(c, kind, hash_, date, inputs):
    """A picture that exists is returned at once; a job that is already open is shared."""
    now = time.time()
    if kind == "outfit":
        done = c.execute("SELECT 1 FROM renders WHERE hash=?", (hash_,)).fetchone()
        if done and (DATA / "renders" / hash_ / "phone.webp").exists():
            c.execute("UPDATE renders SET last_used=? WHERE hash=?", (now, hash_))
            row = c.execute("SELECT id FROM jobs WHERE hash=? AND status='done' ORDER BY finished DESC", (hash_,)).fetchone()
            if row:
                return row["id"]
    row = c.execute("SELECT id, date FROM jobs WHERE hash=? AND status IN ('queued','waiting','running')", (hash_,)).fetchone()
    if row:
        c.execute("UPDATE jobs SET date=min(date,?) WHERE id=?", (date, row["id"]))
        return row["id"]
    id = uuid.uuid4().hex
    c.execute("INSERT INTO jobs(id,kind,hash,date,inputs,status,created) VALUES(?,?,?,?,?,'queued',?)", (id, kind, hash_, date, json.dumps(inputs), now))
    return id


def queue_shoe(c, row):
    """The shoe step depends only on the body and the shoe, so it is drawn once and reused by every outfit."""
    body = c.execute("SELECT id FROM mannequin WHERE current=1").fetchone()
    if not body or c.execute("SELECT 1 FROM shoes_ready WHERE mannequin=? AND photo_hash=?", (body["id"], row["photo_hash"])).fetchone():
        return
    add_job(c, "shoe", f"shoe-{body['id']}-{row['photo_hash']}", SHOE_DATE, {"mannequin": body["id"], "footwear": row["id"]})


def job_json(r):
    return {"jobId": r["id"], "hash": r["hash"], "date": r["date"], "status": r["status"], "note": r["note"], "seconds": r["seconds"],
            "ready": r["status"] == "done"}


@app.post("/render")
def render(req: RenderIn):
    if free_disk_gb() < MIN_FREE_DISK_GB:
        raise HTTPException(507, "The server's disk is almost full. New pictures are paused.")
    out = []
    with db.connect() as c:
        body = c.execute("SELECT id FROM mannequin WHERE current=1").fetchone()
        if not body:
            raise HTTPException(409, "Upload your body photo first")
        for o in req.outfits:
            wanted = {"top": o.topId, "bottom": o.bottomId, "footwear": o.footwearId, **({"layer": o.layerId} if o.layerId else {}),
                      **({"watch": o.watchId} if o.watchId else {})}
            parts = {s: c.execute("SELECT * FROM items WHERE id=?", (good_id(i),)).fetchone() for s, i in wanted.items()}
            if lost := [wanted[s] for s, r in parts.items() if r is None]:
                raise HTTPException(409, {"message": "The server does not have these items yet", "missing": lost})
            if o.replaces:
                c.execute("UPDATE jobs SET status='cancelled', note='Replaced' WHERE id=? AND status IN ('queued','waiting')", (good_id(o.replaces),))
            if parts["footwear"]["slot"] == "footwear":
                queue_shoe(c, parts["footwear"])
            id = add_job(c, "outfit", outfit_hash(body["id"], parts), o.date, {"mannequin": body["id"], **wanted})
            out.append(job_json(c.execute("SELECT * FROM jobs WHERE id=?", (id,)).fetchone()))
    return {"jobs": out}


def get_job(c, id):
    row = c.execute("SELECT * FROM jobs WHERE id=?", (good_id(id),)).fetchone()
    if not row:
        raise HTTPException(404, "Unknown job")
    return row


@app.get("/render/status/{job}")
def status(job: str):
    with db.connect() as c:
        return job_json(get_job(c, job))


@app.get("/render/{job}/image")
def image(job: str, size: str = "phone"):
    name = {"phone": "phone.webp", "full": "master.png", "thumb": "thumb.webp"}.get(size)
    with db.connect() as c:
        row = get_job(c, job)
        f = DATA / "renders" / row["hash"] / (name or "")
        if not name or row["kind"] != "outfit" or not f.is_file():
            raise HTTPException(404, "No picture yet")
        c.execute("UPDATE renders SET last_used=? WHERE hash=?", (time.time(), row["hash"]))
    return FileResponse(f)


@app.delete("/render/{job}")
def cancel(job: str):
    with db.connect() as c:
        c.execute("UPDATE jobs SET status='cancelled', note='Cancelled' WHERE id=? AND status IN ('queued','waiting')", (good_id(job),))
        return job_json(get_job(c, job))


# ---------------------------------------------------------------- backup
@app.put("/backup")
async def put_backup(request: Request):
    data = await request.body()
    try:
        body = json.loads(data)
        assert isinstance(body, dict) and "version" in body
        # The server keeps history for a year, even when the phone sends more.
        oldest = time.strftime("%Y-%m-%d", time.localtime(time.time() - KEEP_DAYS * 86400))
        body["outfits"] = [o for o in body.get("outfits", []) if str(o.get("date", "")) >= oldest]
    except (ValueError, AssertionError, AttributeError):
        raise HTTPException(422, "This is not a NextFit backup") from None
    vault.write(DATA / "backups" / f"{time.strftime('%Y%m%d-%H%M%S')}.backup", json.dumps(body).encode())
    # The app backs up after every change. Kept: the newest of each of the last 7 days and of the last 4 weeks.
    files = sorted((DATA / "backups").glob("*.backup"))
    days = {f.name[:8]: f for f in files}
    weeks = {time.strftime("%G%V", time.strptime(d, "%Y%m%d")): f for d, f in days.items()}
    for f in set(files) - set(list(days.values())[-7:]) - set(list(weeks.values())[-4:]):
        f.unlink(missing_ok=True)
    return {"ok": True, "saved_at": time.time()}


@app.get("/backup")
def get_backup():
    files = sorted((DATA / "backups").glob("*.backup"))
    if not files:
        raise HTTPException(404, "No backup yet")
    return Response(vault.read(files[-1]), media_type="application/json")


# ---------------------------------------------------------------- app updates
def latest_app():
    """What deploy/publish_app.py put here last, or None."""
    try:
        info = json.loads((APP_DIR / "latest.json").read_text())
    except (OSError, ValueError):
        return None
    return info if (APP_DIR / info.get("file", "")).is_file() and info.get("file") else None


def published_app():
    """latest_app(), or 404 when there is none."""
    info = latest_app()
    if not info:
        raise HTTPException(404, "No app version published yet")
    return info


@app.get("/app/latest")
def app_latest():
    info = published_app()
    return {k: info[k] for k in ("version", "build", "sha256", "size", "notes")}


@app.get("/app/apk")
def app_apk():
    info = published_app()
    return FileResponse(APP_DIR / info["file"], media_type="application/vnd.android.package-archive", filename=f"NextFit-{info['version']}.apk")
