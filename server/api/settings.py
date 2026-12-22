"""Paths and limits shared by the API and the worker. Everything private lives in server/data, readable only by the owner."""
import os
from pathlib import Path

SERVER = Path(__file__).resolve().parents[1]
DATA = Path(os.environ.get("NEXTFIT_DATA", SERVER / "data"))
VISION_PY = SERVER / "envs/vision/.venv/bin/python"
PORT = int(os.environ.get("NEXTFIT_PORT", 8765))

MAX_UPLOAD = 25 * 2**20
MAX_PIXELS = 60_000_000
MAX_BACKUP = 30 * 2**20
KEEP_DAYS = 365
KEEP_STEP_DAYS = 14
MIN_FREE_DISK_GB = float(os.environ.get("NEXTFIT_MIN_DISK_GB", 20))

# Bump when a change in the render pipeline should make old pictures out of date.
RENDER_VERSION = 6  # 2: rolled sleeves and the watch; 3: sleeves drawn over a skin underpaint; 4: watch on a wrist close-up; 5: the cleanest watch try, not the smallest; 6: Insert Anything draws the watch from its photo over the whole wrist
SLOTS = ("bottom", "top", "layer", "footwear", "watch")
APP_DIR = DATA / "app"  # the newest NextFit APK and latest.json, written by deploy/publish_app.py

GPU_COMMAND = "/usr/local/sbin/nextfit-gpu"  # root-owned; installed by deploy/install-gpu-pause.sh
PAUSE_STATE = Path("/var/lib/gpupreempt/state.json")


def make_dirs():
    os.umask(0o077)
    for d in ("", "items", "mannequin", "renders", "steps", "cache", "backups", "batches", "app"):
        (DATA / d).mkdir(parents=True, exist_ok=True)
        (DATA / d).chmod(0o700)
