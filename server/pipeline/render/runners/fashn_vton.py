"""FASHN VTON v1.5, maskless. Follows examples/basic_inference.py. Garments arrive isolated, so flat-lay mode."""
from common import MODELS, main, use_repo

W = MODELS / "fashn-vton" / "weights"
STEPS = 30


def load(check_only=False):
    use_repo("fashn-vton", "src")  # src first: this file has the same name as the package
    import torch  # noqa: F401  (loads the CUDA libraries onnxruntime needs)
    import onnxruntime as ort
    import fashn_vton.pipeline as fp
    if check_only:
        return
    ort.preload_dlls()
    real = fp.FashnHumanParser
    fp.FashnHumanParser = lambda device: real(model_id=str(W / "fashn-human-parser"), device=device)
    return fp.TryOnPipeline(weights_dir=str(W / "fashn-vton-1.5"), device="cuda")


def infer(pipe, person, garments, slot, seed):
    return pipe(person_image=person, garment_image=garments[0], category={"top": "tops", "bottom": "bottoms"}[slot],
                garment_photo_type="flat-lay", num_timesteps=STEPS, guidance_scale=1.5, seed=seed).images[0]


if __name__ == "__main__":
    main(load, infer, ["top", "bottom"], STEPS)
