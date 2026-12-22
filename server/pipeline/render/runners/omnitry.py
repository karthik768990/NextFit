"""OmniTry, maskless, on FLUX.1-Fill-dev. Follows gradio_demo.py, including its default CPU offload."""
from pathlib import Path

from common import MODELS, main, use_repo

W = MODELS / "omnitry" / "weights"
STEPS, GUIDANCE = 20, 30
CLASSES = {"top": "top clothes", "bottom": "bottom clothes", "shoe": "shoe", "watch": "bracelet"}  # OmniTry has no watch class: a metal-link watch is worn like a bracelet


def load(check_only=False):
    repo = use_repo("omnitry")
    import sys
    sys.path.remove(str(Path(__file__).resolve().parent))  # this file would shadow the repo's "omnitry" package
    import peft
    import torch
    from omegaconf import OmegaConf
    from omnitry.models.transformer_flux import FluxTransformer2DModel
    from omnitry.pipelines.pipeline_flux_fill import FluxFillPipeline
    from peft import LoraConfig
    from safetensors import safe_open
    if check_only:
        return
    cfg = OmegaConf.load(repo / "configs/omnitry_v1_unified.yaml")
    flux, dtype = str(W / "FLUX.1-Fill-dev"), torch.bfloat16
    transformer = FluxTransformer2DModel.from_pretrained(f"{flux}/transformer").requires_grad_(False).to(dtype=dtype)
    pipe = FluxFillPipeline.from_pretrained(flux, transformer=transformer.eval(), torch_dtype=dtype)
    pipe.enable_model_cpu_offload()
    pipe.vae.enable_tiling()
    lora = LoraConfig(r=cfg.lora_rank, lora_alpha=cfg.lora_alpha, init_lora_weights="gaussian", target_modules=[
        "x_embedder", "attn.to_k", "attn.to_q", "attn.to_v", "attn.to_out.0",
        "attn.add_k_proj", "attn.add_q_proj", "attn.add_v_proj", "attn.to_add_out",
        "ff.net.0.proj", "ff.net.2", "ff_context.net.0.proj", "ff_context.net.2",
        "norm1_context.linear", "norm1.linear", "norm.linear", "proj_mlp", "proj_out"])
    transformer.add_adapter(lora, adapter_name="vtryon_lora")
    transformer.add_adapter(lora, adapter_name="garment_lora")
    with safe_open(str(W / "OmniTry/omnitry_v1_unified.safetensors"), framework="pt") as f:
        result = transformer.load_state_dict({k: f.get_tensor(k) for k in f.keys()}, strict=False)
    if result.unexpected_keys:
        raise RuntimeError(f"{len(result.unexpected_keys)} LoRA weights did not match the model")

    def lora_forward(m, adapter, x, *a, **k):
        y = m.base_layer(x, *a, **k)
        A, B = m.lora_A[adapter], m.lora_B[adapter]
        return y + B(A(m.lora_dropout[adapter](x.to(A.weight.dtype)))) * m.scaling[adapter]

    def hacked(m):
        return lambda x, *a, **k: torch.cat((lora_forward(m, "vtryon_lora", x[:1], *a, **k),
                                             lora_forward(m, "garment_lora", x[1:], *a, **k)), dim=0)

    for m in transformer.modules():
        if isinstance(m, peft.tuners.lora.layer.Linear):
            m.forward = hacked(m)
    return pipe, cfg


def infer(ctx, person, garments, slot, seed):
    import math
    import random

    import numpy as np
    import torch
    import torchvision.transforms as T
    pipe, cfg = ctx
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    ratio = min(1, math.sqrt(1024 * 1024 / (person.width * person.height)))
    w, h = int(person.width * ratio) // 16 * 16, int(person.height * ratio) // 16 * 16
    p = T.Compose([T.Resize((h, w)), T.ToTensor()])(person)
    g = garments[0]
    r = min(w / g.width, h / g.height)
    g = T.Compose([T.Resize((int(g.height * r), int(g.width * r))), T.ToTensor()])(g)
    pad = torch.ones_like(p)
    y, x = (h - g.shape[1]) // 2, (w - g.shape[2]) // 2
    pad[:, y:y + g.shape[1], x:x + g.shape[2]] = g
    cond = torch.stack([p, pad]).to(dtype=torch.bfloat16, device="cuda")
    with torch.no_grad():
        return pipe(prompt=[cfg.object_map[CLASSES[slot]]] * 2, height=h, width=w, img_cond=cond,
                    mask=torch.zeros_like(cond), guidance_scale=GUIDANCE, num_inference_steps=STEPS,
                    generator=torch.Generator("cuda").manual_seed(seed)).images[0]


if __name__ == "__main__":
    main(load, infer, ["top", "bottom", "shoe", "watch"], STEPS)
