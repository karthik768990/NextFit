#!/usr/bin/env python3
"""Run input clean-up on the whole dataset and draw before/after pairs: sheets/ingest.png"""
import csv, json, sys
from pathlib import Path
V = Path(__file__).resolve().parent
sys.path.insert(0, str(V.parent / "server"))
import yaml
from PIL import Image, ImageDraw, ImageFont
from pipeline.core import Vision, load_config, log
from pipeline.ingest.clean import clean_garment, load_srgb
D = V / "dataset"
jobs = [(r["id"], "clean", r["category"], D / r["file"]) for r in csv.DictReader(open(D / "manifest.csv")) if r["category"] != "person"]
cat = {j[0]: j[2] for j in jobs}
for o in yaml.safe_load((V / "outfits.yaml").read_text())["outfits"]:
    for k in ("bottom", "top", "layer", "footwear"):
        if k in o and o[k]["input"] != "clean":
            jobs.append((o[k]["id"], o[k]["input"], cat[o[k]["id"]], next((D / "degraded" / o[k]["input"]).glob(o[k]["id"] + ".*"))))
cfg, rows, bad = load_config(), [], []
with Vision() as v:
    for i, kind, c, p in jobs:
        try:
            rows.append((i, kind, p, clean_garment(p, c, cfg, v, V / "runs/_cache/ingest")))
        except Exception as e:
            bad.append((i, kind, repr(e))); log(f"FAIL ingest {i} {kind}: {e!r}")
tw, th, cols = 150, 200, 6
W = Image.new("RGB", (cols * (2 * tw + 14), -(-len(rows) // cols) * (th + 24)), "#dddddd")
d, font = ImageDraw.Draw(W), ImageFont.load_default(size=13)
for n, (i, kind, p, out) in enumerate(rows):
    x, y, info = n % cols * (2 * tw + 14), n // cols * (th + 24), json.loads((out / "info.json").read_text())
    for k, im in enumerate((Image.fromarray(load_srgb(p)), Image.open(out / "prepared.png"))):
        im.thumbnail((tw, th)); W.paste(im, (x + k * tw, y + 20))
    d.text((x + 2, y + 2), f"{i} {kind} {info['garment_px_before']}>{info['garment_px_after']}px{' worn' if info['worn'] else ''}", fill="black", font=font)
W.save(V / "sheets/ingest.png"); log(f"INGEST DONE {len(rows)} ok, {len(bad)} failed {bad}")
