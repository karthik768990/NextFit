"""FLUX.1-Fill-dev on its own: repaints the white part of a mask from a text. Used for the rolled-up sleeves.

The job carries "mask" (white = repaint) and "description" (the prompt), and may carry "strength" (below 1: start from the
person picture partly noised, so a rough underpaint inside the mask guides the result). Same weights as OmniTry, without its LoRA."""
from common import JOB, MODELS, main

W = MODELS / "omnitry" / "weights" / "FLUX.1-Fill-dev"
STEPS, GUIDANCE = 28, 30


def load(check_only=False):
    import torch
    from diffusers import FluxFillPipeline
    if check_only:
        return
    pipe = FluxFillPipeline.from_pretrained(str(W), torch_dtype=torch.bfloat16)
    pipe.enable_model_cpu_offload()
    pipe.vae.enable_tiling()
    return pipe


def infer(pipe, person, garments, slot, seed):
    import torch
    from PIL import Image
    mask = Image.open(JOB["mask"]).convert("L").resize(person.size, Image.NEAREST)
    w, h = person.width // 16 * 16, person.height // 16 * 16
    with torch.no_grad():
        out = pipe(prompt=JOB["description"], image=person.resize((w, h), Image.LANCZOS), mask_image=mask.resize((w, h), Image.NEAREST),
                   height=h, width=w, strength=float(JOB.get("strength", 1.0)), guidance_scale=GUIDANCE, num_inference_steps=STEPS, max_sequence_length=256,
                   generator=torch.Generator("cpu").manual_seed(seed)).images[0]
    return out.resize(person.size, Image.LANCZOS)


if __name__ == "__main__":
    main(load, infer, ["sleeves", "watch"], STEPS)
