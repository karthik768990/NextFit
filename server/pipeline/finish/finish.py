"""Finishing: the person's own face and hair back, final x2 upscale, exports."""
import shutil
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from ..core import read_rgb, run_model, save_png
from ..render.regions import disk, has


def paste_face(image, photo, labels, feather=0.006):
    """Copy face and hair pixels from the original photo (enlarged without any AI model) onto the image."""
    h, w = image.shape[:2]
    own = cv2.resize(photo, (w, h), interpolation=cv2.INTER_LANCZOS4) if photo.shape[:2] != (h, w) else photo
    m = cv2.resize(has(labels, ("face", "hair", "glasses", "hat")).astype(np.uint8), (w, h), interpolation=cv2.INTER_NEAREST)
    f = max(2, int(h * feather))
    m = cv2.dilate(m, disk(f))
    ys, xs = np.where(m)
    if not len(ys):
        return image, None
    a = cv2.GaussianBlur(cv2.erode(m, disk(f // 2 + 1)).astype(np.float32), (0, 0), f / 2)[..., None] * (m[..., None] > 0)
    out = (image * (1 - a) + own * a).round().clip(0, 255).astype(np.uint8)
    return out, (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1)


def finish(states, person, cfg, vision, out_dir, work):
    """Writes master.png, phone.webp and thumb.webp per outfit. Returns {outfit: numbers}."""
    f, photo, labels, result = cfg["finish"], read_rgb(person / "photo.png"), np.asarray(Image.open(person / "labels.png")), {}
    ready = {}
    for o, s in states.items():
        t0 = time.time()
        image, d = read_rgb(s["canvas"]), Path(out_dir) / o
        rec = result[o] = {"upscale": f["upscale"]}
        if f["face_paste_back"]:
            image, _ = paste_face(image, photo, labels)
        ready[o] = save_png(image, d / "steps" / "before_upscale.png")
        if f["upscale"] == "fast":
            rec["upscale_s"] = vision("upscale", image=ready[o], out=d / "steps" / "upscaled.png", scale=2)["time_s"]
            ready[o] = d / "steps" / "upscaled.png"
        rec["finish_s"] = round(time.time() - t0, 1)
    if f["upscale"] == "quality":
        jobs, names = [], list(states)
        for o in names:
            seg = np.asarray(Image.open(states[o]["labels"]))
            mask = cv2.dilate((seg > 0).astype(np.uint8), disk(16)) * 255
            if f["face_paste_back"]:  # the face comes from the photo, so there is no need to redraw it
                mask[cv2.dilate(has(labels, ("face", "hair")).astype(np.uint8), disk(4)) > 0] = 0
            m = save_png(mask, Path(out_dir) / o / "steps" / "upscale_mask.png")
            jobs.append({"person": str(ready[o]), "garments": [str(m)], "slot": "person", "seed": 42})
        for o, res in zip(names, run_model("sd_upscale", jobs, cfg, work)):
            if res is None:  # never lose an outfit to the optional step
                d = Path(out_dir) / o / "steps"
                vision("upscale", image=ready[o], out=d / "upscaled.png", scale=2)
                ready[o], result[o]["upscale"] = d / "upscaled.png", "fast (quality mode failed)"
            else:
                ready[o] = res[0]
                result[o].update(upscale_s=res[1]["infer_time_s"], upscale_vram_gb=res[1]["peak_vram_gb_nvidiasmi"])
    for o, p in ready.items():
        d, image = Path(out_dir) / o, read_rgb(p)
        if f["face_paste_back"] and f["upscale"] != "off":  # upscalers redraw faces a little: restore the real one
            image, _ = paste_face(image, photo, labels)
        save_png(image, d / "master.png", level=6)
        im = Image.fromarray(image)
        im.save(d / "phone.webp", quality=f["webp_quality"], method=4)
        t = im.copy()
        t.thumbnail((f["thumbnail_px"], f["thumbnail_px"]), Image.LANCZOS)
        t.save(d / "thumb.webp", quality=85)
        result[o].update(size=f"{im.width}x{im.height}", master_mb=round((d / "master.png").stat().st_size / 1e6, 2),
                         phone_mb=round((d / "phone.webp").stat().st_size / 1e6, 2), thumb_kb=round((d / "thumb.webp").stat().st_size / 1e3, 1))
    return result
