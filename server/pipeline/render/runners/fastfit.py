"""FastFit. MR-1024 for shoe/outfit; SR-1024 is the fallback for top/bottom. Follows app.py FastFitDemo.

Deviation: FastFit's multi-reference mask always covers the whole outfit, so a shoe-only run would
invent new clothes. For --slot shoe the mask is limited to shoes and feet, from FastFit's own parsers.
For --slot bottom the official mask is one block from toe to toe with the shoes cut out: legs flare into it and the hem is
chopped off at the shoe. leg_mask follows each leg instead and reaches a little over the shoe, so the hem can fall on it.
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


def leg_mask(lip, atr, margin, over_shoe=0.35):
    """Trousers and legs, widened by `margin` of the leg's own width, plus the upper part of each shoe under them."""
    import cv2
    import numpy as np
    from PIL import Image
    from parse_utils.automasker import ATR_MAPPING, LIP_MAPPING, part_mask_of

    def parts(*names):
        return ((part_mask_of([n for n in names if n in LIP_MAPPING], lip, LIP_MAPPING) > 0)
                | (part_mask_of([n for n in names if n in ATR_MAPPING], atr, ATR_MAPPING) > 0))

    legs = parts("Pants", "Skirt", "Belt", "Jumpsuits", "Left-leg", "Right-leg").astype(np.uint8)
    shoes = parts("Left-shoe", "Right-shoe").astype(np.uint8)
    keep = parts("Upper-clothes", "Coat", "Dress", "Left-arm", "Right-arm", "Face", "Hair") & (legs == 0)
    if legs.sum() < 2000:
        return None
    legs = cv2.morphologyEx(legs, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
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
        mask = leg_mask(lip, atr, JOB.get("leg_margin", 0.25)) if slot == "bottom" else None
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
