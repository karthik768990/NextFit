"""Input clean-up: never rejects a photo, always repairs it. Result of each garment is cached by content and settings."""
import io
import json
import shutil
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageCms, ImageOps

from .. import colour
from ..core import digest, log, read_labels, read_rgb, save_png, write_json

W, H = 768, 1024
ID = {"face": 1, "hair": 2, "top": 3, "dress": 4, "skirt": 5, "pants": 6, "arms": 12, "hands": 13, "legs": 14, "feet": 15}
WANT = {"top": ("top", "dress"), "layer": ("top", "dress"), "bottom": ("pants", "skirt")}


def load_srgb(path):
    """Upright, sRGB, on white when the file has transparency."""
    im = Image.open(path)
    icc = im.info.get("icc_profile")
    im = ImageOps.exif_transpose(im)
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        im = Image.alpha_composite(Image.new("RGBA", im.size, "white"), im)
    if icc and im.mode in ("RGB", "RGBA", "CMYK", "L"):
        try:
            im = ImageCms.profileToProfile(im.convert("RGB") if im.mode == "RGBA" else im, ImageCms.ImageCmsProfile(io.BytesIO(icc)),
                                           ImageCms.createProfile("sRGB"), outputMode="RGB")
        except ImageCms.PyCMSError:
            pass  # damaged or mismatched profile: treat the pixels as sRGB
    return np.asarray(im.convert("RGB"))


def bbox(mask, margin, shape, grid=1):
    ys, xs = np.where(mask)
    y0, y1, x0, x1 = max(0, ys.min() - margin), min(shape[0], ys.max() + 1 + margin), max(0, xs.min() - margin), min(shape[1], xs.max() + 1 + margin)
    return y0 // grid * grid, y1, x0 // grid * grid, x1  # the JPEG tool wants the crop to start on the block grid


def main_parts(mask, share=0.05):
    n, comp, st, _ = cv2.connectedComponentsWithStats(mask.astype(np.uint8))
    if n < 2:
        return mask.astype(bool)
    return np.isin(comp, [i for i in range(1, n) if st[i, 4] > share * st[1:, 4].max()])


def long_side(mask):
    ys, xs = np.where(mask)
    return int(max(np.ptp(ys), np.ptp(xs)) + 1)


def fill_hidden(rgb, mask, skin):
    """Close bites left by a hand or arm, and rebuild the fabric there by mirroring clean fabric next to it."""
    m = mask.astype(np.uint8) * 255
    tall = int(np.ptp(np.where(m)[0])) + 1
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (max(3, tall // 8 | 1), max(3, tall // 4 | 1)))
    pad = tall // 4 + 2
    closed = cv2.morphologyEx(cv2.copyMakeBorder(m, pad, pad, pad, pad, cv2.BORDER_CONSTANT), cv2.MORPH_CLOSE, k)[pad:-pad, pad:-pad]
    bite = (closed > 0) & (m == 0) & (cv2.dilate(skin.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0)
    if bite.sum() > 0.12 * mask.sum():  # large gaps are the garment's real outline, not a hidden spot
        bite[:] = False
    trim = max(2, tall // 300)
    full = cv2.erode(np.where(bite, 255, m).astype(np.uint8), np.ones((2 * trim + 1,) * 2, np.uint8)) > 0
    clean = (cv2.erode(np.where(bite, 0, m).astype(np.uint8), np.ones((2 * trim + 7,) * 2, np.uint8)) > 0)
    near_skin = cv2.dilate((skin | bite).astype(np.uint8), np.ones((31, 31), np.uint8)) > 0
    py, px = np.where(near_skin & full & ~clean)
    if len(py) and clean.any():
        _, lab = cv2.distanceTransformWithLabels((~clean).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
        cy, cx = np.where(clean)
        at = np.zeros((lab.max() + 1, 2), int)
        at[lab[cy, cx]] = np.stack([cy, cx], 1)
        near = at[lab[py, px]]
        far = np.clip(2 * near - np.stack([py, px], 1), 0, np.array(mask.shape) - 1)
        src = np.where(clean[far[:, 0], far[:, 1]][:, None], far, near)
        rgb = rgb.copy()
        rgb[py, px] = rgb[src[:, 0], src[:, 1]]
    return rgb, full, int(bite.sum())


def clean_garment(src, category, cfg, vision, cache):
    """Returns a folder with original.*, clean.png (RGBA), prepared.png (768x1024 on white) and info.json."""
    c = cfg["ingest"]
    src = Path(src)
    out = Path(cache) / f"{src.stem}_{digest(src, category, c, Path(__file__))}"
    if (out / "info.json").exists():
        return out
    out.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, out / f"original{src.suffix.lower()}")
    rgb, steps = load_srgb(src), []
    info = {"source": str(src), "category": category, "original_size": [rgb.shape[1], rgb.shape[0]], "steps": steps}
    tmp = out / "work"
    tmp.mkdir(exist_ok=True)

    def ask(op, a, name, **kw):
        res = vision(op, image=save_png(a, tmp / f"{name}_in.png"), out=tmp / f"{name}.png", **kw)
        return res, (read_labels(tmp / f"{name}.png") if (tmp / f"{name}.png").exists() else None)

    # Is the garment worn by someone?
    worn, want = False, [ID[x] for x in WANT.get(category, ())]
    if want and c["extract_worn"]:
        _, seg = ask("parse", rgb, "parse")
        share = {k: float((seg == v).mean()) for k, v in ID.items()}
        other = share["top"] + share["dress"] if category == "bottom" else share["pants"] + share["skirt"]
        worn = bool(np.isin(seg, want).any() and (share["face"] > 0.001 or (other > 0.01 and share["feet"] + share["arms"] > 0.002)))
        rough = np.isin(seg, want)
    if not worn:
        _, a = ask("alpha", rgb, "matte", size=1024)
        rough = a > 127
        if rough.mean() < 0.005:  # nothing found: keep the whole photo instead of failing
            rough = np.ones(rgb.shape[:2], bool)
            steps.append({"step": "background", "note": "no object found, whole photo kept"})
    rough = main_parts(rough)

    y0, y1, x0, x1 = bbox(rough, int(long_side(rough) * 0.08) + 8, rgb.shape, 16)
    crop, size = rgb[y0:y1, x0:x1], long_side(rough)
    info["garment_px_before"] = size
    if size > 2048:  # more than any model uses; shrinking also removes JPEG blocks
        f = 2048 / size
        crop = cv2.resize(crop, None, fx=f, fy=f, interpolation=cv2.INTER_AREA)
        steps.append({"step": "shrink", "factor": round(f, 3)})
    elif c["fix_jpeg"]:
        res, fixed = ask("dejpeg", crop, "dejpeg", below=c["jpeg_below"])
        if res["applied"]:
            crop = fixed
        steps.append({"step": "fix_jpeg", "estimated_quality": res["estimated_quality"], "applied": res["applied"]})
    if c["upscale"] and size < c["min_garment_px"]:
        scale = 2 if size * 2 >= c["min_garment_px"] else 4
        _, crop = ask("upscale", crop, "upscale", scale=scale)
        steps.append({"step": "upscale", "factor": scale})

    _, matte = ask("alpha", crop, "matte_hr", size=c["matte_size"])
    if worn:  # the matte holds the whole person: the parser picks the garment
        _, seg = ask("parse", crop, "parse_zoom")
        mask = main_parts(np.isin(seg, want) & (matte > 60))
        skin = np.isin(seg, [ID[x] for x in ("arms", "hands", "legs", "feet", "face")])
        crop, mask, hidden = fill_hidden(crop, mask, skin)
        s = max(1.0, max(crop.shape[:2]) / 500)
        alpha = np.clip((cv2.GaussianBlur(mask.astype(np.float32), (0, 0), s) - 0.5) * 4 + 0.5, 0, 1) * 255
        alpha = np.where(mask & (matte < 60), alpha, np.minimum(alpha, matte)).astype(np.uint8)
        steps.append({"step": "extract_worn", "rebuilt_px": hidden})
    else:
        keep = main_parts(matte > 60)
        alpha = np.where(cv2.dilate(keep.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0, matte, 0).astype(np.uint8)
        if not keep.any():
            alpha = np.full(crop.shape[:2], 255, np.uint8)
    # Unfringed edge: half-transparent pixels take the colour of the nearest solid garment pixel.
    solid = cv2.erode((alpha > 245).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    edge = (alpha > 0) & ~solid
    if solid.any() and edge.any():
        _, lab = cv2.distanceTransformWithLabels((~solid).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
        sy, sx = np.where(solid)
        at = np.zeros((lab.max() + 1, 2), int)
        at[lab[sy, sx]] = np.stack([sy, sx], 1)
        ey, ex = np.where(edge)
        near = at[lab[ey, ex]]
        crop = crop.copy()
        crop[ey, ex] = crop[near[:, 0], near[:, 1]]

    y0, y1, x0, x1 = bbox(alpha > 20, 2, alpha.shape)
    cut = np.dstack([crop, alpha])[y0:y1, x0:x1]
    save_png(cut, out / "clean.png", level=4)
    im = Image.fromarray(cut)
    f = min(W * 0.9 / im.width, H * 0.9 / im.height)
    im = im.resize((max(1, round(im.width * f)), max(1, round(im.height * f))), Image.LANCZOS)
    canvas = Image.new("RGB", (W, H), "white")
    canvas.paste(im, ((W - im.width) // 2, (H - im.height) // 2), im)
    save_png(np.asarray(canvas), out / "prepared.png", level=4)
    ref = Image.new("RGB", im.size, "white")
    ref.paste(im, (0, 0), im)
    save_png(np.asarray(ref), out / "reference.png")  # tight crop, for similarity scores
    info.update(worn=worn, garment_px_after=long_side(cut[..., 3] > 127), colour=colour.stats(cut[..., :3], cut[..., 3] > 200))
    shutil.rmtree(tmp)
    write_json(out / "info.json", info)
    log(f"OK   ingest {src.stem}: garment {info['garment_px_before']} -> {info['garment_px_after']} px"
        f"{', worn' if worn else ''}, " + ", ".join(s["step"] + (f" x{s['factor']}" if s["step"] == "upscale" else "") for s in steps if s.get("applied", True)))
    return out


def clean_person(src, scale, cfg, vision, cache):
    """Upright sRGB photo, enlarged once so that close-up renders keep their detail. Returns a folder."""
    src = Path(src)
    out = Path(cache) / f"person_{digest(src, scale, cfg['ingest']['fix_jpeg'], cfg['ingest']['jpeg_below'], Path(__file__))}"
    if (out / "info.json").exists():
        return out
    out.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src, out / f"original{src.suffix.lower()}")
    rgb = load_srgb(src)
    original = save_png(rgb, out / "photo.png")
    info, current = {"original_size": [rgb.shape[1], rgb.shape[0]], "scale": scale}, original
    if cfg["ingest"]["fix_jpeg"]:
        info["fix_jpeg"] = vision("dejpeg", image=original, out=out / "dejpeg.png", below=cfg["ingest"]["jpeg_below"])
        if info["fix_jpeg"]["applied"]:
            current = out / "dejpeg.png"
    if scale == 1:
        shutil.copy2(current, out / "canvas.png")
    else:
        vision("upscale", image=current, out=out / "canvas.png", scale=scale)
    vision("parse", image=out / "canvas.png", out=out / "labels.png")
    write_json(out / "info.json", info)
    return out
