"""After the clothes: shirt sleeves rolled up to just below the elbow, then the watch on the left wrist.

Both are touches on a finished outfit. When one does not work out, the outfit is kept without it ("skipped"), never failed."""
import cv2
import numpy as np
from PIL import Image

from ..core import log, read_rgb, run_model, save_png
from . import regions as R

SIZE = (768, 1024)
FOLD = 0.56   # where the rolled cuff sits, from shoulder (0) to wrist (1): a little below the elbow
WATCH_ON = "left"  # the wearer's left: the right side of a photo taken from the front


def arms(labels):
    """The arms hanging down, as on the body photo: [{side, shoulder, wrist, width}] in label pixels, side "left" or "right" of the wearer."""
    h, w = labels.shape
    top = R.rows(R.has(labels, ("top", "dress")))
    n, comp, stats, _ = cv2.connectedComponentsWithStats(R.has(labels, ("hands",)).astype(np.uint8))
    if top is None or n < 2:
        return []
    body = np.where(R.has(labels, ("top", "dress", "torso")))[1]
    centre = body.mean() if body.size else w / 2
    y_sh = int(top[0] + 0.12 * (top[1] - top[0]))
    cloth = np.where(R.has(labels, ("top", "dress", "arms"))[y_sh])[0]
    out = []
    for i in sorted(range(1, n), key=lambda i: -stats[i, cv2.CC_STAT_AREA])[:2]:
        x, y, bw, bh, area = stats[i]
        if area < 2e-5 * h * w or not cloth.size:
            continue
        xs = np.where(comp[y:y + max(2, bh // 8)] == i)[1]
        wrist = np.array([xs.mean(), y], float)
        right_of_photo = wrist[0] > centre
        width = max(bw * 1.05, 0.02 * w)
        edge = cloth.max() if right_of_photo else cloth.min()
        shoulder = np.array([edge - (0.55 if right_of_photo else -0.55) * width, y_sh], float)
        out.append({"side": "left" if right_of_photo else "right", "shoulder": shoulder, "wrist": wrist, "width": width})
    return out if len({a["side"] for a in out}) == len(out) else out[:1]


def along(arm, f):
    return arm["shoulder"] + f * (arm["wrist"] - arm["shoulder"])


def band(shape, arm, f0, f1, wide):
    """A thick line along the arm from f0 to f1 (shares of shoulder -> wrist)."""
    m = np.zeros(shape, np.uint8)
    a, b = along(arm, f0), along(arm, f1)
    cv2.line(m, tuple(int(v) for v in a), tuple(int(v) for v in b), 1, max(1, int(arm["width"] * wide)))
    return m > 0


def bare_share(labels, arm, f0=FOLD + 0.08, f1=0.97):
    """How much of the forearm shows skin rather than sleeve."""
    b = band(labels.shape, arm, f0, f1, 0.7)
    skin, cloth = (R.has(labels, ("arms",)) & b).sum(), (R.has(labels, ("top", "dress")) & b).sum()
    return skin / max(1, skin + cloth)


def roll_mask(labels, rolled):
    """From a little above the fold down to the wrist; the hands stay, except where the cuff meets them."""
    m, wrists = np.zeros(labels.shape, bool), np.zeros(labels.shape, bool)
    for a in rolled:
        m |= band(labels.shape, a, FOLD - 0.07, 1.03, 1.6)
        wrists |= band(labels.shape, a, 0.97, 1.03, 3)
    return (m & ~(R.has(labels, ("hands",)) & ~wrists)).astype(np.uint8)


def feather(mask, px):
    m = cv2.dilate(mask.astype(np.uint8), R.disk(max(1, px // 2)))
    return np.clip(cv2.GaussianBlur(m.astype(np.float32), (0, 0), max(1.0, px / 2)), 0, 1)


def sleeves(group, state, cfg, vision, work):
    """group: [(outfit, description of the shirt that shows)]. Long sleeves of a button-up shirt are rolled up to just below the elbow."""
    seeds = cfg["render"]["seeds"][:cfg["render"].get("extra_best_of", 2)]
    jobs, views = [], {}
    for n, (o, text) in enumerate(group):
        s = state[o["id"]]
        canvas, labels = read_rgb(s["canvas"]), np.asarray(Image.open(s["labels"]))
        long_ = [a for a in arms(labels) if bare_share(labels, a) < 0.3]
        if not long_:
            s["steps"].append({"slot": "sleeves", "status": "skipped", "note": "the sleeves are already short"})
            continue
        box = R.box_for("top", labels, True)
        mask = R.cut(roll_mask(labels, long_) * 255, box, SIZE, nearest=True)
        person = save_png(R.cut(canvas, box, SIZE), s["dir"] / "sleeves_in.png")
        mfile = save_png(mask, s["dir"] / "sleeves_mask.png")
        prompt = (f"photo of a man wearing {text}, both sleeves neatly rolled up to just below the elbows with a folded cuff, "
                  "bare forearms and wrists, natural skin, same light")
        views[n] = (canvas, labels, box, long_)
        jobs += [{"person": str(person), "garments": [str(person)], "slot": "sleeves", "mask": str(mfile), "description": prompt, "seed": x, "item": n}
                 for x in seeds]
    outputs = run_model("flux_fill", jobs, cfg, work) if jobs else []
    for n, (canvas, labels, box, long_) in views.items():
        o, s = group[n][0], state[group[n][0]["id"]]
        before = R.cut(canvas, box)
        wh = (before.shape[1], before.shape[0])
        alpha = feather(R.cut(roll_mask(labels, long_), box, nearest=True) > 0, max(3, wh[0] // 150))
        best, tries = None, []
        for job, result in zip(jobs, outputs):
            if job["item"] != n:
                continue
            t = {"model": "flux_fill", "seed": job["seed"]}
            tries.append(t)
            if result is None:
                t["problems"] = ["model failed"]
                continue
            after = cv2.resize(read_rgb(result[0]), wh, interpolation=cv2.INTER_LANCZOS4)
            t["infer_time_s"], t["peak_vram_gb"] = result[1]["infer_time_s"], result[1]["peak_vram_gb_nvidiasmi"]
            seg = s["dir"] / f"sleeves_{job['seed']}_labels.png"
            vision("parse", image=save_png(after, s["dir"] / f"sleeves_{job['seed']}.png"), out=seg)
            new = cv2.resize(np.asarray(Image.open(seg)), wh, interpolation=cv2.INTER_NEAREST)
            local = [{**a, "shoulder": (a["shoulder"] - box[:2]), "wrist": (a["wrist"] - box[:2])} for a in long_]
            t["bare"] = round(min(bare_share(new, a) for a in local), 3)
            t["sleeve_kept"] = round(min(1 - bare_share(new, a, 0.25, FOLD - 0.1) for a in local), 3)
            t["problems"] = [p for p, bad in (("forearm still covered", t["bare"] < 0.45), ("upper sleeve lost", t["sleeve_kept"] < 0.6)) if bad]
            if not t["problems"] and (best is None or t["bare"] > best[0]["bare"]):
                best = (t, after)
        if best is None:
            s["steps"].append({"slot": "sleeves", "status": "skipped", "note": "the rolled sleeves did not look right", "tries": tries})
            log(f"SKIP {o['id']} sleeves: {[t.get('problems') for t in tries]}")
            continue
        out = save_png(R.put(canvas, best[1], box, alpha), s["dir"] / "sleeves.png")
        vision("parse", image=out, out=s["dir"] / "sleeves_labels.png")
        s.update(canvas=out, labels=s["dir"] / "sleeves_labels.png")
        s["steps"].append({"slot": "sleeves", "status": "ok", "model": "flux_fill", "seed": best[0]["seed"], "bare": best[0]["bare"], "tries": tries})


def watch(group, state, garments, cfg, vision, work):
    """group: outfits with a "watch". OmniTry puts it on; only the wrist around it is taken over."""
    seeds = cfg["render"]["seeds"][:cfg["render"].get("extra_best_of", 2)]
    jobs, views = [], {}
    for n, o in enumerate(group):
        s = state[o["id"]]
        canvas, labels = read_rgb(s["canvas"]), np.asarray(Image.open(s["labels"]))
        arm = next((a for a in arms(labels) if a["side"] == WATCH_ON), None)
        if arm is None:
            s["steps"].append({"slot": "watch", "status": "skipped", "note": "no wrist found", "garment": o["watch"]})
            continue
        box = R.box_for("top", labels, True)
        person = save_png(R.cut(canvas, box, SIZE), s["dir"] / "watch_in.png")
        views[n] = (canvas, labels, box, arm)
        jobs += [{"person": str(person), "garments": [str(garments[o["watch"]][0] / "prepared.png")], "slot": "watch", "seed": x, "item": n} for x in seeds]
    outputs = run_model("omnitry", jobs, cfg, work) if jobs else []
    for n, (canvas, labels, box, arm) in views.items():
        o = group[n]
        s = state[o["id"]]
        before = R.cut(canvas, box)
        wh = (before.shape[1], before.shape[0])
        # The wrist: just above the hand, as wide as a watch on it may reach.
        centre = arm["wrist"] - box[:2] + np.array([0, -0.15 * arm["width"]])
        disc = np.zeros(before.shape[:2], np.uint8)
        cv2.circle(disc, tuple(int(v) for v in centre), int(arm["width"] * 1.1), 1, -1)
        alpha = feather(disc > 0, max(3, int(arm["width"] * 0.25)))
        best, tries = None, []
        for job, result in zip(jobs, outputs):
            if job["item"] != n:
                continue
            t = {"model": "omnitry", "seed": job["seed"]}
            tries.append(t)
            if result is None:
                t["problems"] = ["model failed"]
                continue
            after = cv2.resize(read_rgb(result[0]), wh, interpolation=cv2.INTER_LANCZOS4)
            t["infer_time_s"], t["peak_vram_gb"] = result[1]["infer_time_s"], result[1]["peak_vram_gb_nvidiasmi"]
            diff = np.abs(after.astype(np.int16) - before).mean(2)
            t["change_at_wrist"] = round(float(diff[disc > 0].mean()), 2)
            t["change_elsewhere"] = round(float(diff[disc == 0].mean()), 2)
            # Drawn on the other wrist, or not at all: the left wrist hardly changes.
            t["problems"] = ["no watch on the left wrist"] if t["change_at_wrist"] < 3 * t["change_elsewhere"] + 4 else []
            if not t["problems"] and (best is None or t["change_at_wrist"] > best[0]["change_at_wrist"]):
                best = (t, after)
        if best is None:
            s["steps"].append({"slot": "watch", "status": "skipped", "note": "the watch did not come out right", "tries": tries, "garment": o["watch"]})
            log(f"SKIP {o['id']} watch: {[t.get('problems') for t in tries]}")
            continue
        out = save_png(R.put(canvas, best[1], box, alpha), s["dir"] / "watch.png")
        s["canvas"] = out  # the labels stay: a watch changes no garment
        s["steps"].append({"slot": "watch", "status": "ok", "model": "omnitry", "seed": best[0]["seed"], "garment": o["watch"], "tries": tries})
