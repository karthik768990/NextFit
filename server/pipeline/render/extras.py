"""After the clothes: shirt sleeves rolled up to just below the elbow, then the watch on the left wrist.

Both are touches on a finished outfit. When one does not work out, the outfit is kept without it ("skipped"), never failed."""
import cv2
import numpy as np
from PIL import Image

from ..core import log, read_rgb, run_model, save_png
from . import regions as R
from . import wrist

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
    out = np.array([arm["width"] * 0.18 * {"left": 1, "right": -1}.get(arm["side"], 0), 0.0])  # a sleeve reaches further out than the arm inside it
    a, b = along(arm, f0) + out, along(arm, f1) + out
    d = (b - a) / max(1e-6, np.linalg.norm(b - a))
    side = np.array([-d[1], d[0]]) * arm["width"] * wide / 2  # square ends: a round cap would reach into the body of the shirt
    cv2.fillConvexPoly(m, np.round([a - side, a + side, b + side, b - side]).astype(np.int32), 1)
    return m > 0


def bare_share(labels, arm, f0=FOLD + 0.08, f1=0.97):
    """How much of the forearm shows skin rather than sleeve."""
    b = band(labels.shape, arm, f0, f1, 0.7)
    skin, cloth = (R.has(labels, ("arms",)) & b).sum(), (R.has(labels, ("top", "dress")) & b).sum()
    return skin / max(1, skin + cloth)


def roll_mask(labels, rolled, f0, f1, wide):
    """A band along each arm from f0 to f1; the hands stay, except where a cuff may meet them."""
    m, wrists = np.zeros(labels.shape, bool), np.zeros(labels.shape, bool)
    for a in rolled:
        m |= band(labels.shape, a, f0, f1, wide)
        wrists |= band(labels.shape, a, 0.97, 1.03, 3)
    return (m & ~(R.has(labels, ("hands",)) & ~wrists)).astype(np.uint8)


def feather(mask, px):
    m = cv2.dilate(mask.astype(np.uint8), R.disk(max(1, px // 2)))
    return np.clip(cv2.GaussianBlur(m.astype(np.float32), (0, 0), max(1.0, px / 2)), 0, 1)


def underpaint(now, labels, rolled, mask):
    """The close-up with bare forearms roughly painted in: the band filled from around it, then a forearm in the colour of the hands."""
    hands = R.has(labels, ("hands",))
    if hands.sum() < 50:
        return None
    out = cv2.inpaint(now, mask, 9, cv2.INPAINT_TELEA)
    skin, wall = np.median(now[hands], axis=0), R.has(labels, ("background",))
    ys, xs = np.mgrid[:labels.shape[0], :labels.shape[1]]
    for a in rolled:
        # Outside the arm is wall: the sleeve that hung there must not be blended back in from its edges.
        d = a["wrist"] - a["shoulder"]
        x_axis = a["shoulder"][0] + (ys - a["shoulder"][1]) * d[0] / max(1e-6, d[1])
        outer = (mask > 0) & ((xs - x_axis) * (1 if a["side"] == "left" else -1) > 0)
        near = wall & (np.abs(xs - x_axis) < 3 * a["width"]) & (np.abs(ys - along(a, 0.8)[1]) < a["width"] * 3)
        if near.sum() > 50:
            out[outer] = np.median(now[near], axis=0)
    for a in rolled:
        arm = band(labels.shape, {**a, "side": None}, FOLD + 0.03, 1.0, 0.72)  # the forearm inside the sleeve: not shifted outward
        d = cv2.distanceTransform(arm.astype(np.uint8), cv2.DIST_L2, 5)
        shade = 0.8 + 0.2 * np.clip(d / max(1.0, d.max()), 0, 1)  # darker towards the edges, so it reads as round
        out[arm] = np.clip(skin * shade[arm, None], 0, 255).astype(np.uint8)
    return out


def _fill(views, tag, mask_of, prompt_of, seeds, cfg, vision, work, init_of=None, strength=1.0):
    """One FLUX Fill round on each view's close-up ("now", SIZE). Returns {view: [(try record, close-up, its labels)]}.

    init_of(view, mask) may give a picture to start from instead of "now" (used with strength below 1)."""
    jobs = []
    for n, v in views.items():
        m = mask_of(v)
        start = init_of(v, m) if init_of else None
        person = save_png(v["now"] if start is None else start, v["dir"] / f"{tag}_in.png")
        mask = save_png(m * 255, v["dir"] / f"{tag}_mask.png")
        jobs += [{"person": str(person), "garments": [str(person)], "slot": "sleeves", "mask": str(mask), "description": prompt_of(v), "seed": x, "item": n,
                  **({"strength": strength} if start is not None else {})} for x in seeds]
    out = {n: [] for n in views}
    for job, result in zip(jobs, run_model("flux_fill", jobs, cfg, work)):
        t = {"pass": tag, "seed": job["seed"]}
        v = views[job["item"]]
        v["tries"].append(t)
        if result is None:
            t["problems"] = ["model failed"]
            continue
        t.update(infer_time_s=result[1]["infer_time_s"], peak_vram_gb=result[1]["peak_vram_gb_nvidiasmi"])
        after = cv2.resize(read_rgb(result[0]), SIZE, interpolation=cv2.INTER_LANCZOS4)
        seg = v["dir"] / f"{tag}_{job['seed']}_labels.png"
        vision("parse", image=save_png(after, v["dir"] / f"{tag}_{job['seed']}.png"), out=seg)
        out[job["item"]].append((t, after, cv2.resize(np.asarray(Image.open(seg)), SIZE, interpolation=cv2.INTER_NEAREST)))
    return out


def sleeves(group, state, cfg, vision, work):
    """group: [(outfit, description of the shirt that shows)]. Long sleeves of a button-up shirt are rolled up to just below the elbow.

    Two small jobs instead of one large: first the forearms below the fold become bare skin, then a folded cuff is drawn around
    the fold. Asked for both at once, FLUX often drew the cuff at the wrist and kept the forearm covered. Even on its own, from
    a blank mask it kept redrawing sleeve, so the forearms are underpainted in the colour of the hands and FLUX refines that."""
    seeds = cfg["render"]["seeds"][:cfg["render"].get("extra_best_of", 2)]
    views = {}
    for n, (o, text) in enumerate(group):
        s = state[o["id"]]
        canvas, labels = read_rgb(s["canvas"]), np.asarray(Image.open(s["labels"]))
        long_ = [a for a in arms(labels) if bare_share(labels, a) < 0.6]  # a long sleeve measures 0.2-0.35 from the cuff and the hand edge
        if not long_:
            s["steps"].append({"slot": "sleeves", "status": "skipped", "note": "the sleeves are already short"})
            continue
        box = R.box_for("top", labels, True)
        scale = np.array([SIZE[0] / (box[2] - box[0]), SIZE[1] / (box[3] - box[1])])
        local = [{**a, "shoulder": (a["shoulder"] - box[:2]) * scale, "wrist": (a["wrist"] - box[:2]) * scale, "width": a["width"] * scale[0]} for a in long_]
        views[n] = {"o": o, "text": text, "canvas": canvas, "box": box, "arms": local, "dir": s["dir"], "tries": [],
                    "now": R.cut(canvas, box, SIZE), "labels": R.cut(labels, box, SIZE, nearest=True)}
    if not views:
        return

    def bare(v, new):
        return min(bare_share(new, a) for a in v["arms"])

    def kept(v, new):
        return min(1 - bare_share(new, a, 0.25, FOLD - 0.1) for a in v["arms"])

    # 1. Bare forearms below the fold.
    first = _fill(views, "forearms", lambda v: roll_mask(v["labels"], v["arms"], FOLD + 0.03, 1.03, 1.5),
                  lambda v: "photo of bare human forearms and wrists, natural skin, sleeves pushed up above the elbows, same light",  # naming the shirt here brought the sleeve back
                  seeds, cfg, vision, work, init_of=lambda v, m: underpaint(v["now"], v["labels"], v["arms"], m), strength=0.9)
    for n, results in first.items():
        good = []
        for t, after, new in results:
            t["bare"] = round(bare(views[n], new), 3)
            t["problems"] = ["forearm still covered"] if t["bare"] < 0.5 else []
            if not t["problems"]:
                good.append((t["bare"], after, new))
        if good:
            views[n].update(zip(("score", "now", "labels"), max(good, key=lambda g: g[0])))
            views[n]["ok"] = True
    # 2. The rolled cuff around the fold.
    second = {n: v for n, v in views.items() if v.get("ok")}
    if second:
        done = _fill(second, "cuff", lambda v: roll_mask(v["labels"], v["arms"], FOLD - 0.08, FOLD + 0.07, 1.4),
                     lambda v: f"photo of a man wearing {v['text']}, the sleeves neatly rolled up to just below the elbows with a thick folded cuff, "
                               "bare forearms, same fabric and pattern", seeds, cfg, vision, work)
        for n, results in done.items():
            best = None
            for t, after, new in results:
                t["bare"], t["sleeve_kept"] = round(bare(views[n], new), 3), round(kept(views[n], new), 3)
                t["problems"] = [p for p, bad in (("forearm covered again", t["bare"] < 0.45), ("upper sleeve lost", t["sleeve_kept"] < 0.6)) if bad]
                if not t["problems"] and (best is None or t["bare"] > best[0]["bare"]):
                    best = (t, after)
            views[n]["final"] = best
    for v in views.values():
        o, s = v["o"], state[v["o"]["id"]]
        if not v.get("final"):
            s["steps"].append({"slot": "sleeves", "status": "skipped", "note": "the rolled sleeves did not look right", "tries": v["tries"]})
            log(f"SKIP {o['id']} sleeves: {[(t['pass'], t.get('problems')) for t in v['tries']]}")
            continue
        canvas, box = v["canvas"], v["box"]
        before = R.cut(canvas, box)
        wh = (before.shape[1], before.shape[0])
        whole = roll_mask(R.cut(np.asarray(Image.open(s["labels"])), box, SIZE, nearest=True), v["arms"], FOLD - 0.08, 1.03, 1.5)
        alpha = feather(cv2.resize(whole, wh, interpolation=cv2.INTER_NEAREST) > 0, max(3, wh[0] // 150))
        after = cv2.resize(v["final"][1], wh, interpolation=cv2.INTER_LANCZOS4)
        out = save_png(R.put(canvas, after, box, alpha), s["dir"] / "sleeves.png")
        vision("parse", image=out, out=s["dir"] / "sleeves_labels.png")
        s.update(canvas=out, labels=s["dir"] / "sleeves_labels.png")
        s["steps"].append({"slot": "sleeves", "status": "ok", "model": "flux_fill", "seed": v["final"][0]["seed"], "bare": v["final"][0]["bare"], "tries": v["tries"]})


WRIST = 1024  # the wrist close-up OmniTry draws on


def wrist_box(arm):
    """A square around the wrist, about five wrists wide: the hand, the wrist and the lower forearm."""
    side = int(arm["width"] * 5)
    c = arm["wrist"] + np.array([0, -0.3 * arm["width"]])
    x0, y0 = int(c[0] - side / 2), int(c[1] - side * 0.55)
    return np.array([x0, y0, x0 + side, y0 + side]), c - (x0, y0)


BLEND = 0.35        # FLUX strength on the pasted watch: light and shadow only; at 0.5 it began to redraw the dial
REDRAWN = 13        # mean change on the blurred watch (0-255) above which FLUX made a different watch; 0.35 gave 8-10, 0.5 gave 14-15


def watch(group, state, garments, cfg, vision, work):
    """group: outfits with a "watch". The owner's own watch photo is wrapped round the left wrist of a close-up
    (wrist.wrap), then FLUX Fill blends it in at low strength. Only the watch and a thin rim round it are taken over.

    OmniTry, used before, drew the watch anew each time: melted links, swapped dial colours, a different size per seed."""
    seeds = cfg["render"]["seeds"][:cfg["render"].get("extra_best_of", 2)]
    jobs, views = [], {}
    for n, o in enumerate(group):
        s = state[o["id"]]
        canvas, labels = read_rgb(s["canvas"]), np.asarray(Image.open(s["labels"]))
        arm = next((a for a in arms(labels) if a["side"] == WATCH_ON), None)
        folder, _, text = garments[o["watch"]]
        put = None
        if arm is not None:
            box, _ = wrist_box(arm)
            close = R.cut(canvas, box, (WRIST, WRIST))
            vision("parse", image=save_png(close, s["dir"] / "watch_in.png"), out=s["dir"] / "watch_in_labels.png")
            put = wrist.wrap(close, np.asarray(Image.open(s["dir"] / "watch_in_labels.png")), folder / "clean.png", 1 if WATCH_ON == "left" else -1)
        if put is None:
            s["steps"].append({"slot": "watch", "status": "skipped", "note": "no wrist found", "garment": o["watch"]})
            continue
        pasted, alpha = put
        person = save_png(pasted, s["dir"] / "watch_paste.png")
        rim = cv2.dilate((alpha > 0.08).astype(np.uint8), R.disk(7))
        mask = save_png(rim * 255, s["dir"] / "watch_mask.png")
        views[n] = (canvas, box, pasted, alpha, rim, folder)
        prompt = f"photo of a man's wrist wearing a {text}, realistic, natural soft light, sharp detail"
        jobs += [{"person": str(person), "garments": [str(person)], "slot": "watch", "mask": str(mask), "description": prompt,
                  "strength": BLEND, "seed": x, "item": n} for x in seeds]
    outputs = run_model("flux_fill", jobs, cfg, work) if jobs else []
    for n, (canvas, box, pasted, alpha, rim, folder) in views.items():
        o = group[n]
        s = state[o["id"]]
        inside = alpha > 0.5
        ys, xs = np.where(inside)
        best, tries = None, []
        for job, result in zip(jobs, outputs):
            if job["item"] != n:
                continue
            t = {"model": "flux_fill", "seed": job["seed"]}
            tries.append(t)
            if result is None:
                t["problems"] = ["model failed"]
                continue
            after = cv2.resize(read_rgb(result[0]), (WRIST, WRIST), interpolation=cv2.INTER_LANCZOS4)
            save_png(after, s["dir"] / f"watch_{job['seed']}.png")
            t["infer_time_s"], t["peak_vram_gb"] = result[1]["infer_time_s"], result[1]["peak_vram_gb_nvidiasmi"]
            blur = [cv2.GaussianBlur(a.astype(np.float32), (0, 0), 4) for a in (after, pasted)]
            t["redrawn"] = round(float(np.abs(blur[0] - blur[1])[inside].mean()), 1)
            crop = np.where(inside[..., None], after, 255)[ys.min():ys.max() + 1, xs.min():xs.max() + 1].astype(np.uint8)
            t["similarity"] = vision("similarity", reference=folder / "reference.png", images=[save_png(crop, s["dir"] / f"watch_{job['seed']}_crop.png")])["scores"][0]
            t["problems"] = ["the watch was redrawn"] if t["redrawn"] > REDRAWN else []
            if not t["problems"] and (best is None or t["similarity"] > best[0]["similarity"]):  # the try most like the owner's photo
                best = (t, after)
        if best is None:
            s["steps"].append({"slot": "watch", "status": "skipped", "note": "the watch did not come out right", "tries": tries, "garment": o["watch"]})
            log(f"SKIP {o['id']} watch: {[t.get('problems') for t in tries]}")
            continue
        wh = (int(box[2] - box[0]), int(box[3] - box[1]))
        back = cv2.resize(feather(rim > 0, 4), wh, interpolation=cv2.INTER_LINEAR)
        out = save_png(R.put(canvas, cv2.resize(best[1], wh, interpolation=cv2.INTER_AREA), box, back), s["dir"] / "watch.png")
        s["canvas"] = out  # the labels stay: a watch changes no garment
        s["steps"].append({"slot": "watch", "status": "ok", "model": "flux_fill", "seed": best[0]["seed"], "garment": o["watch"], "tries": tries})
