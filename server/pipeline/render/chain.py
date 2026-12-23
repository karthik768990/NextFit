"""The chain, in the order of render.order: footwear -> trousers -> top -> (layer). Works on many outfits at once, so each model loads once per step."""
import shutil
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from .. import colour
from ..checks.checks import best_try, check_step, dark_share
from .. import models as M
from ..core import digest, log, read_rgb, save_png, write_json
from . import extras, rolled
from . import regions as R

SIZE = (768, 1024)
SHOE_SIZE = (896, 896)  # same pixel count as 768x1024, so the same speed
SLOTS = {"bottom": "bottom", "top": "top", "layer": "layer", "footwear": "shoe"}  # the drawers for each are in render.<key>_models
PARTS = ("bottom", "top", "layer", "footwear", "watch")


def render_step(slot, key, drawers, items, cfg, vision, work):
    """drawers: GarmentDrawer adapters, the first draws and the others are fallbacks.
    items: dicts with canvas, labels (paths), garment (ingest folder), dir, description. Returns one record per item."""
    r = cfg["render"]
    rounds = [(drawers[0], r["seeds"][:r["best_of"]])] + [(drawers[0], [s]) for s in r["extra_seeds"]] + [(d, r["seeds"][:1]) for d in drawers[1:]]
    records = [{"slot": key, "status": "failed", "tries": []} for _ in items]
    open_items = list(range(len(items)))
    for number, (drawer, seeds) in enumerate(rounds):
        model = drawer.name
        if not open_items:
            break
        if number:
            log(f"RETRY {key}: {len(open_items)} outfit(s) with {model}, seed {seeds}")
        jobs, views = [], {}
        for i in open_items:
            it = items[i]
            canvas, labels = read_rgb(it["canvas"]), np.asarray(Image.open(it["labels"]))
            # Some shoe drawers need to see the whole body to find the feet.
            close = r["crops"] and not (slot == "shoe" and drawer.sees_whole_body)
            box = R.box_for(slot, labels, close)
            square = slot == "shoe" and close
            person = save_png(R.cut(canvas, box, SHOE_SIZE if square else SIZE), it["dir"] / f"{key}_{model}_in.png")
            opening = keep = None
            if slot == "layer":
                opening = R.cut(R.layer_opening(labels, r["layer_open_width"]), box, nearest=True)
                keep = save_png(cv2.resize(opening, SIZE, interpolation=cv2.INTER_NEAREST), it["dir"] / "layer_open.png")
            views[i] = (canvas, labels, box, opening)
            jobs += drawer.jobs(person, it.get("image") or it["garment"] / "prepared.png", "top" if slot == "layer" else slot, seeds, i,
                                description=it["description"] if slot in ("top", "layer") else None, keep_mask=keep,
                                fit=it["info"].get("fit") if slot == "bottom" else None)
        outputs = drawer.run(jobs, cfg, work)
        still_open = []
        for i in open_items:
            canvas, labels, box, opening = views[i]
            it, rec, good = items[i], records[i], []
            before, old = R.cut(canvas, box), R.cut(labels, box, nearest=True)
            if r["crops"] and r["paste_back"]:  # parse the close-up again: much finer outlines than on the whole photo
                vision("parse", image=save_png(before, it["dir"] / f"{key}_before.png"), out=it["dir"] / f"{key}_before_labels.png")
                old = np.asarray(Image.open(it["dir"] / f"{key}_before_labels.png"))
            ref = it["info"]["colour"]
            median, own_dark = dark_share(read_rgb(it["garment"] / "reference.png"))
            for job, result in zip(jobs, outputs):
                if job["item"] != i:
                    continue
                t = {"model": model, "seed": job["seed"]}
                rec["tries"].append(t)
                if result is None:
                    t["problems"] = ["model failed"]
                    continue
                path, meta = result
                t.update(infer_time_s=meta["infer_time_s"], load_time_s=meta["load_time_s"], peak_vram_gb=meta["peak_vram_gb_nvidiasmi"], native=meta["resolution"])
                raw = read_rgb(path)
                seg = it["dir"] / f"{key}_{model}_{job['seed']}_labels.png"
                vision("parse", image=path, out=seg)
                wh = (before.shape[1], before.shape[0])
                new = cv2.resize(np.asarray(Image.open(seg)), wh, interpolation=cv2.INTER_NEAREST)
                after = cv2.resize(raw, wh, interpolation=cv2.INTER_AREA if raw.shape[1] > wh[0] else cv2.INTER_LANCZOS4)
                if r["paste_back"] and slot == "bottom" and drawer.redraws_hem:  # e.g. FASHN redraws the hem of the top
                    after, new = R.remove_false_hem(after, old, new)
                view_old = old
                if r["paste_back"] and slot == "shoe":
                    after, view_old, new = R.keep_trousers(before, after, old, new)
                alpha = R.change_mask(slot, view_old, new, opening) if r["paste_back"] else R.box_mask(old.shape) if r["crops"] else np.ones(old.shape, np.float32)
                if opening is not None and not r["paste_back"]:
                    alpha = alpha * (opening == 0)
                t["drift_outside"] = round(float(np.abs(after.astype(np.int16) - before)[R.change_mask(slot, view_old, new, opening) == 0].mean()), 2)
                if r["paste_back"]:
                    after = R.match_surroundings(before, after, view_old, new, alpha)
                    after = R.remove_outline(after, new, slot)
                garment = R.has(new, R.GARMENT[slot])
                if opening is not None:
                    garment &= opening == 0
                if garment.any():
                    cur = colour.stats(after, garment)
                    t["delta_e_raw"] = round(colour.delta_e(cur["mean"], ref["mean"]), 2)
                    if r["colour_correction"]:
                        after, t["colour"] = colour.correct(after, garment, ref, r["colour_strength_l"], r["colour_strength_ab"])
                result_canvas = R.put(canvas, after, box, alpha)
                now = R.cut(result_canvas, box)
                t["problems"], numbers = check_step(slot, before, now, alpha, view_old, new, cfg, r["paste_back"], opening)
                t.update(numbers)
                if garment.any():
                    ys, xs = np.where(garment)
                    white = np.where(garment[..., None], now, 255)[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
                    crop = save_png(white.astype(np.uint8), it["dir"] / f"{key}_{model}_{job['seed']}_garment.png")
                    t["dark"] = round(dark_share(now, garment, median)[1], 3)
                    if t["dark"] > own_dark + cfg["checks"]["max_extra_dark"]:
                        t["problems"].append("much darker than the garment")
                    t["similarity"] = vision("similarity", reference=it["garment"] / "reference.png", images=[crop])["scores"][0]
                if not t["problems"]:
                    good.append((t["similarity"], t["dark"], job["seed"], result_canvas, t))
            if not good:
                still_open.append(i)
                continue
            best = best_try(good, cfg["checks"]["dark_weight"])
            out = save_png(best[3], it["dir"] / f"{key}.png")
            vision("parse", image=out, out=it["dir"] / f"{key}_labels.png")
            it["canvas"], it["labels"] = out, it["dir"] / f"{key}_labels.png"
            rec.update(status="ok", model=model, seed=best[2], fallback=drawer is not drawers[0], retries=number, box=box,
                       **{k: best[4].get(k) for k in ("similarity", "dark", "delta_e_raw", "colour", "change_inside", "change_outside", "drift_outside")})
        open_items = still_open
    for i in open_items:
        log(f"FAIL {items[i]['name']} {key}: {records[i]['tries'][-1]['problems']}; the garment before it is kept")
    return records


def render(outfits, person, garments, cfg, vision, out_dir, work):
    """outfits: [{id, bottom, top, layer?, footwear}] with ids into garments {id: (ingest folder, info, description)}."""
    r = cfg["render"]
    state = {}
    for o in outfits:
        d = Path(out_dir) / o["id"] / "steps"
        d.mkdir(parents=True, exist_ok=True)
        shutil.copy2(person / "canvas.png", d / "start.png")
        state[o["id"]] = {"canvas": d / "start.png", "labels": person / "labels.png", "dir": d, "steps": []}
    for key in r["order"]:
        slot = SLOTS[key]
        group = [o for o in outfits if o.get(key)]
        if not group:
            continue
        items = []
        for o in group:
            folder, info, description = garments[o[key]]
            s = state[o["id"]]
            image = None
            if o.get("roll") and r.get("roll_sleeves", True) and key == ("layer" if o.get("layer") else "top"):
                # Sleeves rolled up in the shirt photo itself: the try-on model then draws the bare forearms.
                image = s["dir"] / f"{key}_rolled_garment.png"
                s["rolled"] = rolled.roll(folder, image)
                image = image if s["rolled"] else None
            items.append({"name": o["id"], "canvas": s["canvas"], "labels": s["labels"], "dir": s["dir"], "garment": folder, "info": info,
                          "description": description, "image": image})
        drawers = M.garment_drawers(r[f"{key}_models"])
        if key == "bottom" and any(it["info"].get("fit", "regular") != "regular" for it in items):
            drawers = [d for d in drawers if d.draws_fit] or drawers  # a fallback that cannot draw the fit would make it regular
        for o, it, rec in zip(group, items, render_step(slot, key, drawers, items, cfg, vision, work)):
            state[o["id"]].update(canvas=it["canvas"], labels=it["labels"])
            state[o["id"]]["steps"].append({**rec, "garment": o[key]})
    if r.get("roll_sleeves", True):
        extras.sleeves([(o, garments[o.get("layer") or o["top"]][2]) for o in outfits if o.get("roll")], state, cfg, vision, work)
    if r.get("watch", True):
        extras.watch([o for o in outfits if o.get("watch")], state, garments, cfg, vision, work)
    return state
