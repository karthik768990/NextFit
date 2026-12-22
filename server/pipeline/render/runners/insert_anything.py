"""Insert Anything (LoRA on FLUX.1-Fill-dev, with FLUX.1-Redux-dev reading the reference). Follows the repo's inference.py.

The job carries "mask" (white = the area to draw in, here the whole wrist with a margin, so the wrist is drawn again with the
watch on it) and "ref_rgba" (the item's cut-out with its alpha). The reference sits left of the picture in one diptych;
FLUX fills the masked right half from it."""
from common import JOB, MODELS, main, use_repo

FILL = MODELS / "omnitry" / "weights" / "FLUX.1-Fill-dev"
LORA = MODELS / "insert-anything" / "weights" / "lora" / "20250321_steps5000_pytorch_lora_weights.safetensors"
REDUX = MODELS / "insert-anything" / "weights" / "FLUX.1-Redux-dev"
STEPS, SIZE = 50, (768, 768)


def load(check_only=False):
    use_repo("insert-anything")
    import torch
    from diffusers import FluxFillPipeline, FluxPriorReduxPipeline
    if check_only:
        return
    pipe = FluxFillPipeline.from_pretrained(str(FILL), torch_dtype=torch.bfloat16)
    pipe.load_lora_weights(str(LORA.parent), weight_name=LORA.name)
    redux = FluxPriorReduxPipeline.from_pretrained(str(REDUX), torch_dtype=torch.bfloat16)
    pipe.enable_model_cpu_offload()  # about 26 GB instead of 40 (the repo's low-memory setting)
    pipe.enable_vae_slicing()
    redux.enable_model_cpu_offload()
    return pipe, redux


# The repo's helpers (utils/utils.py) need OpenCV, which this env does not have; the same steps with numpy and PIL.
def _resize(a, wh):
    import numpy as np
    from PIL import Image
    return np.asarray(Image.fromarray(a).resize(wh, Image.BILINEAR))


def _bbox(mask):
    import numpy as np
    h, w = mask.shape
    if mask.sum() < 10:
        return 0, h, 0, w
    ys, xs = np.where(mask.any(1))[0], np.where(mask.any(0))[0]
    return ys[0], ys[-1], xs[0], xs[-1]


def _expand(shape, yyxx, ratio):
    """The repo's expand_bbox: the ratio is reworked from the box's share of the picture (its f), so 'ratio' is unused there too."""
    import math
    import numpy as np
    y1, y2, x1, x2 = yyxx
    H, W = shape[:2]
    r1 = (y2 - y1 + 1) * (x2 - x1 + 1) / (H * W)
    r2 = float(np.where(r1 < 0.6, 0.1 + 0.9 / 0.6 * r1, 1))
    k = math.sqrt(r2 / r1)
    xc, yc, h, w = 0.5 * (x1 + x2), 0.5 * (y1 + y2), k * (y2 - y1 + 1), k * (x2 - x1 + 1)
    return max(0, int(yc - h / 2)), min(H, int(yc + h / 2)), max(0, int(xc - w / 2)), min(W, int(xc + w / 2))


def _square_box(shape, box):
    H, W = shape[:2]
    y1, y2, x1, x2 = box
    cx, cy, h, w = (x1 + x2) // 2, (y1 + y2) // 2, y2 - y1, x2 - x1
    if h >= w:
        x1, x2 = cx - h // 2, cx + h // 2
    else:
        y1, y2 = cy - w // 2, cy + w // 2
    return max(0, y1), min(H, y2), max(0, x1), min(W, x2)


def _pad_square(a, value):
    import numpy as np
    H, W = a.shape[:2]
    if H == W:
        return a
    p1 = abs(H - W) // 2
    p2 = abs(H - W) - p1
    pad = [(0, 0), (p1, p2)] if H > W else [(p1, p2), (0, 0)]
    return np.pad(a, pad + [(0, 0)] * (a.ndim - 2), constant_values=value)


def _crop_back(pred, tar, sizes, box):
    H1, W1, H2, W2 = sizes
    y1, y2, x1, x2 = box
    pred = _resize(pred, (W2, H2))
    if W1 < W2:
        p1 = (W2 - W1) // 2
        pred = pred[:, p1:p1 + W1]
    elif H1 < H2:
        p1 = (H2 - H1) // 2
        pred = pred[p1:p1 + H1]
    out, m = tar.copy(), 2
    out[y1 + m:y2 - m, x1 + m:x2 - m] = pred[m:-m, m:-m]
    return out


def infer(ctx, person, garments, slot, seed):
    import numpy as np
    import torch
    from PIL import Image, ImageFilter
    pipe, redux = ctx
    rgba = np.asarray(Image.open(JOB["ref_rgba"]).convert("RGBA"))
    ref_mask = (rgba[..., 3] > 128).astype(np.uint8)
    ref = (rgba[..., :3] * ref_mask[..., None] + 255 * (1 - ref_mask[..., None])).astype(np.uint8)
    y1, y2, x1, x2 = _bbox(ref_mask)
    ref = ref[y1:y2, x1:x2]
    h, w = ref.shape[:2]
    H, W = int(h * 1.3), int(w * 1.3)  # expand_image_mask, ratio 1.3
    ref = np.pad(ref, [((H - h) // 2, H - h - (H - h) // 2), ((W - w) // 2, W - w - (W - w) // 2), (0, 0)], constant_values=255)
    ref = _resize(_pad_square(ref, 255).astype(np.uint8), SIZE)

    tar = np.array(person)
    mask = Image.open(JOB["mask"]).convert("L").resize(person.size, Image.NEAREST)
    mask = (np.asarray(mask.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.MaxFilter(13))) > 128).astype(np.uint8)  # the repo's 7x7 dilation, twice
    box = _expand(mask.shape, _bbox(mask), 1.2)
    crop = _square_box(tar.shape, _expand(tar.shape, box, 2))
    y1, y2, x1, x2 = crop
    t, m = tar[y1:y2, x1:x2], mask[y1:y2, x1:x2]
    h1, w1 = t.shape[:2]
    m = _resize(_pad_square(m * 255, 0).astype(np.uint8), SIZE)
    t = _pad_square(t, 255)
    h2, w2 = t.shape[:2]
    t = _resize(t, SIZE)
    image = Image.fromarray(np.concatenate([ref, t], axis=1))
    m3 = np.stack([(m > 127) * 255] * 3, -1).astype(np.uint8)
    mask_img = Image.fromarray(np.concatenate([np.zeros_like(m3), m3], axis=1))
    prior = redux(Image.fromarray(ref))
    with torch.no_grad():
        out = pipe(image=image, mask_image=mask_img, height=mask_img.size[1], width=mask_img.size[0], max_sequence_length=512,
                   generator=torch.Generator("cpu").manual_seed(seed), **prior).images[0]
    out = np.asarray(out.crop((out.width // 2, 0, out.width, out.height)))
    return Image.fromarray(_crop_back(out, tar, (h1, w1, h2, w2), crop))


if __name__ == "__main__":
    main(load, infer, ["watch"], STEPS)
