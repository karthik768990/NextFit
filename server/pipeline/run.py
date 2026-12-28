#!/usr/bin/env python3
"""Run the pipeline on one or more outfits.

  envs/vision/.venv/bin/python -m pipeline.run --outfits FILE.yaml --out DIR [--only o01 o04] [--set finish.upscale=quality]
(run it from ~/project_playground/NextFit/server)

The outfits file: person: PATH, garments: {id: {file, category, description}}, outfits: [{id, bottom, top, layer?, footwear}]
"""
import argparse
import json
import sys
import time
from pathlib import Path

import yaml

from .core import SERVER, Vision, digest, load_config, log, write_json
from .finish.finish import finish
from .ingest.clean import clean_garment, clean_person
from .render.chain import PARTS, render

CODE = [p for p in sorted((SERVER / "pipeline").rglob("*.py")) if "runners" not in p.parts and p.name != "run.py"]


def upscale_failed(rec):
    """The fast upscaler stood in for the requested one: the image is usable, but the outfit is not finished."""
    return "failed" in rec.get("finish", {}).get("upscale", "")


def run_batch(person_file, garments, outfits, cfg, out_dir, cache, person_cache=None):
    """person_cache: where the prepared body photo goes, when it must not lie next to the garments. Returns {outfit id: record}. Finished outfits (same inputs, settings and code) are skipped."""
    out_dir, cache = Path(out_dir), Path(cache)
    records, todo = {}, []
    for o in outfits:
        files = [Path(garments[o[k]]["file"]) for k in PARTS if o.get(k)]
        texts = [garments[o[k]]["description"] for k in ("top", "layer") if o.get(k)] + [bool(o.get("roll"))] \
            + [f for k in ("bottom",) if o.get(k) and (f := garments[o[k]].get("fit", "regular")) != "regular"]
        sig = digest(Path(person_file), *files, texts, {k: cfg[k] for k in ("ingest", "render", "checks", "finish")}, *CODE)
        f = out_dir / o["id"] / "record.json"
        old = json.loads(f.read_text()) if f.exists() else {}
        if old.get("sig") == sig and not upscale_failed(old) and (out_dir / o["id"] / "master.png").exists():
            records[o["id"]] = old
            log(f"SKIP {o['id']} (done)")
        else:
            todo.append((o, sig))
    if not todo:
        return records
    with Vision() as vision:
        person = clean_person(person_file, cfg["render"]["canvas_scale"] if cfg["render"]["crops"] else 1, cfg, vision, Path(person_cache or cache / "ingest"))
        ready = {}
        for o, _ in todo:
            for k in PARTS:
                if o.get(k) and o[k] not in ready:
                    g = garments[o[k]]
                    folder = clean_garment(g["file"], g["category"], cfg, vision, cache / "ingest")
                    ready[o[k]] = (folder, {**json.loads((folder / "info.json").read_text()), "fit": g.get("fit", "regular")}, g["description"])
        t0 = time.time()
        states = render([o for o, _ in todo], person, ready, cfg, vision, out_dir, cache / "raw")
        wall = time.time() - t0
        done = finish(states, person, cfg, vision, out_dir, cache / "raw")
        helper_peak = vision.peak
    for o, sig in todo:
        s = states[o["id"]]
        tries = [t for st in s["steps"] for t in st.get("tries", [])]  # a skipped step may have made none
        rec = {"id": o["id"], "sig": sig, "status": "ok" if all(st["status"] in ("ok", "skipped") for st in s["steps"]) and not upscale_failed({"finish": done[o["id"]]}) else "partial",
               "outfit": o, "steps": s["steps"], "finish": done[o["id"]], "labels": str(s["labels"]), "person": str(person),
               "garments": {k: str(ready[o[k]][0]) for k in PARTS if o.get(k)},
               "model_seconds": round(sum(t.get("infer_time_s", 0) for t in tries) + done[o["id"]].get("upscale_s", 0), 1),
               "peak_vram_gb": max([t.get("peak_vram_gb", 0) for t in tries] + [done[o["id"]].get("upscale_vram_gb", 0), helper_peak]),
               "batch_render_wall_s": round(wall, 1)}
        write_json(out_dir / o["id"] / "record.json", rec)
        records[o["id"]] = rec
        log(f"{'OK  ' if rec['status'] == 'ok' else 'PART'} {o['id']}: {rec['model_seconds']} model-seconds, peak {rec['peak_vram_gb']} GB -> {out_dir / o['id'] / 'master.png'}")
    return records


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--outfits", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--only", nargs="*")
    ap.add_argument("--cache")
    ap.add_argument("--set", action="append", default=[], metavar="section.key=value")
    a = ap.parse_args()
    over = {}
    for s in a.set:
        path, value = s.split("=", 1)
        section, key = path.split(".")
        over.setdefault(section, {})[key] = yaml.safe_load(value)
    spec = yaml.safe_load(Path(a.outfits).read_text())
    outfits = [o for o in spec["outfits"] if not a.only or o["id"] in a.only]
    rec = run_batch(spec["person"], spec["garments"], outfits, load_config(over), a.out, a.cache or Path(a.out) / "_cache")
    sys.exit(any(r["status"] != "ok" for r in rec.values()))


if __name__ == "__main__":
    main()
