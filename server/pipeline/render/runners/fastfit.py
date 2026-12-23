"""FastFit. MR-1024 for shoe/outfit; SR-1024 is the fallback for top/bottom. Follows app.py FastFitDemo.

Deviation: FastFit's multi-reference mask always covers the whole outfit, so a shoe-only run would
invent new clothes. For --slot shoe the mask is limited to shoes and feet, from FastFit's own parsers.
For --slot bottom the official mask is one block from toe to toe with the shoes cut out: legs flare into it and the hem is
chopped off at the shoe. leg_mask follows each leg instead and reaches a little over the shoe, so the hem can fall on it.

The fit of the trousers (job "params": {"fit": ...}; none means regular) is the shape of that mask: FastFit fills it with
cloth. Slim narrows each leg towards the ankle, straight keeps the knee width down to the hem, loose widens it. For slim the
old trousers outside the new shape are painted over with the background first, or they would show beside the new legs.
"""
import sys

from common import JOB, MODELS, main, use_repo

W = MODELS / "fastfit" / "weights"
STEPS, GUIDANCE, REF_HEIGHT = 50, 2.5, 1024  # generate_image defaults; 1024 = highest reference detail
SLOT = sys.argv[sys.argv.index("--slot") + 1] if "--slot" in sys.argv else "outfit"


def load(check_only=False):
    use_repo("fastfit")
    import os
    from module.pipeline_fastfit import FastFitPipeline
    from parse_utils import SCHP, DensePose, DWposeDetector
    if check_only:
        return
    H = str(W / "Human-Toolkit")
    version = "FastFit-SR-1024" if SLOT in ("top", "bottom") else "FastFit-MR-1024"
    print("weights:", version)
    return dict(
        pose=DWposeDetector(pretrained_model_name_or_path=os.path.join(H, "DWPose"), device="cpu"),
        dense=DensePose(model_path=os.path.join(H, "DensePose"), device="cuda"),
        lip=SCHP(ckpt_path=os.path.join(H, "SCHP", "schp-lip.pth"), device="cuda"),
        atr=SCHP(ckpt_path=os.path.join(H, "SCHP", "schp-atr.pth"), device="cuda"),
        pipe=FastFitPipeline(base_model_path=str(W / version), device="cuda", mixed_precision="bf16", allow_tf32=True))


def shoe_mask(dense, lip, atr):
    import cv2
    import numpy as np
    from PIL import Image
    from parse_utils.automasker import ATR_MAPPING, DENSE_INDEX_MAP, LIP_MAPPING, part_mask_of
    shoes = ["Left-shoe", "Right-shoe"]
    m = part_mask_of(shoes, lip, LIP_MAPPING) | part_mask_of(shoes, atr, ATR_MAPPING) \
        | part_mask_of(["left foot", "right foot"], dense, DENSE_INDEX_MAP)
    m = (m > 0).astype(np.uint8)
    ys, xs = np.where(m)
    if len(ys) < 200:
        raise RuntimeError("no feet or shoes found on the person photo")
    # Boots reach above the ankle: grow the mask sideways a little and upward by about one shoe height.
    grow = cv2.dilate(m, np.ones((25, 41), np.uint8))
    up = int((ys.max() - ys.min()) * 1.2)
    raised = grow.copy()
    for shift in range(0, up, 8):
        raised |= np.roll(grow, -shift, axis=0)
    return Image.fromarray(raised * 255)


FIT_MARGIN = {"regular": 0.25, "slim": 0.06, "straight": 0.2, "loose": 0.35}  # sideways widening, as a share of one leg's width


def shape_legs(legs, fit):
    """Each row of each leg kept on its centre line with a new width. t runs from the waist (0) to the ankle (1)."""
    import numpy as np
    if fit == "regular":
        return legs
    ys = np.where(legs.any(1))[0]
    top, bottom = ys[0], ys[-1]
    knee = top + 0.55 * (bottom - top)
    out = np.zeros_like(legs)
    knee_widths = []  # (centre, half width) of each leg at the knee, for "straight"
    for y in range(top, bottom + 1):
        row = legs[y].astype(np.int8)
        edges = np.flatnonzero(np.diff(np.concatenate([[0], row, [0]])))
        runs = [(a, b) for a, b in zip(edges[::2], edges[1::2])]
        t = (y - top) / max(1, bottom - top)
        if abs(y - knee) < 1 and len(runs) >= 2:
            knee_widths = [((a + b) / 2, (b - a) / 2) for a, b in runs]
        for a, b in runs:
            c, h = (a + b) / 2, (b - a) / 2
            if fit == "slim":
                h *= 0.95 - 0.3 * t
            elif fit == "loose":
                h *= 1.0 + 0.3 * max(0.0, t - 0.4)
            elif fit == "straight" and y > knee and knee_widths:
                h = min(knee_widths, key=lambda k: abs(k[0] - c))[1]
            out[y, max(0, int(round(c - h))):int(round(c + h)) + 1] = 1
    return out


def body_parts(lip, atr, *names):
    """Where either parser sees any of these parts."""
    from parse_utils.automasker import ATR_MAPPING, LIP_MAPPING, part_mask_of
    return ((part_mask_of([n for n in names if n in LIP_MAPPING], lip, LIP_MAPPING) > 0)
            | (part_mask_of([n for n in names if n in ATR_MAPPING], atr, ATR_MAPPING) > 0))


def underpaint(person, old, new, shoes):
    """The old, wider trousers outside the new slim mask become background. The whole old area is filled from outside it
    (wall and floor, not the old cloth), and that fill is kept only where the slim trousers will not be drawn."""
    import cv2
    import numpy as np
    from PIL import Image
    fill = (old & ~shoes).astype(np.uint8)
    filled = cv2.inpaint(np.asarray(person), cv2.dilate(fill, np.ones((5, 5), np.uint8)), 9, cv2.INPAINT_TELEA)
    gone = cv2.dilate((old & ~new & ~shoes).astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    out = np.asarray(person).copy()
    out[gone] = filled[gone]
    return Image.fromarray(out)


def leg_mask(lip, atr, margin, over_shoe=0.35, fit="regular"):
    """Trousers and legs, widened by `margin` of the leg's own width, plus the upper part of each shoe under them."""
    import cv2
    import numpy as np
    from PIL import Image

    def parts(*names):
        return body_parts(lip, atr, *names)

    legs = parts("Pants", "Skirt", "Belt", "Jumpsuits", "Left-leg", "Right-leg").astype(np.uint8)
    shoes = parts("Left-shoe", "Right-shoe").astype(np.uint8)
    keep = parts("Upper-clothes", "Coat", "Dress", "Left-arm", "Right-arm", "Face", "Hair") & (legs == 0)
    if legs.sum() < 2000:
        return None
    legs = shape_legs(cv2.morphologyEx(legs, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8)), fit)
    h, w = legs.shape
    ys = np.where(legs.any(1))[0]
    low = legs[int(ys[0] + 0.75 * np.ptp(ys)):ys[-1]]  # below the knee: width of one leg
    two = max(1, cv2.connectedComponents(low)[0] - 1)
    side = max(6, int(np.median(low.sum(1)) / min(two, 2) * margin))
    out = cv2.dilate(legs, np.ones((5, 2 * side + 1), np.uint8))
    n, comp, st, _ = cv2.connectedComponentsWithStats(shoes)
    for k in range(1, n):
        x, y, sw, sh, area = st[k]
        if area < 300:
            continue
        band = np.zeros_like(out)
        band[max(0, y - 10):int(y + sh * over_shoe)] = 1
        # Straight down from the leg above it, not out to the toe.
        above = cv2.dilate(legs, np.ones((2 * int(sh * over_shoe + 10) + 1, side + 1), np.uint8))
        out |= band & above
    out[keep] = 0
    out = cv2.GaussianBlur(out * 255, (9, 9), 0)
    return Image.fromarray(((out > 100) * 255).astype(np.uint8))


def infer(ctx, person, garments, slot, seed):
    import numpy as np
    import torch
    from PIL import Image
    from parse_utils import cloth_agnostic_mask, multi_ref_cloth_agnostic_mask
    torch.manual_seed(seed)  # the VAE encoder samples from the global generator
    person = person.resize((768, 1024), Image.LANCZOS)
    dense, lip, atr = (np.array(ctx[k](person)) for k in ("dense", "lip", "atr"))
    if slot == "shoe":
        mask = shoe_mask(dense, lip, atr)
        refs = {"shoe": garments[0]}
    elif slot == "outfit":
        mask = multi_ref_cloth_agnostic_mask(dense, lip, atr, square_cloth_mask=False, horizon_expand=True)
        refs = dict(zip(("lower", "upper", "shoe"), garments))
    else:
        part = {"top": "upper", "bottom": "lower"}[slot]
        fit = JOB.get("params", {}).get("fit", "regular")
        mask = leg_mask(lip, atr, JOB.get("leg_margin", FIT_MARGIN[fit]), fit=fit) if slot == "bottom" else None
        if mask is not None and fit == "slim":
            old, shoes = np.asarray(leg_mask(lip, atr, FIT_MARGIN["regular"])) > 0, body_parts(lip, atr, "Left-shoe", "Right-shoe")
            new = np.array(mask) > 0
            if shoes.sum() > 300:  # the hem keeps its full width over the shoes: a cleared gap there filled in dark from the shoe
                hem = max(0, int(np.where(shoes.any(1))[0][0] - 0.03 * new.shape[0]))
                new[hem:] |= old[hem:]
                mask = Image.fromarray((new * 255).astype(np.uint8))
            person = underpaint(person, old, new, shoes)
        if mask is None:
            mask = cloth_agnostic_mask(dense, lip, atr, part=part)
        if JOB.get("save_mask"):
            mask.save(JOB["save_mask"])
        refs = {part: garments[0]}

    images, labels, active = [], [], []
    for label in (("upper", "lower", "overall", "shoe", "bag") if slot in ("shoe", "outfit") else refs):
        size = (384, 512) if label in ("shoe", "bag") else (REF_HEIGHT * 3 // 4, REF_HEIGHT)
        im = refs.get(label)
        images.append(im.resize(size, Image.LANCZOS) if im else Image.new("RGB", size))
        labels.append(label)
        active.append(1 if im else 0)
    with torch.no_grad():
        return ctx["pipe"](person=person, mask=mask, ref_images=images, ref_labels=labels, ref_attention_masks=active,
                           pose=ctx["pose"](person), num_inference_steps=STEPS, guidance_scale=GUIDANCE,
                           generator=torch.Generator(device="cuda").manual_seed(seed), return_pil=True)[0]


if __name__ == "__main__":
    main(load, infer, ["top", "bottom", "shoe", "outfit"], STEPS)
