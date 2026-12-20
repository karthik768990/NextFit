"""Quality upscaler: Stable Diffusion x4 (stabilityai, OpenRAIL++-M) on overlapping tiles. Runs in the OmniTry env.

The job's "person" image is the photo, "garments"[0] is a mask of the tiles worth doing (the person).
Output is 2x the input: 4x from the model, then halved, which also hides tile seams. Outside the mask: plain Lanczos x2.
"""
from common import JOB, MODELS, main, use_repo

STEPS, GUIDANCE, NOISE, TILE, OVERLAP = 30, 1.0, 5, 384, 64
PROMPT = "sharp detailed photo, natural fabric texture"


def load(check_only=False):
    use_repo("omnitry")
    import torch
    from diffusers import DDIMScheduler, StableDiffusionUpscalePipeline
    if check_only:
        return
    w = str(MODELS / "sd-x4-upscaler")
    pipe = StableDiffusionUpscalePipeline.from_pretrained(w, variant="fp16", torch_dtype=torch.float16)
    pipe.scheduler = DDIMScheduler.from_config(pipe.scheduler.config)
    pipe.set_progress_bar_config(disable=True)
    pipe.to("cuda")
    pipe.vae.to(torch.float32)  # the fp16 VAE can overflow to black
    return pipe


def infer(pipe, image, extra, slot, seed):
    import numpy as np
    import torch
    from PIL import Image
    a, mask = np.asarray(image), np.asarray(extra[0].convert("L")) > 127
    h, w = a.shape[:2]
    base = np.asarray(image.resize((w * 2, h * 2), Image.LANCZOS)).astype(np.float32)
    total, weight = np.zeros_like(base), np.zeros((h * 2, w * 2, 1), np.float32)
    ramp = np.minimum(np.arange(1, TILE * 2 + 1), np.arange(TILE * 2, 0, -1)).clip(max=OVERLAP) / OVERLAP
    window = np.outer(ramp, ramp)[..., None].astype(np.float32)
    starts = lambda n: sorted({min(v, n - TILE) for v in range(0, n - OVERLAP, TILE - OVERLAP)})
    tiles = 0
    for y in starts(h):
        for x in starts(w):
            if not mask[y:y + TILE, x:x + TILE].any():
                continue
            g = torch.Generator("cuda").manual_seed(seed)
            out = pipe(prompt=PROMPT, image=Image.fromarray(a[y:y + TILE, x:x + TILE]), num_inference_steps=STEPS,
                       guidance_scale=GUIDANCE, noise_level=NOISE, generator=g).images[0]
            t = np.asarray(out.resize((TILE * 2, TILE * 2), Image.LANCZOS)).astype(np.float32)
            src = base[y * 2:(y + TILE) * 2, x * 2:(x + TILE) * 2]
            t += src.mean((0, 1)) - t.mean((0, 1))  # the model drifts slightly in colour
            total[y * 2:(y + TILE) * 2, x * 2:(x + TILE) * 2] += t * window
            weight[y * 2:(y + TILE) * 2, x * 2:(x + TILE) * 2] += window
            tiles += 1
    print("tiles:", tiles)
    soft = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).resize((w * 2, h * 2), Image.BILINEAR), np.float32)[..., None] / 255
    mixed = np.where(weight > 0, total / np.maximum(weight, 1e-6), base)
    return Image.fromarray((base * (1 - soft) + mixed * soft).round().clip(0, 255).astype(np.uint8))


if __name__ == "__main__":
    main(load, infer, ["person"], STEPS)
