"""Long-lived helper of the API: turns a photo into a clean garment on the processor, so a busy GPU never blocks adding clothes.

One JSON request per line on stdin, one JSON line back. Runs in the vision environment."""
import json
import os
import shutil
import sys
import traceback
from pathlib import Path

reply = os.fdopen(os.dup(1), "w", buffering=1)
os.dup2(2, 1)

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

from pipeline import colour  # noqa: E402
from pipeline.core import Vision, read_rgb, save_png  # noqa: E402
from pipeline.ingest.clean import ID, WANT, bbox, load_srgb, main_parts  # noqa: E402
from pipeline.render.regions import has  # noqa: E402

from .clothing import GROUPS, TYPES, colour_name, describe, tone  # noqa: E402

vision = Vision("cpu")


def quick_clean(upright, slot, work):
    """A light cut-out for the wardrobe. The render cleans the original photo again with the large models on the GPU."""
    rgb = read_rgb(upright)
    want = [ID[x] for x in WANT.get(slot, ())]
    worn = False
    if want:
        vision("parse", image=upright, out=work / "parse.png")
        seg = np.asarray(Image.open(work / "parse.png"))
        worn = bool(np.isin(seg, want).any() and has(seg, ("face",)).mean() > 0.001)
    if not (work / "matte.png").exists():
        vision("alpha", image=upright, out=work / "matte.png", size=768, net="birefnet-lite")
    matte = np.asarray(Image.open(work / "matte.png"))
    keep = main_parts(np.isin(seg, want) & (matte > 60) if worn else matte > 60)
    if keep.mean() < 0.005:  # nothing found: show the whole photo instead of failing
        keep, matte = np.ones(rgb.shape[:2], bool), np.full(rgb.shape[:2], 255, np.uint8)
    y0, y1, x0, x1 = bbox(keep, 4, keep.shape)
    return np.dstack([rgb, np.where(keep, matte, 0).astype(np.uint8)])[y0:y1, x0:x1], worn


def group(upright, work):
    """Top, bottom or footwear, judged on the garment alone without its background."""
    vision("alpha", image=upright, out=work / "matte.png", size=768, net="birefnet-lite")
    matte = np.asarray(Image.open(work / "matte.png"))
    rgb, keep = read_rgb(upright), main_parts(matte > 60)
    if keep.mean() < 0.005:
        keep = np.ones(keep.shape, bool)
    y0, y1, x0, x1 = bbox(keep, 4, keep.shape)
    a = (matte[y0:y1, x0:x1, None] / 255.0) * (keep[y0:y1, x0:x1, None])
    white = (rgb[y0:y1, x0:x1] * a + 255 * (1 - a)).astype(np.uint8)
    s = vision("classify", image=save_png(white, work / "group.png"), labels=GROUPS)["scores"]
    return max(s, key=s.get)


def ingest(photo, out, slot=None, **_):
    out = Path(out)
    im = Image.fromarray(load_srgb(photo))
    im.thumbnail((1600, 1600), Image.LANCZOS)
    upright = save_png(np.asarray(im), out / "work" / "upright.png")
    (out / "work" / "matte.png").unlink(missing_ok=True)  # never one from an earlier photo
    family = "top" if slot == "layer" else slot
    if not family:
        family = slot = group(upright, out / "work")
    cut, worn = quick_clean(upright, slot, out / "work")
    white = Image.new("RGB", cut.shape[1::-1], "white")
    cut_im = Image.fromarray(cut)
    white.paste(cut_im, (0, 0), cut_im)
    scores = vision("classify", image=save_png(np.asarray(white), out / "work" / "white.png"), labels={k: v[2] for k, v in TYPES.items() if v[0] == family})["scores"]
    kind = max(scores, key=scores.get)
    lab = colour.stats(cut[..., :3], cut[..., 3] > 200)["median"]
    cut_im.thumbnail((1024, 1024), Image.LANCZOS)
    cut_im.save(out / "cutout.webp", quality=90)
    shutil.rmtree(out / "work")
    return {"type": kind, "type_scores": scores, "slot": slot, "colour_lab": lab, "colour_name": colour_name(lab), "tone": tone(lab),
            "description": describe(kind, lab, slot == "layer"), "worn": worn}


def check_body(photo, work, **_):
    """Is this photo usable as the mannequin? Returns the problems in plain words."""
    rgb = load_srgb(photo)
    work = Path(work)
    im = Image.fromarray(rgb)
    im.thumbnail((1600, 1600))
    vision("parse", image=save_png(np.asarray(im), work / "check.png"), out=work / "labels.png")
    seg, (h, w) = np.asarray(Image.open(work / "labels.png")), rgb.shape[:2]
    problems = []
    if h < 1000:
        problems.append(f"The photo is too small ({w}x{h}). It needs to be at least 1000 pixels high.")
    if not has(seg, ("face",)).any():
        problems.append("No face found. Use a photo from the front.")
    if not has(seg, ("feet",)).any():
        problems.append("Your feet are not visible. Step back so that the whole body is in the photo.")
    if not (has(seg, ("top", "dress")).any() and has(seg, ("pants", "skirt", "legs")).any()):
        problems.append("The whole body is not visible.")
    ys = np.where(seg > 0)[0]
    if len(ys) and np.ptp(ys) < 0.5 * seg.shape[0]:
        problems.append("You are too small in the photo. Stand closer, with your whole body still visible.")
    return {"problems": problems, "size": [w, h]}


OPS = {"ingest": ingest, "check_body": check_body}
for line in sys.stdin:
    req = json.loads(line)
    try:
        res = {"ok": True, **OPS[req.pop("op")](**req)}
    except Exception as e:
        traceback.print_exc()
        res = {"ok": False, "error": f"{type(e).__name__}: {e}"[:300]}
    reply.write(json.dumps(res) + "\n")
