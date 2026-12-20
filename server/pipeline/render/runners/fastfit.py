"""FastFit. MR-1024 for shoe/outfit; SR-1024 is the fallback for top/bottom. Follows app.py FastFitDemo.

Deviation: FastFit's multi-reference mask always covers the whole outfit, so a shoe-only run would
invent new clothes. For --slot shoe the mask is limited to shoes and feet, from FastFit's own parsers.
"""
import sys

from common import MODELS, main, use_repo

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
        mask = cloth_agnostic_mask(dense, lip, atr, part=part)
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
