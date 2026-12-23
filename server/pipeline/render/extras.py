"""After the clothes: shirt sleeves rolled up to just below the elbow, then the watch on the left wrist.

Both are touches on a finished outfit. When one does not work out, the outfit is kept without it ("skipped"), never failed."""
import cv2
import numpy as np
from PIL import Image

from .. import models as M
from ..core import log, read_rgb, save_png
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


FLAT = 8.0  # detail FLUX must add on the painted forearms; a try left as flat paint scored 5.9, drawn arms 10.8-13.2 (23 Dec)


def painted_detail(start, after, mask):
    """How much detail a try drew where the underpaint left flat skin: mean edge strength there. Low means FLUX kept the paint."""
    def edges(x):
        return np.abs(cv2.Laplacian(cv2.cvtColor(x, cv2.COLOR_RGB2GRAY), cv2.CV_64F))
    flat = (mask > 0) & (cv2.blur(edges(start), (9, 9)) < 1.5) & (cv2.cvtColor(start, cv2.COLOR_RGB2HSV)[..., 1] > 60)
    return float(edges(after)[flat].mean()) if flat.sum() > 500 else FLAT


def _fill(views, tag, mask_of, prompt_of, seeds, cfg, vision, work, init_of=None, strength=1.0):
    """One FLUX Fill round on each view's close-up ("now", SIZE). Returns {view: [(try record, close-up, its labels)]}.

    init_of(view, mask) may give a picture to start from instead of "now" (used with strength below 1)."""
    jobs, painter = [], M.inpainter(cfg)
    for n, v in views.items():
        m = mask_of(v)
        start = init_of(v, m) if init_of else None
        person = save_png(v["now"] if start is None else start, v["dir"] / f"{tag}_in.png")
        mask = save_png(m * 255, v["dir"] / f"{tag}_mask.png")
        jobs += painter.jobs(person, mask, prompt_of(v), seeds, n, strength=strength if start is not None else None)
    out = {n: [] for n in views}
    for job, result in zip(jobs, painter.run(jobs, cfg, work)):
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
        start = read_rgb(views[n]["dir"] / "forearms_in.png")
        mask = np.asarray(Image.open(views[n]["dir"] / "forearms_mask.png"))
        for t, after, new in results:
            t["bare"] = round(bare(views[n], new), 3)
            t["detail"] = round(painted_detail(start, after, mask), 2)
            t["problems"] = [p for p, bad in (("forearm still covered", t["bare"] < 0.5), ("forearm left as flat paint", t["detail"] < FLAT)) if bad]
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
        s["steps"].append({"slot": "sleeves", "status": "ok", "model": M.inpainter(cfg).name, "seed": v["final"][0]["seed"], "bare": v["final"][0]["bare"], "tries": v["tries"]})


WRIST = 1024  # the wrist close-up the watch is drawn on


def wrist_box(arm):
    """A square around the wrist, about five wrists wide: the hand, the wrist and the lower forearm."""
    side = int(arm["width"] * 5)
    c = arm["wrist"] + np.array([0, -0.3 * arm["width"]])
    x0, y0 = int(c[0] - side / 2), int(c[1] - side * 0.55)
    return np.array([x0, y0, x0 + side, y0 + side]), c - (x0, y0)


def watch_mask(before, after, centre, width):
    """Only the watch: what changed, joined up, around the wrist. 0-1 floats; None when no watch-sized change is there."""
    diff = np.abs(after.astype(np.int16) - before).mean(2)
    near = np.zeros(diff.shape, np.uint8)
    cv2.circle(near, tuple(int(v) for v in centre), int(width * 1.3), 1, -1)
    m = ((diff > 18) & (near > 0)).astype(np.uint8)
    k = max(3, int(width * 0.06))
    m = cv2.morphologyEx(cv2.morphologyEx(m, cv2.MORPH_OPEN, R.disk(k // 2)), cv2.MORPH_CLOSE, R.disk(k * 2))
    n, comp, stats, _ = cv2.connectedComponentsWithStats(m)
    if n < 2:
        return None
    big = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
    m = (comp == big).astype(np.uint8)
    holes = m.copy()
    cv2.floodFill(holes, None, (0, 0), 1)
    m |= 1 - holes  # the dial is one piece, even where it kept the colour of the skin
    area = m.sum() / width ** 2
    if not 0.12 < area < 2.5:
        return None
    return feather(cv2.dilate(m, R.disk(k)) > 0, k)


WATCH_SEEDS = [[2026], [123, 42]]  # one try; the others only when it fails. 2026 gave the watch turned with the wrist in all four tests (owner's pick)
SAME_WATCH = 0.45  # likeness to the owner's watch photo below which the try is another watch (Insert Anything gave 0.49-0.69, OmniTry's melted ones 0.07-0.30)


def wrist_area(labels, width):
    """The whole wrist with background on both sides (0/1): the model draws the wrist again with the watch on it, so the
    band goes behind the arm. A mask the shape of a watch only lets it lay one on top, which looks pasted on."""
    w = wrist.find(labels)
    if w is None:
        return None, None
    along = np.array([np.sin(w["tilt"]), np.cos(w["tilt"])])
    across = np.array([along[1], -along[0]])
    a, b = 0.55 * w["width"], 0.85 * w["width"]
    c = w["centre"] + along * 0.1 * w["width"]
    m = np.zeros(labels.shape, np.uint8)
    cv2.fillConvexPoly(m, np.round([c - along * a - across * b, c - along * a + across * b, c + along * a + across * b, c + along * a - across * b]).astype(np.int32), 1)
    return m, w


def watch(group, state, garments, cfg, vision, work):
    """group: outfits with a "watch". Insert Anything (FLUX Fill + Redux + its LoRA) draws the owner's watch from its photo
    onto a close-up of the left wrist, inside a mask over the whole wrist; only that area goes back into the picture.

    Before: OmniTry invented each watch (melted links, swapped dial colours); a pasted, bent copy of the photo floated in
    front of the arm. Insert Anything copies the watch and draws it worn."""
    views, drawer = {}, M.watch_drawer(cfg)
    for n, o in enumerate(group):
        s = state[o["id"]]
        canvas, labels = read_rgb(s["canvas"]), np.asarray(Image.open(s["labels"]))
        arm = next((a for a in arms(labels) if a["side"] == WATCH_ON), None)
        m = None
        if arm is not None:
            box, _ = wrist_box(arm)
            close = save_png(R.cut(canvas, box, (WRIST, WRIST)), s["dir"] / "watch_in.png")
            vision("parse", image=close, out=s["dir"] / "watch_in_labels.png")
            m, w = wrist_area(np.asarray(Image.open(s["dir"] / "watch_in_labels.png")), arm["width"])
        if m is None:
            s["steps"].append({"slot": "watch", "status": "skipped", "note": "no wrist found", "garment": o["watch"]})
            continue
        views[n] = {"canvas": canvas, "box": box, "close": close, "before": read_rgb(close), "area": m, "wrist": w,
                    "mask": save_png(m * 255, s["dir"] / "watch_area.png"), "folder": garments[o["watch"]][0], "tries": [], "best": None}
    for seeds in WATCH_SEEDS:
        todo = [n for n, v in views.items() if v["best"] is None]
        if not todo:
            break
        jobs = [j for n in todo for j in drawer.jobs(views[n]["close"], views[n]["folder"] / "clean.png", views[n]["mask"], seeds, n)]
        for job, result in zip(jobs, drawer.run(jobs, cfg, work)):
            v, s = views[job["item"]], state[group[job["item"]]["id"]]
            t = {"model": drawer.name, "seed": job["seed"]}
            v["tries"].append(t)
            if result is None:
                t["problems"] = ["model failed"]
                continue
            t["infer_time_s"], t["peak_vram_gb"] = result[1]["infer_time_s"], result[1]["peak_vram_gb_nvidiasmi"]
            raw = cv2.resize(read_rgb(result[0]), (WRIST, WRIST), interpolation=cv2.INTER_LANCZOS4)
            alpha = feather(cv2.dilate(v["area"], np.ones((15, 15), np.uint8)) > 0, 8)[..., None]
            after = (raw * alpha + v["before"] * (1 - alpha)).astype(np.uint8)
            save_png(after, s["dir"] / f"watch_{job['seed']}.png")
            found = watch_mask(v["before"], after, v["wrist"]["centre"], 2 * v["wrist"]["width"])
            if found is None:
                t["problems"] = ["no watch on the wrist"]
                continue
            inside = found > 0.5
            ys, xs = np.where(inside)
            crop = save_png(np.where(inside[..., None], after, 255)[ys.min():ys.max() + 1, xs.min():xs.max() + 1].astype(np.uint8), s["dir"] / f"watch_{job['seed']}_crop.png")
            t["similarity"] = vision("similarity", reference=v["folder"] / "reference.png", images=[crop])["scores"][0]
            t["problems"] = ["not the same watch"] if t["similarity"] < SAME_WATCH else []
            if not t["problems"] and v["best"] is None:  # the first good try, in seed order
                v["best"] = (t, after, alpha[..., 0])
    for n, v in views.items():
        o = group[n]
        s = state[o["id"]]
        if v["best"] is None:
            s["steps"].append({"slot": "watch", "status": "skipped", "note": "the watch did not come out right", "tries": v["tries"], "garment": o["watch"]})
            log(f"SKIP {o['id']} watch: {[t.get('problems') for t in v['tries']]}")
            continue
        t, after, alpha = v["best"]
        wh = (int(v["box"][2] - v["box"][0]), int(v["box"][3] - v["box"][1]))
        out = save_png(R.put(v["canvas"], cv2.resize(after, wh, interpolation=cv2.INTER_AREA), v["box"], cv2.resize(alpha, wh, interpolation=cv2.INTER_LINEAR)), s["dir"] / "watch.png")
        s["canvas"] = out  # the labels stay: a watch changes no garment
        s["steps"].append({"slot": "watch", "status": "ok", "model": drawer.name, "seed": t["seed"], "similarity": t["similarity"], "garment": o["watch"], "tries": v["tries"]})
