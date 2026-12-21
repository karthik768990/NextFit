"""Long-lived helper process for the small vision models (parser, background removal, restoration, similarity).

Started and supervised by core.Vision. Reads one JSON request per line on stdin, answers one JSON line on stdout.
Images travel as files. Models load on first use and use about 2-6 GB of GPU memory in total.
"""
import json
import os
import sys
import time
import traceback
from pathlib import Path

os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1", TOKENIZERS_PARALLELISM="false", HF_HUB_DISABLE_TELEMETRY="1")
reply_to = os.fdopen(os.dup(1), "w", buffering=1)
os.dup2(2, 1)  # libraries may print; keep stdout clean for replies

import cv2  # noqa: E402
import numpy as np  # noqa: E402
import torch  # noqa: E402
from PIL import Image  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
M = ROOT / "models"
cache = {}
DEV = os.environ.get("NEXTFIT_DEVICE", "cuda")  # "cpu" lets the app add clothes while the GPU is busy
GPU = DEV == "cuda"


def model(name, make):
    if name not in cache:
        cache[name] = make()
    return cache[name]


def rgb(p):
    return np.asarray(Image.open(p).convert("RGB"))


def save(a, p):
    p = Path(p)
    tmp = p.with_name(p.stem + ".tmp.png")
    Image.fromarray(a).save(tmp, compress_level=1)
    os.replace(tmp, p)


def to_t(a):
    return torch.from_numpy(np.array(a)).to(DEV).permute(2, 0, 1)[None].float() / 255


def to_a(t):
    if not torch.isfinite(t).all():
        raise RuntimeError("the model returned NaN")
    return (t[0].clamp(0, 1).permute(1, 2, 0).float().cpu().numpy() * 255).round().astype(np.uint8)


def parse(image, out, **_):
    from fashn_human_parser import FashnHumanParser
    p = model("parser", lambda: FashnHumanParser(model_id=str(M / "fashn-vton/weights/fashn-human-parser"), device=DEV))
    save(p.predict(rgb(image)).astype(np.uint8), out)


def alpha(image, out, size=2048, net="birefnet-hr", **_):
    from transformers import AutoModelForImageSegmentation
    name = net
    net = model(name, lambda: AutoModelForImageSegmentation.from_pretrained(str(M / "vision" / name), trust_remote_code=True).to(DEV).eval())
    net = net.half() if GPU else net.float()
    a = rgb(image)
    x = torch.nn.functional.interpolate(to_t(a), (size, size), mode="bilinear", antialias=True, align_corners=False)
    mean, std = (torch.tensor(v, device=DEV).view(1, 3, 1, 1) for v in ([0.485, 0.456, 0.406], [0.229, 0.224, 0.225]))
    x = (x - mean) / std
    y = net(x.half() if GPU else x)[-1].sigmoid().float()
    y = torch.nn.functional.interpolate(y, a.shape[:2], mode="bilinear", antialias=True, align_corners=False)
    save(to_a(y)[..., 0], out)


def spandrel(name):
    from spandrel import ModelLoader
    return model(name, lambda: ModelLoader(device=DEV).load_from_file(str(M / "vision" / name)).eval())


def tiled(fn, x, scale, tile, pad):
    """Run fn on overlapping tiles and keep each tile's centre."""
    _, c, h, w = x.shape
    out = torch.empty((1, c, h * scale, w * scale), device="cpu")
    for y0 in range(0, h, tile):
        for x0 in range(0, w, tile):
            y1, x1 = min(y0 + tile, h), min(x0 + tile, w)
            a, b, c0, d = max(y0 - pad, 0), min(y1 + pad, h), max(x0 - pad, 0), min(x1 + pad, w)
            r = fn(x[:, :, a:b, c0:d])
            out[:, :, y0 * scale:y1 * scale, x0 * scale:x1 * scale] = \
                r[:, :, (y0 - a) * scale:(y1 - a) * scale, (x0 - c0) * scale:(x1 - c0) * scale].float().cpu()
    return out


def dejpeg(image, out, below=80, **_):
    """FBCNN estimates the JPEG quality itself; only clearly compressed images are changed."""
    net = spandrel("fbcnn_color.pth").model
    x = to_t(rgb(image))
    h, w = x.shape[2:]
    cy, cx = max(0, (h - 512) // 2) // 16 * 16, max(0, (w - 512) // 2) // 16 * 16
    quality = (1 - float(net(x[:, :, cy:cy + 512, cx:cx + 512])[1].mean())) * 100  # the network outputs 1 - quality
    applied = quality < below
    if applied:
        def fn(t):
            ph, pw = -t.shape[2] % 8, -t.shape[3] % 8
            return net(torch.nn.functional.pad(t, (0, pw, 0, ph), mode="replicate"))[0][:, :, :t.shape[2], :t.shape[3]]
        save(to_a(tiled(fn, x, 1, 512, 32)), out)
    return {"estimated_quality": round(quality, 1), "applied": applied}


def upscale(image, out, scale=2, **_):
    net = spandrel(f"RealESRGAN_x{scale}plus.pth")
    save(to_a(tiled(net, to_t(rgb(image)), scale, 512, 24)), out)


def similarity(reference, images, **_):
    from transformers import AutoModel
    net = model("dino", lambda: AutoModel.from_pretrained(str(M / "vision/dinov2-base")).to(DEV).eval())
    mean, std = (torch.tensor(v, device=DEV).view(1, 3, 1, 1) for v in ([0.485, 0.456, 0.406], [0.229, 0.224, 0.225]))

    def embed(p):
        a = rgb(p)
        side = max(a.shape[:2])
        sq = np.full((side, side, 3), 255, np.uint8)
        y, x = (side - a.shape[0]) // 2, (side - a.shape[1]) // 2
        sq[y:y + a.shape[0], x:x + a.shape[1]] = a
        t = torch.nn.functional.interpolate(to_t(sq), (448, 448), mode="bicubic", antialias=True).clamp(0, 1)
        return torch.nn.functional.normalize(net((t - mean) / std).last_hidden_state[:, 0], dim=-1)

    ref = embed(reference)
    return {"scores": [round(float((embed(p) * ref).sum()), 4) for p in images]}


def classify(image, labels, **_):
    """Zero-shot: which of the texts fits the picture best. labels: {key: [texts]}."""
    from transformers import CLIPModel, CLIPProcessor
    net, prep = model("clip", lambda: (CLIPModel.from_pretrained(str(M / "vision/fashion-clip")).to(DEV).eval(),
                                       CLIPProcessor.from_pretrained(str(M / "vision/fashion-clip"))))
    texts = [(k, t) for k, ts in labels.items() for t in ts]
    x = prep(text=[t for _, t in texts], images=Image.open(image).convert("RGB"), return_tensors="pt", padding=True).to(DEV)
    p = net(**x).logits_per_image[0].softmax(0).tolist()
    scores = {k: round(sum(v for (kk, _), v in zip(texts, p) if kk == k), 4) for k in labels}
    return {"scores": scores}


OPS = {f.__name__: f for f in (parse, alpha, dejpeg, upscale, similarity, classify)}

for line in sys.stdin:
    req = json.loads(line)
    t = time.perf_counter()
    try:
        if GPU:
            torch.cuda.reset_peak_memory_stats()
        with torch.inference_mode():
            res = OPS[req.pop("op")](**req) or {}
        if GPU:
            torch.cuda.synchronize()
        peak = round(torch.cuda.max_memory_allocated() / 2**30, 2) if GPU else 0.0
        res = {"ok": True, "time_s": round(time.perf_counter() - t, 2), "peak_vram_gb": peak, **res}
    except Exception as e:
        traceback.print_exc()
        if GPU:
            torch.cuda.empty_cache()
        res = {"ok": False, "error": f"{type(e).__name__}: {e}"[:400]}
    if GPU and torch.cuda.memory_reserved() > 6 * 2**30:
        torch.cuda.empty_cache()
    reply_to.write(json.dumps(res) + "\n")
