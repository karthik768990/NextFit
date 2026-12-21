#!/usr/bin/env python3
"""Automated validation. Every stage is resumable: run the same command again after an interruption.

  cd ~/project_playground/NextFit/validation
  PY=../server/envs/vision/.venv/bin/python
  $PY run_validation.py preflight                    PASS/FAIL list, no GPU work
  $PY run_validation.py plan                         what is done and what is left
  $PY run_validation.py render                       all variants, all outfits
  $PY run_validation.py render --variants V0 V6a --outfits o01 o04
  $PY run_validation.py metrics                      metrics/*.csv and plots
  $PY run_validation.py sheets                       blind zoom sheets and the score form
  $PY run_validation.py all                          preflight, render, metrics, sheets
  $PY run_validation.py reveal                       after scoring: open the key and summarise your scores
"""
import argparse
import csv
import fcntl
import json
import random
import shutil
import subprocess
import sys
from pathlib import Path

import yaml

V = Path(__file__).resolve().parent
SERVER = V.parent / "server"
sys.path.insert(0, str(SERVER))
from pipeline.core import MODELS, StateFile, digest, free_vram_gib, load_config, log  # noqa: E402

VARIANTS = yaml.safe_load((V / "variants.yaml").read_text())
KEYS = ("bottom", "top", "layer", "footwear")
SHEET_OUTFITS = ["o01", "o03", "o04", "o06", "o07", "o09"]
METRICS_PY = SERVER / "envs/metrics/.venv/bin/python"


def spec():
    """outfits.yaml in the form the pipeline takes; each garment+input pair is its own garment."""
    data, rows = yaml.safe_load((V / "outfits.yaml").read_text()), {r["id"]: r for r in csv.DictReader(open(V / "dataset/manifest.csv"))}
    garments, outfits = {}, []
    for o in data["outfits"]:
        new = {"id": o["id"]}
        for k in KEYS:
            if k not in o:
                continue
            i, kind = o[k]["id"], o[k]["input"]
            r = rows[i]
            f = V / "dataset" / r["file"] if kind == "clean" else next((V / "dataset/degraded" / kind).glob(i + ".*"))
            text = f"{r['colour_note']} {r['subtype']}".replace(",", "").replace(" / ", " and ")
            if k == "layer":
                text = f"an open unbuttoned {text} worn over a t-shirt"
            elif "shirt" in r["subtype"] and "T-shirt" not in r["subtype"] and "sweat" not in r["subtype"]:
                text += " with collar and front buttons"
            garments[f"{i}-{kind}"] = {"file": str(f), "category": k, "description": text}
            new[k] = f"{i}-{kind}"
        outfits.append(new)
    return str(V / "dataset" / rows[data["person"]]["file"]), garments, outfits


def preflight():
    rows = []

    def check(name, fn):
        try:
            ok, note = fn()
        except Exception as e:
            ok, note = False, f"{type(e).__name__}: {e}"[:150]
        rows.append(ok)
        print(f"  {'PASS' if ok else 'FAIL'}  {name:26s} {note}")

    print("PREFLIGHT")
    free = free_vram_gib()
    need = max(m[2] for m in MODELS.values()) + 4
    check("GPU memory", lambda: (free >= need, f"{free:.1f} GiB free, need {need} (largest model plus the helper)"))
    disk = shutil.disk_usage(V).free / 1e9
    check("Disk", lambda: (disk >= 25, f"{disk:.0f} GB free, need 25"))
    person, garments, outfits = spec()
    check("Inputs", lambda: (all(Path(p).exists() for p in [person, *(g["file"] for g in garments.values())]), f"{len(outfits)} outfits, {len(garments)} garment photos"))
    sizes = {}
    for lock in (SERVER / "models/weights.lock.json",):
        for repo in json.loads(lock.read_text()).values():
            base = SERVER / repo["path"]
            if base.exists():
                files = repo.get("files", {})
                missing = [f for f, x in (files.items() if isinstance(files, dict) else [])
                           if not (base / f).exists() or (isinstance(x, dict) and x.get("size") and (base / f).stat().st_size != x["size"])]
                sizes[repo["path"]] = missing
    check("Try-on weights", lambda: (len(sizes) >= 5 and not any(sizes.values()), f"{len(sizes)} sets, missing: {[k for k, m in sizes.items() if m] or 'none'}"))
    for d, lock in (("vision", "vision.lock.json"), ("sd-x4-upscaler", "lock.json")):
        check(f"Weights {d}", lambda: ((SERVER / "models" / d / lock).exists(), "verified at download"))
    for name, (runner, env, _) in MODELS.items():
        def imports():
            r = subprocess.run([SERVER / "envs" / env / ".venv/bin/python", SERVER / "pipeline/render/runners" / runner, "--check-imports"],
                               capture_output=True, text=True, timeout=600)
            return "IMPORTS OK" in r.stdout, "loads" if "IMPORTS OK" in r.stdout else (r.stderr.strip().splitlines() or ["no output"])[-1][:140]
        check(f"Model code {name}", imports)
    check("Metrics environment", lambda: ((lambda r: (r.returncode == 0, "loads" if r.returncode == 0 else r.stderr.strip()[-140:]))(
        subprocess.run([METRICS_PY, "-c", "import pyiqa, lpips, facenet_pytorch, matplotlib"], capture_output=True, text=True, timeout=600))))
    print("  =>", "PASS" if all(rows) else "FAIL")
    return all(rows)


def render(variants, only):
    from pipeline.run import run_batch, upscale_failed
    person, garments, outfits = spec()
    outfits = [o for o in outfits if not only or o["id"] in only]
    state, bad = StateFile(V / "state.json"), []
    for v in variants:
        log(f"=== VARIANT {v}: {len(outfits)} outfits")
        rec = run_batch(person, garments, outfits, load_config(VARIANTS[v]), V / "runs" / v, V / "runs/_cache")
        for o, r in rec.items():
            state.set(f"render/{v}/{o}", r["sig"], status=r["status"])
            if r["status"] != "ok":
                bad.append(f"{v}/{o}: " + ", ".join([s["slot"] for s in r["steps"] if s["status"] != "ok"] + (["upscale"] if upscale_failed(r) else [])))
    log(f"RENDER DONE. Incomplete outfits: {bad or 'none'}")


def plan(variants, only):
    _, _, outfits = spec()
    ids = [o["id"] for o in outfits if not only or o["id"] in only]
    print("variant  finished  incomplete  to do")
    for v in variants:
        recs = [json.loads(p.read_text()) for i in ids if (p := V / "runs" / v / i / "record.json").exists()]
        ok = sum(r["status"] == "ok" for r in recs)
        print(f"{v:8s} {ok:8d} {len(recs) - ok:11d} {len(ids) - len(recs):6d}")
    print("Changed settings or code make 'render' redo the outfits they affect; model images are reused from runs/_cache.")


def call_metrics(args):
    r = subprocess.run([METRICS_PY, V / "metrics.py", *args])
    if r.returncode:
        sys.exit("metrics stage failed")


def sheets(outfits):
    """Blind A/B/C zoom sheets at 100% of the largest output. Labels stay the same on a re-run."""
    import numpy as np
    from PIL import Image, ImageDraw, ImageFont
    names = ["V0", "V6a", "V6b"]
    ids = [o for o in outfits if all((V / "runs" / v / o / "master.png").exists() for v in names)]
    if not ids:
        sys.exit("Sheets need V0, V6a and V6b renders of at least one outfit")
    key_file = V / "sheets/.key.json"
    key = json.loads(key_file.read_text()) if key_file.exists() else {}
    big, small = ImageFont.load_default(size=54), ImageFont.load_default(size=26)
    tile = 700
    for o in ids:
        if sorted(key.get(o, {}).values()) != names:
            order = names[:]
            random.SystemRandom().shuffle(order)
            key[o] = dict(zip("ABC", order))
        ims = {v: Image.open(V / "runs" / v / o / "master.png").convert("RGB") for v in names}
        size = max((im.size for im in ims.values()), key=lambda s: s[1])
        rec = json.loads((V / "runs/V6a" / o / "record.json").read_text())
        seg = np.asarray(Image.open(rec["labels"]).resize(size, Image.NEAREST))
        centres = []
        for part, ids_, at in (("face", (1, 2), 0.5), ("top", (3, 4), 0.35), ("trousers", (5, 6), 0.45), ("footwear", (15,), 0.5)):
            ys, xs = np.where(np.isin(seg, ids_))
            if len(ys):
                y = int(ys.min() + at * (ys.max() - ys.min()))
                centres.append((part, int(np.median(xs)) if part != "footwear" else int(np.median(xs[xs <= (xs.min() + xs.max()) / 2])), y))  # one shoe, not the floor between them
        W = Image.new("RGB", (90 + (len(centres) + 1) * (tile + 12), 50 + 3 * (tile + 12)), "white")
        d = ImageDraw.Draw(W)
        for c, t in enumerate(["whole image", *(p for p, _, _ in centres)]):
            d.text((90 + c * (tile + 12), 12), t, fill="black", font=small)
        for r, letter in enumerate("ABC"):
            im, y = ims[key[o][letter]], 50 + r * (tile + 12)
            if im.width / im.height > size[0] / size[1] + 0.01:  # never distort: crop padding added by the baseline
                w = round(im.height * size[0] / size[1])
                im = im.crop(((im.width - w) // 2, 0, (im.width + w) // 2, im.height))
            im = im.resize(size, Image.LANCZOS) if im.size != size else im
            d.text((22, y + tile // 2), letter, fill="black", font=big)
            t = im.copy()
            t.thumbnail((tile, tile))
            W.paste(t, (90 + (tile - t.width) // 2, y))
            for c, (_, cx, cy) in enumerate(centres, 1):
                x0, y0 = min(max(cx - tile // 2, 0), size[0] - tile), min(max(cy - tile // 2, 0), size[1] - tile)
                W.paste(im.crop((x0, y0, x0 + tile, y0 + tile)), (90 + c * (tile + 12), y))
        W.save(V / "sheets" / f"zoom_{o}.png")
        log(f"SHEET sheets/zoom_{o}.png")
    key_file.write_text(json.dumps(key, indent=1))
    form = V / "sheets/scores.csv"
    head = ["sheet", "label", "sharpness(1-5)", "garment_accuracy(1-5)", "colour(1-5)", "artifacts(1-5, 5=none)", "comment"]
    old = list(csv.DictReader(open(form))) if form.exists() else []
    rows = {(r["sheet"], r["label"]): r for r in old if any((r[c] or "").strip() for c in head[2:])}  # never lose a score
    for o in ids:
        for x in "ABC":
            rows.setdefault((f"zoom_{o}", x), {"sheet": f"zoom_{o}", "label": x})
    with open(form, "w", newline="") as f:
        w = csv.DictWriter(f, head, restval="")
        w.writeheader()
        w.writerows(rows[k] for k in sorted(rows))
    print("Score in sheets/scores.csv, then run: run_validation.py reveal")


def reveal():
    key = json.loads((V / "sheets/.key.json").read_text())
    rows = list(csv.DictReader(open(V / "sheets/scores.csv")))
    cols = [c for c in rows[0] if "1-5" in c]
    scored = [r for r in rows if all(r[c].strip() for c in cols)]
    if len(scored) < len(rows):
        sys.exit(f"Only {len(scored)} of {len(rows)} rows are scored. Fill in sheets/scores.csv first.")
    out = {}
    for r in scored:
        out.setdefault(key[r["sheet"].removeprefix("zoom_")][r["label"]], []).append([float(r[c]) for c in cols])
    lines = [["variant", "sheets", *cols]] + [[v, len(x), *(round(sum(c) / len(c), 2) for c in zip(*x))] for v, x in sorted(out.items())]
    with open(V / "metrics/human_scores.csv", "w", newline="") as f:
        csv.writer(f).writerows(lines)
    for x in lines:
        print(*(f"{str(c):>24s}" for c in x))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("stage", choices=["preflight", "plan", "render", "metrics", "sheets", "all", "reveal"])
    ap.add_argument("--variants", nargs="+", choices=list(VARIANTS), default=list(VARIANTS))
    ap.add_argument("--outfits", nargs="+")
    ap.add_argument("--force", action="store_true", help="render even if preflight fails")
    a = ap.parse_args()
    if a.stage == "plan":
        return plan(a.variants, a.outfits)
    if a.stage == "reveal":
        return reveal()
    lock = open(V / ".run.lock", "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("Another validation run is active")
    if a.stage in ("preflight", "render", "all") and not preflight() and not a.force:
        sys.exit(1)
    if a.stage in ("render", "all"):
        render(a.variants, a.outfits)
    if a.stage in ("metrics", "all"):
        call_metrics([])
    if a.stage in ("sheets", "all"):
        sheets(a.outfits or SHEET_OUTFITS)


if __name__ == "__main__":
    main()
