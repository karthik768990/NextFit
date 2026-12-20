#!/usr/bin/env python3
"""Automatic metrics for all finished renders. Called by run_validation.py (metrics environment). Writes metrics/*.csv and plots.

Images of different size are compared the way a viewer sees them: every crop is measured at the pixel size of the
largest output, so a small image counts as soft when it has to be enlarged to the same zoom.
"""
import csv
import json
import os
import sys
from pathlib import Path

V = Path(__file__).resolve().parent
SERVER = V.parent / "server"
os.environ.pop("HF_TOKEN", None)
os.environ.setdefault("TORCH_HOME", str(SERVER / "models/metrics"))
os.environ.setdefault("HF_HOME", str(SERVER / "models/metrics/hf"))
sys.path.insert(0, str(SERVER))

import cv2  # noqa: E402
import matplotlib  # noqa: E402
import numpy as np  # noqa: E402
import torch  # noqa: E402
import yaml  # noqa: E402
from PIL import Image  # noqa: E402
from skimage.metrics import peak_signal_noise_ratio, structural_similarity  # noqa: E402

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
from pipeline import colour  # noqa: E402
from pipeline.core import Vision, load_config, log, save_png  # noqa: E402
from pipeline.ingest.clean import load_srgb  # noqa: E402
from pipeline.render import regions as R  # noqa: E402

OUT = V / "metrics"
SLOT = {"bottom": "bottom", "top": "top", "layer": "layer", "footwear": "shoe"}
Image.MAX_IMAGE_PIXELS = None


def tensor(a):
    return torch.from_numpy(np.array(a)).permute(2, 0, 1)[None].float().cuda() / 255


def fit(im, size, nearest=False):
    """To the common size without distortion: the baseline's extra padding is cropped away first."""
    if im.width / im.height > size[0] / size[1] + 0.01:
        w = round(im.height * size[0] / size[1])
        im = im.crop(((im.width - w) // 2, 0, (im.width - w) // 2 + w, im.height))
    return im.resize(size, Image.NEAREST if nearest else Image.LANCZOS) if im.size != size else im


def cleanup_fidelity(vision):
    """Repair the synthetic bad copies and compare with the clean original. 'before' is the bad copy, only enlarged."""
    import lpips
    import csv as c
    net = lpips.LPIPS(net="alex", verbose=False).cuda().eval()
    cfg, tmp = load_config()["ingest"], V / "runs/_cache/fidelity"
    tmp.mkdir(parents=True, exist_ok=True)
    manifest = {r["id"]: r for r in c.DictReader(open(V / "dataset/manifest.csv"))}
    rows = []
    for d in c.DictReader(open(V / "dataset/degraded.csv")):
        if d["id"] == "u_shoe":
            continue  # its original is itself small and compressed, so it is no ground truth
        clean = Image.fromarray(load_srgb(V / "dataset" / manifest[d["id"]]["file"]))
        if max(clean.size) > 1600:
            clean.thumbnail((1600, 1600), Image.LANCZOS)
        bad = load_srgb(V / "dataset" / d["file"])
        cur = save_png(bad, tmp / "in.png")
        res = vision("dejpeg", image=cur, out=tmp / "dj.png", below=cfg["jpeg_below"])
        if res["applied"]:
            cur = tmp / "dj.png"
        scale = 1
        if max(bad.shape[:2]) < 1024:
            scale = 2 if max(bad.shape[:2]) * 2 >= 1024 else 4
            vision("upscale", image=cur, out=tmp / "up.png", scale=scale)
            cur = tmp / "up.png"
        row = {"id": d["id"], "kind": d["kind"], "estimated_quality": res["estimated_quality"], "jpeg_fix": res["applied"], "upscale": scale}
        ref = np.asarray(clean)
        for name, im in (("before", Image.fromarray(bad)), ("after", Image.open(cur).convert("RGB"))):
            a = np.asarray(im.resize(clean.size, Image.LANCZOS))
            with torch.inference_mode():
                lp = float(net(tensor(a) * 2 - 1, tensor(ref) * 2 - 1))
            row.update({f"psnr_{name}": round(peak_signal_noise_ratio(ref, a, data_range=255), 3),
                        f"ssim_{name}": round(structural_similarity(ref, a, channel_axis=2, data_range=255), 4), f"lpips_{name}": round(lp, 4)})
        rows.append(row)
    write(OUT / "cleanup_fidelity.csv", rows)
    return rows


def write(path, rows):
    keys = list(dict.fromkeys(k for r in rows for k in r))
    with open(path, "w", newline="") as f:
        w = csv.DictWriter(f, keys)
        w.writeheader()
        w.writerows(rows)


def face_model():
    """FaceNet (MIT code, VGGFace2 weights). InsightFace's models are not free for general use."""
    from facenet_pytorch import InceptionResnetV1
    try:
        return InceptionResnetV1(pretrained="vggface2").cuda().eval()
    except Exception as e:
        log(f"WARN face model unavailable ({e}); only the pixel difference of the face is reported")


def measure(vision):
    import pyiqa
    musiq = pyiqa.create_metric("musiq", device="cuda")
    faces = face_model()
    records = {}
    for p in sorted((V / "runs").glob("V*/o*/record.json")):
        records.setdefault(p.parent.parent.name, {})[p.parent.name] = json.loads(p.read_text())
    if not records:
        sys.exit("no renders found: run the render stage first")
    size = max((Image.open(V / "runs" / v / o / "master.png").size for v, r in records.items() for o in r), key=lambda s: s[1])
    tmp, rows, garment_rows = V / "runs/_cache/metrics", [], []
    tmp.mkdir(parents=True, exist_ok=True)
    for v, recs in records.items():
        for o, rec in recs.items():
            master = Image.open(V / "runs" / v / o / "master.png").convert("RGB")
            a = np.asarray(fit(master, size))
            labels = np.asarray(fit(Image.open(rec["labels"]), size, True))
            person = Path(rec["person"])
            photo = np.asarray(fit(Image.open(person / "photo.png").convert("RGB"), size))
            base_labels = np.asarray(fit(Image.open(person / "labels.png"), size, True))
            opening = R.layer_opening(labels, load_config()["render"]["layer_open_width"]) if "layer" in rec["garments"] else None
            sharp, quality, sims, des = [], [], [], []
            for k, folder in rec["garments"].items():
                m = R.has(labels, R.GARMENT[SLOT[k]])
                if opening is not None and k in ("top", "layer"):
                    m &= (opening == 0) if k == "layer" else (opening > 0)
                row = {"variant": v, "outfit": o, "garment": k, "item": rec["outfit"][k]}
                step = next((s for s in rec["steps"] if s["slot"] == k), {})
                row.update(status=step.get("status"), model=step.get("model"), seed=step.get("seed"))
                if m.sum() > 5000:
                    ys, xs = np.where(m)
                    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
                    crop, cm = a[y0:y1, x0:x1], m[y0:y1, x0:x1]
                    inner = cv2.erode(cm.astype(np.uint8), R.disk(12)) > 0  # leave the outline out: it is not fabric detail
                    lap = cv2.Laplacian(cv2.cvtColor(crop, cv2.COLOR_RGB2GRAY).astype(np.float32), cv2.CV_32F)
                    row["laplacian_var"] = round(float(lap[inner].var()), 2) if inner.any() else None
                    t = crop[:crop.shape[0] // 2 * 2]
                    patches = [t[y:y + 768, x:x + 768] for y in range(0, max(1, t.shape[0] - 383), 768) for x in range(0, max(1, t.shape[1] - 383), 768)]
                    covered = [cm[y:y + 768, x:x + 768].mean() for y in range(0, max(1, t.shape[0] - 383), 768) for x in range(0, max(1, t.shape[1] - 383), 768)]
                    best = [p for p, c in sorted(zip(patches, covered), key=lambda z: -z[1]) if min(p.shape[:2]) >= 224][:4] or [t]
                    with torch.inference_mode():
                        row["musiq"] = round(float(np.mean([float(musiq(tensor(p))) for p in best])), 3)
                    white = np.where(cm[..., None], crop, 255).astype(np.uint8)
                    f = min(1, 1024 / max(white.shape[:2]))
                    small = cv2.resize(white, None, fx=f, fy=f, interpolation=cv2.INTER_AREA)
                    clean_folder = Path(folder)
                    row["dino_similarity"] = vision("similarity", reference=clean_folder / "reference.png", images=[save_png(small, tmp / "g.png")])["scores"][0]
                    info = json.loads((clean_folder / "info.json").read_text())
                    cur = colour.stats(crop, cm)
                    row["delta_e2000"] = round(colour.delta_e(cur["mean"], info["colour"]["mean"]), 2)
                    sharp.append(row["laplacian_var"]); quality.append(row["musiq"]); sims.append(row["dino_similarity"]); des.append(row["delta_e2000"])
                garment_rows.append(row)
            # What must stay: background, face, hair and hands, away from anything dressed before or after.
            keys = ("top", "dress", "scarf", "pants", "skirt", "belt", "feet", "arms", "legs", "torso")
            touched = cv2.dilate((R.has(labels, keys) | R.has(base_labels, keys)).astype(np.uint8), R.disk(max(5, size[1] // 60))) > 0
            kept = np.abs(a.astype(np.int16) - photo).mean(2)
            face = R.has(base_labels, ("face", "hair"))
            row = {"variant": v, "outfit": o, "status": rec["status"], "laplacian_var": avg(sharp), "musiq": avg(quality), "dino_similarity": avg(sims), "delta_e2000": avg(des),
                   "outside_change": round(float(kept[~touched].mean()), 3), "face_pixel_diff": round(float(kept[face].mean()), 3),
                   "failures": sum(s["status"] != "ok" for s in rec["steps"]), "retries": sum(s.get("retries", 0) for s in rec["steps"]),
                   "fallbacks": sum(bool(s.get("fallback")) for s in rec["steps"]), "model_seconds": rec["model_seconds"], "peak_vram_gb": rec["peak_vram_gb"],
                   "master_mb": rec["finish"]["master_mb"], "phone_mb": rec["finish"]["phone_mb"], "thumb_kb": rec["finish"]["thumb_kb"]}
            fm = R.has(base_labels, ("face",))
            if faces is not None and fm.any():
                ys, xs = np.where(fm)
                c, h = ((ys.min() + ys.max()) // 2, (xs.min() + xs.max()) // 2), int((ys.max() - ys.min()) * 0.65)
                cut = lambda im: tensor(cv2.resize(im[max(0, c[0] - h):c[0] + h, max(0, c[1] - h):c[1] + h], (160, 160), interpolation=cv2.INTER_AREA)) * 2 - 1
                with torch.inference_mode():
                    row["face_similarity"] = round(float(torch.nn.functional.cosine_similarity(faces(cut(a)), faces(cut(photo)))), 4)
            rows.append(row)
            log(f"MEASURED {v}/{o}")
    write(OUT / "per_outfit.csv", rows)
    write(OUT / "per_garment.csv", garment_rows)
    return rows


def avg(x):
    x = [v for v in x if v is not None]
    return round(float(np.mean(x)), 4) if x else None


def summary(rows, fidelity):
    metrics = ["laplacian_var", "musiq", "dino_similarity", "delta_e2000", "outside_change", "face_pixel_diff", "face_similarity", "model_seconds", "peak_vram_gb", "master_mb", "phone_mb", "thumb_kb"]
    names = [v for v in yaml.safe_load((V / "variants.yaml").read_text()) if any(r["variant"] == v for r in rows)]
    common = set.intersection(*({r["outfit"] for r in rows if r["variant"] == v} for v in names))
    out = []
    for v in names:
        rs = [r for r in rows if r["variant"] == v and r["outfit"] in common]
        line = {"variant": v, "outfits": len(rs), "failures": sum(r["failures"] for r in rs), "retries": sum(r["retries"] for r in rs), "fallbacks": sum(r["fallbacks"] for r in rs)}
        for m in metrics:
            x = [r[m] for r in rs if r.get(m) is not None]
            line[f"{m}_mean"], line[f"{m}_sd"] = (round(float(np.mean(x)), 4), round(float(np.std(x)), 4)) if x else (None, None)
        out.append(line)
    write(OUT / "summary.csv", out)
    titles = {"laplacian_var": "Sharpness: Laplacian variance (higher = more detail)", "musiq": "Quality: MUSIQ (higher = better)", "dino_similarity": "Garment likeness: DINOv2 (higher = better)",
              "delta_e2000": "Colour error: ΔE2000 (lower = better)", "outside_change": "Change outside the clothes, 0-255 (lower = better)", "face_pixel_diff": "Face change, 0-255 (lower = better)",
              "face_similarity": "Face likeness: cosine (higher = better)", "model_seconds": "Model seconds per outfit", "peak_vram_gb": "Peak GPU memory, GB", "master_mb": "PNG master, MB", "phone_mb": "Phone WebP, MB", "thumb_kb": "Thumbnail, KB"}
    fig, axes = plt.subplots(4, 3, figsize=(15, 15))
    for ax, m in zip(axes.flat, metrics):
        x = np.arange(len(out))
        ax.bar(x, [l[f"{m}_mean"] or 0 for l in out], yerr=[l[f"{m}_sd"] or 0 for l in out], color="#3b6fb6", ecolor="#444", capsize=3, width=0.65)
        for k, v in enumerate(names):
            pts = [r[m] for r in rows if r["variant"] == v and r["outfit"] in common and r.get(m) is not None]
            ax.scatter([k] * len(pts), pts, s=9, color="#e07b39", zorder=3)
        ax.set_xticks(x, names)
        ax.set_title(titles[m], fontsize=10)
        ax.spines[["top", "right"]].set_visible(False)
    fig.suptitle(f"Bars: mean of {len(common)} outfits, lines: standard deviation, dots: single outfits", fontsize=11)
    fig.tight_layout(rect=(0, 0, 1, 0.98))
    fig.savefig(OUT / "metrics_by_variant.png", dpi=110)
    fig, axes = plt.subplots(1, 3, figsize=(13, 4))
    kinds = ["small", "jpeg", "small_jpeg"]
    for ax, (m, t) in zip(axes, (("psnr", "PSNR, dB (higher = better)"), ("ssim", "SSIM (higher = better)"), ("lpips", "LPIPS (lower = better)"))):
        for k, (w, c) in enumerate((("before", "#9aa5b1"), ("after", "#3b6fb6"))):
            ax.bar(np.arange(3) + k * 0.38, [np.mean([r[f"{m}_{w}"] for r in fidelity if r["kind"] == x]) for x in kinds], width=0.36, color=c, label=w)
        ax.set_xticks(np.arange(3) + 0.19, kinds)
        ax.set_title(t, fontsize=10)
        ax.spines[["top", "right"]].set_visible(False)
    axes[0].legend(frameon=False)
    fig.suptitle("Input clean-up compared with the clean original", fontsize=11)
    fig.tight_layout()
    fig.savefig(OUT / "cleanup_fidelity.png", dpi=110)
    print("\nvariant outfits fail fallback  sharpness  MUSIQ  DINO   dE00  outside  face_sim  seconds  VRAM")
    f = lambda v, n: f"{v:.{n}f}" if v is not None else "-"
    for l in out:
        print(f"{l['variant']:7s} {l['outfits']:7d} {l['failures']:4d} {l['fallbacks']:8d} {f(l['laplacian_var_mean'], 1):>10s} {f(l['musiq_mean'], 1):>6s} {f(l['dino_similarity_mean'], 3):>6s} {f(l['delta_e2000_mean'], 1):>5s}"
              f" {f(l['outside_change_mean'], 2):>8s} {f(l['face_similarity_mean'], 3):>9s} {f(l['model_seconds_mean'], 0):>8s} {f(l['peak_vram_gb_mean'], 1):>5s}")


def main():
    OUT.mkdir(exist_ok=True)
    with Vision() as vision:
        rows = measure(vision)
        old = OUT / "cleanup_fidelity.csv"
        if old.exists() and "--refresh" not in sys.argv:
            fid = [{k: float(v) if k[:4] in ("psnr", "ssim", "lpip") else v for k, v in r.items()} for r in csv.DictReader(open(old))]
        else:
            fid = cleanup_fidelity(vision)
    summary(rows, fid)
    log("METRICS DONE: metrics/summary.csv, per_outfit.csv, per_garment.csv, cleanup_fidelity.csv and two plots")


if __name__ == "__main__":
    main()
