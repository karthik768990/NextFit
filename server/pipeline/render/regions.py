"""Where to look and what may change: close-up boxes, paste-back masks and the opening of a layer."""
import cv2
import numpy as np

ID = {"background": 0, "face": 1, "hair": 2, "top": 3, "dress": 4, "skirt": 5, "pants": 6, "belt": 7, "bag": 8, "hat": 9, "scarf": 10,
      "glasses": 11, "arms": 12, "hands": 13, "legs": 14, "feet": 15, "torso": 16, "jewelry": 17}
GARMENT = {"top": ("top", "dress", "scarf"), "layer": ("top", "dress", "scarf"), "bottom": ("pants", "skirt", "belt"), "shoe": ("feet",)}
# What the step may repaint: the garment plus skin that a different cut can cover or uncover.
CHANGE = {"top": ("top", "dress", "scarf", "arms", "torso"), "layer": ("top", "dress", "scarf", "arms", "torso"),
          "bottom": ("pants", "skirt", "belt", "legs"), "shoe": ("feet",)}
PROTECT = {"top": ("face", "hair", "glasses", "hat", "hands"), "layer": ("face", "hair", "glasses", "hat", "hands"),
           "bottom": ("top", "dress", "scarf", "arms", "hands", "face", "hair"), "shoe": ("hands",)}
CLOTH = ("top", "dress", "skirt", "pants", "belt", "scarf")
FULL = 3 / 4


def has(labels, names):
    return np.isin(labels, [ID[n] for n in names])


def rows(mask, trim=0.002):
    """First and last row holding more than a speck of the mask."""
    r = np.where(mask.sum(1) > max(2, trim * mask.shape[1]))[0]
    return (int(r[0]), int(r[-1])) if len(r) else None


def box_for(slot, labels, crops):
    """Box (x0, y0, x1, y1) in canvas pixels. It may reach past the photo; cut() then repeats the edge pixels."""
    h, w = labels.shape
    person = labels > 0
    if not crops or not person.any():
        bw = max(w, h * FULL)
        bh = bw / FULL
        cx, cy = w / 2, h / 2
        return tuple(int(round(v)) for v in (cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2))
    top, bottom = rows(person)
    tall = bottom - top
    feet, aspect = rows(has(labels, ("feet",))), FULL
    if slot in ("top", "layer"):
        lower = [r[1] for n in (("top", "dress"), ("hands",), ("arms",)) if (r := rows(has(labels, n)))]
        y0, y1 = top - 0.03 * tall, max(lower or [top + 0.5 * tall]) + 0.06 * tall
        part = (labels > 0) & (np.arange(h)[:, None] < y1)
    elif slot == "bottom":
        p = rows(has(labels, ("pants", "skirt", "legs"))) or (int(top + 0.45 * tall), bottom)
        y0, y1 = p[0] - 0.10 * tall, bottom + 0.03 * tall
        part = (labels > 0) & (np.arange(h)[:, None] > p[0])
    else:
        f = feet or (int(bottom - 0.06 * tall), bottom)
        y0, y1, aspect = f[0] - 0.17 * tall, bottom + 0.05 * tall, 1.0
        part = (labels > 0) & (np.arange(h)[:, None] > f[0] - 0.05 * tall)
    xs = np.where(part.any(0))[0]
    cx, wide = (xs[0] + xs[-1]) / 2, (xs[-1] - xs[0]) * 1.12
    cy, high = (y0 + y1) / 2, y1 - y0
    high = max(high, wide / aspect)
    wide = high * aspect
    return tuple(int(round(v)) for v in (cx - wide / 2, cy - high / 2, cx + wide / 2, cy + high / 2))


def cut(a, box, size=None, nearest=False):
    x0, y0, x1, y1 = box
    h, w = a.shape[:2]
    pad = [max(0, -y0), max(0, y1 - h), max(0, -x0), max(0, x1 - w)]
    b = a[max(0, y0):min(h, y1), max(0, x0):min(w, x1)]
    if any(pad):
        b = cv2.copyMakeBorder(b, *pad, cv2.BORDER_CONSTANT if nearest else cv2.BORDER_REPLICATE)
    if size and (b.shape[1], b.shape[0]) != tuple(size):
        shrink = size[0] < b.shape[1]
        b = cv2.resize(b, size, interpolation=cv2.INTER_NEAREST if nearest else cv2.INTER_AREA if shrink else cv2.INTER_LANCZOS4)
    return b


def put(canvas, patch, box, alpha):
    """Blend patch (box-sized) into a copy of the canvas. Where alpha is 0 the canvas stays bit-identical."""
    x0, y0, x1, y1 = box
    h, w = canvas.shape[:2]
    cx0, cy0, cx1, cy1 = max(0, x0), max(0, y0), min(w, x1), min(h, y1)
    sub = (slice(cy0 - y0, cy1 - y0), slice(cx0 - x0, cx1 - x0))
    out = canvas.copy()
    view, a = out[cy0:cy1, cx0:cx1], alpha[sub][..., None].astype(np.float32)
    mixed = (view * (1 - a) + patch[sub] * a).round().clip(0, 255).astype(np.uint8)
    out[cy0:cy1, cx0:cx1] = np.where(a > 0, mixed, view)
    return out


def on_white(image, mask):
    """What mask covers, on white, cut to its bounding box: the crop compared with a garment's reference photo."""
    ys, xs = np.where(mask)
    return np.where(mask[..., None], image, 255)[ys.min():ys.max() + 1, xs.min():xs.max() + 1].astype(np.uint8)


def disk(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def covered_heels(cloth, old, new, down=0.6):
    """The side of each shoe where the old trousers hung down over it. The trousers model draws that heel in full, so it is
    taken whole from the new image; half of each leaves a broken heel. The rest of the shoe, with its laces, stays."""
    out = np.zeros(old.shape, bool)
    n, comp, st, _ = cv2.connectedComponentsWithStats(old.astype(np.uint8))
    for i in range(1, n):
        x, y, w, h, area = st[i]
        if area < 0.1 * st[1:, 4].max():
            continue
        pad = w // 8
        x0, x1, top, low = max(0, x - pad), min(old.shape[1], x + w + pad), max(0, y - h // 2), y + round(down * h)
        hangs = cloth[y + round(0.15 * h):low, x0:x1].any(0)
        hangs = cv2.dilate(hangs.astype(np.uint8)[None], np.ones((1, 2 * pad + 1), np.uint8))[0] > 0
        out[top:low, x0:x1] |= (old | new)[top:low, x0:x1] & hangs
    return out


def change_mask(slot, old, new, opening=None):
    """Soft 0-1 mask of what the step may repaint, from the labels before and after."""
    region = has(old, CHANGE[slot]) | has(new, CHANGE[slot])
    protect = has(old, PROTECT[slot])
    if slot != "shoe":  # the rim of a hand still shows the old garment, so let the new image draw it
        hands = has(old, ("hands",))
        protect &= ~hands | (cv2.erode(hands.astype(np.uint8), disk(max(2, old.shape[0] // 220))) > 0)
    if slot == "shoe":  # ankles and the hem may move with the shaft of a boot, and shoes cast a shadow
        near = cv2.dilate(region.astype(np.uint8), disk(max(3, old.shape[0] // 25))) > 0
        region |= near & (has(old, ("legs",)) | has(new, ("legs",)))
    else:
        shoes = has(old, ("feet",)) & ~has(new, GARMENT[slot])
        if slot == "bottom":  # the line where the old hem met the shoe still holds bits of the old trousers: redraw it
            # The new hem too: the soft edge of the paste must fall on the shoe below it, or it blurs the hem.
            rim = shoes & (cv2.dilate((has(old, CHANGE[slot]) | has(new, GARMENT[slot])).astype(np.uint8), disk(max(4, old.shape[0] // 80))) > 0)
            rim |= covered_heels(has(old, GARMENT[slot]), has(old, ("feet",)), has(new, ("feet",)))
            shoes &= ~rim
            region |= rim
        protect |= shoes
    n, comp, st, _ = cv2.connectedComponentsWithStats(region.astype(np.uint8))
    if n > 1:
        region = np.isin(comp, [i for i in range(1, n) if st[i, 4] > 0.01 * st[1:, 4].max()])
    r = max(3, old.shape[0] // (30 if slot == "shoe" else 130))
    grown = cv2.dilate(region.astype(np.uint8), disk(r))
    grown = cv2.morphologyEx(grown, cv2.MORPH_CLOSE, disk(r))
    grown[protect] = 0
    if opening is not None:
        grown[opening > 0] = 0
    f = max(2, old.shape[0] // 250)
    if slot == "shoe":
        # Full strength right up to the hem: a fade there would let the old shoe shine through. The trousers stay as they are.
        hem = has(old, CLOTH)
        soft = cv2.GaussianBlur(cv2.erode(grown | hem, disk(f)).astype(np.float32), (0, 0), f / 2) * (grown > 0)
        soft[hem] = 0
        return soft
    inner = cv2.erode(grown, disk(f)).astype(np.float32)
    return cv2.GaussianBlur(inner, (0, 0), f / 2) * (grown > 0)


def match_surroundings(before, after, old, new, alpha):
    """Remove the model's slight tone shift of wall and floor, measured just outside the repainted area."""
    wall = (old == 0) & (new == 0)
    known = (wall & (alpha == 0)).astype(np.float32)
    if known.sum() < 500:
        return after
    f = 8  # a smooth field does not need full resolution
    size = (max(1, old.shape[1] // f), max(1, old.shape[0] // f))
    diff = np.clip(before.astype(np.float32) - after, -40, 40) * known[..., None]
    s = old.shape[0] / f / 40
    d, k = (cv2.GaussianBlur(cv2.resize(x, size, interpolation=cv2.INTER_AREA), (0, 0), s) for x in (diff, known))
    field = cv2.resize(d / np.maximum(k, 1e-3)[..., None] * np.clip(k * 50, 0, 1)[..., None], old.shape[::-1], interpolation=cv2.INTER_LINEAR)
    soft = cv2.GaussianBlur((new == 0).astype(np.float32), (0, 0), 1.5)[..., None] * (new == 0)[..., None]
    return (after + field * soft).round().clip(0, 255).astype(np.uint8)


def keep_trousers(before, after, old, new):
    """Shoe models also redraw the trousers. Keep the dressed ones: each new shoe is moved up until it sits under their hem,
    and the few pixels still bare are covered by stretching the cloth. Returns (after, old labels, new labels)."""
    h, w = old.shape
    cloth, feet = has(old, CLOTH), has(old, ("feet",))
    if not cloth.any() or not feet.any():
        return after, old, new
    near = cv2.dilate(feet.astype(np.uint8), disk(h // 14)) > 0
    lab = cv2.cvtColor(before.astype(np.float32) / 255, cv2.COLOR_RGB2LAB)
    body, shoe = np.median(lab[cloth & ~near], 0) if (cloth & ~near).any() else None, np.median(lab[feet], 0)
    if body is not None and np.linalg.norm(body - shoe) > 25:  # bits of the old shoe that were labelled as trousers
        leak = cloth & near & (np.linalg.norm(lab - shoe, axis=2) < 0.6 * np.linalg.norm(lab - body, axis=2))
        leak = cv2.morphologyEx(leak.astype(np.uint8), cv2.MORPH_OPEN, disk(1))
        cloth &= ~(cv2.dilate(leak, disk(2)) > 0)
    spare = has(old, CLOTH) & ~cloth
    cloth &= ~(cv2.dilate((feet | spare).astype(np.uint8), disk(max(2, h // 200))) > 0)  # this rim is half old shoe
    # Even out the hem line.
    smooth = cv2.GaussianBlur(cloth.astype(np.float32), (0, 0), max(1.5, h / 160)) > 0.5
    cloth = np.where(near, smooth & (cloth | feet | spare | has(old, CLOTH)), cloth)
    low = np.where(cloth.any(0), h - 1 - cloth[::-1].argmax(0), -1)

    # Move each shoe up by the height of the bare strip between the hem and its top.
    after, new = after.copy(), new.copy()
    n, comp, st, mid = cv2.connectedComponentsWithStats(has(new, ("feet",)).astype(np.uint8))
    shoes = [k for k in range(1, n) if st[k, 4] > 0.2 * st[1:, 4].max()]
    cut_at = [0] + [int((a + b) / 2) for a, b in zip(sorted(mid[k][0] for k in shoes), sorted(mid[k][0] for k in shoes)[1:])] + [w]
    for x0, x1 in zip(cut_at, cut_at[1:]):
        part = has(new[:, x0:x1], ("feet",))
        cols = np.where(part.any(0) & (low[x0:x1] >= 0))[0]
        if len(cols) < 10:
            continue
        top = part[:, cols].argmax(0)
        bare = top - low[x0:x1][cols]
        # Only where the model put its own trousers between our hem and the shoe; a sloping instep over the floor is fine.
        bare = bare[(bare > 0) & has(new[:, x0:x1], CLOTH)[(top - 3).clip(0), cols]]
        up = int(np.clip(np.percentile(bare, 75) + h // 110, 0, h // 12)) if len(bare) > 0.2 * len(cols) else 0
        if up:
            rows_from = np.minimum(np.arange(h) + up, h - 1)
            after[:, x0:x1], new[:, x0:x1] = after[rows_from, x0:x1], new[rows_from, x0:x1]

    # The model's trousers may be wider than ours: there the photo stays as it was.
    wider = (cv2.dilate(has(new, CLOTH).astype(np.uint8), disk(4)) > 0) & (old == 0) & ~has(new, ("feet",))
    after[wider] = before[wider]

    # What is still bare: stretch the cloth of that column down to it.
    gap = has(new, CLOTH) & (feet | spare | has(old, CLOTH)) & ~cloth
    dressed = np.where(cloth[..., None], before, after)
    ys, xs = np.where(gap)
    cols = np.where(low >= 0)[0]
    if len(ys) and len(cols):
        at = np.searchsorted(cols, xs).clip(0, len(cols) - 1)
        left = cols[np.maximum(at - 1, 0)]
        col = np.where(np.abs(left - xs) < np.abs(cols[at] - xs), left, cols[at])
        dressed[ys, xs] = before[(low[col] - 2 - (ys - low[col]).clip(0) // 2).clip(0), col]
    hem = cloth | gap
    soft = cv2.GaussianBlur(hem.astype(np.float32), (0, 0), 0.8)[..., None]
    out = (after * (1 - soft) + dressed * soft).round().clip(0, 255).astype(np.uint8)
    out[cv2.erode(cloth.astype(np.uint8), disk(3)) > 0] = before[cv2.erode(cloth.astype(np.uint8), disk(3)) > 0]
    # Labels: the trousers are fixed except for a thin line along the new hem, which comes from `out`.
    seam = (cv2.dilate((near & ~hem).astype(np.uint8), disk(3)) > 0) & hem & near
    old = old.copy()
    old[(has(old, CLOTH) & ~cloth) | seam & (feet | spare | has(old, CLOTH)) | gap] = ID["feet"]
    new[has(new, CLOTH) & ~hem] = 0
    new[hem] = ID["pants"]
    return out, old, new


def remove_false_hem(after, old, new):
    """FASHN often draws a second shirt hem over the waistband. Stretch the trousers below it up to the real hem instead."""
    cloth, was = has(new, GARMENT["bottom"]), has(old, GARMENT["bottom"])
    band = has(new, GARMENT["top"]) & was
    if band.sum() < 50 or not cloth.any():
        return after, new
    h = old.shape[0]
    ys, xs = np.where(band)
    hem, start = int(ys.min()), int(np.percentile(ys, 98)) + max(4, h // 90)  # start: first row of clean trousers
    reach = min(max(int((start - hem) * 0.8), h // 40), h - 1 - start)  # rows that get stretched
    row = np.arange(hem, start + reach)
    source = (start + reach - 1 - (start + reach - 1 - row) * (reach - 1) / max(1, len(row) - 1)).astype(np.float32)
    # Use only columns that are trousers all the way down the stretched part; others borrow from the nearest one.
    solid = cv2.erode(cloth.astype(np.uint8), disk(max(2, h // 250)))[start:start + reach].mean(0) > 0.97
    cols = np.where(solid)[0]
    if len(cols) < 10 or reach < 4:
        return after, new
    near = cols[np.abs(np.arange(old.shape[1])[:, None] - cols[None]).argmin(1)].astype(np.float32)
    patch = cv2.remap(after, np.tile(near, (len(row), 1)), np.repeat(source[:, None], len(near), 1), cv2.INTER_LINEAR)
    where = np.zeros(old.shape, bool)
    where[hem:start + reach] = (was | cloth | band)[hem:start + reach]
    where &= cv2.dilate((was | cloth).astype(np.uint8), disk(1)) > 0
    a = cv2.GaussianBlur(where.astype(np.float32), (0, 0), 1.0)[hem:start + reach, :, None] * where[hem:start + reach, :, None]
    a = a * np.clip((start + reach - row) / max(1, reach / 3), 0, 1)[:, None, None]
    out, labels = after.copy(), new.copy()
    out[hem:start + reach] = (after[hem:start + reach] * (1 - a) + patch * a).round().astype(np.uint8)
    labels[where & (labels != ID["hands"])] = ID["pants"]
    return out, labels


def remove_outline(after, new, slot):
    """Models often draw a pale line where clothes meet the wall. Replace it with the wall a few pixels further out."""
    h = after.shape[0]
    wide = max(4, h // 110)
    wall = new == 0
    dist = cv2.distanceTransform(wall.astype(np.uint8), cv2.DIST_L2, 5)
    far = dist > wide
    ring = wall & ~far & (cv2.dilate(has(new, ("feet",)).astype(np.uint8), disk(wide)) == 0)  # keep the shadow of the shoes
    if slot == "shoe" or not far.any() or not ring.any():  # shoes cast real shadows there
        return after
    _, lab = cv2.distanceTransformWithLabels((~far).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    fy, fx = np.where(far)
    at = np.zeros((lab.max() + 1, 2), int)
    at[lab[fy, fx]] = np.stack([fy, fx], 1)
    ys, xs = np.where(ring)
    src = at[lab[ys, xs]]
    filled = after.copy()
    filled[ys, xs] = after[src[:, 0], src[:, 1]]
    filled = cv2.GaussianBlur(filled, (0, 0), 1.5)
    a = (np.clip((dist - 0.5) / 1.5, 0, 1) * ring)[..., None].astype(np.float32)
    return (after * (1 - a) + filled * a).round().astype(np.uint8)


def box_mask(shape):
    """Used without paste-back: the whole box, feathered at its border."""
    m = np.ones(shape, np.float32)
    f = max(4, shape[0] // 60)
    ramp = np.clip(np.arange(1, f + 1) / f, 0, 1)
    m[:f] *= ramp[:, None]
    m[-f:] *= ramp[::-1][:, None]
    m[:, :f] *= ramp
    m[:, -f:] *= ramp[::-1]
    return m


def layer_opening(labels, share):
    """The strip of an open overshirt through which the inner top stays visible: neck to hem, a little wider below."""
    t = has(labels, ("top", "dress"))
    r = rows(t, 0.02)
    strip = np.zeros(labels.shape, np.uint8)
    if not r:
        return strip
    y0, y1 = r
    mid = t[int(y0 + 0.45 * (y1 - y0)):int(y0 + 0.75 * (y1 - y0))]
    per_row = [(np.where(x)[0][0], np.where(x)[0][-1]) for x in mid if x.any()]
    left, right = np.median(per_row, 0)
    cx, half = (left + right) / 2, (right - left) * share / 2
    last = labels.shape[0] - 1
    poly = np.array([[cx - half * 0.75, 0], [cx + half * 0.75, 0], [cx + half * 1.15, last], [cx - half * 1.15, last]], np.int32)
    cv2.fillPoly(strip, [poly], 255)
    return strip
