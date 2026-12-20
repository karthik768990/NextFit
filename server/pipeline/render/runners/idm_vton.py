"""IDM-VTON, top only, with its own auto-mask. Follows gradio_demo/app.py start_tryon."""
import os

from common import JOB, MODELS, ROOT, main, use_repo

W = str(MODELS / "idm-vton" / "weights" / "IDM-VTON")
STEPS, GUIDANCE = 30, 2.0
NEGATIVE = "monochrome, lowres, bad anatomy, worst quality, low quality"


def load(check_only=False):
    use_repo("idm-vton", "gradio_demo", chdir=True)
    import torch
    import apply_net  # noqa: F401
    from diffusers import AutoencoderKL, DDPMScheduler
    from preprocess.humanparsing.run_parsing import Parsing
    from preprocess.openpose.run_openpose import OpenPose
    from src.tryon_pipeline import StableDiffusionXLInpaintPipeline as TryonPipeline
    from src.unet_hacked_garmnet import UNet2DConditionModel as GarmentUNet
    from src.unet_hacked_tryon import UNet2DConditionModel
    from transformers import (AutoTokenizer, CLIPImageProcessor, CLIPTextModel, CLIPTextModelWithProjection,
                              CLIPVisionModelWithProjection)
    from utils_mask import get_mask_location  # noqa: F401
    if check_only:
        return
    half = dict(torch_dtype=torch.float16)
    pipe = TryonPipeline.from_pretrained(
        W,
        unet=UNet2DConditionModel.from_pretrained(W, subfolder="unet", **half),
        vae=AutoencoderKL.from_pretrained(W, subfolder="vae", **half),
        feature_extractor=CLIPImageProcessor(),
        text_encoder=CLIPTextModel.from_pretrained(W, subfolder="text_encoder", **half),
        text_encoder_2=CLIPTextModelWithProjection.from_pretrained(W, subfolder="text_encoder_2", **half),
        tokenizer=AutoTokenizer.from_pretrained(W, subfolder="tokenizer", use_fast=False),
        tokenizer_2=AutoTokenizer.from_pretrained(W, subfolder="tokenizer_2", use_fast=False),
        scheduler=DDPMScheduler.from_pretrained(W, subfolder="scheduler"),
        image_encoder=CLIPVisionModelWithProjection.from_pretrained(W, subfolder="image_encoder", **half),
        **half)
    pipe.unet_encoder = GarmentUNet.from_pretrained(W, subfolder="unet_encoder", **half)
    pipe.to("cuda")
    pipe.unet_encoder.to("cuda")
    openpose = OpenPose(0)
    openpose.preprocessor.body_estimation.model.to("cuda")
    return pipe, Parsing(0), openpose


def infer(ctx, person, garments, slot, seed):
    import apply_net
    import torch
    from detectron2.data.detection_utils import _apply_exif_orientation, convert_PIL_to_numpy
    from PIL import Image
    from torchvision import transforms as T
    from utils_mask import get_mask_location
    pipe, parsing, openpose = ctx
    desc_file = ROOT / "prepared" / "top_description.txt"
    desc = JOB.get("description") or os.environ.get("TOP_DESCRIPTION") or (desc_file.read_text().strip() if desc_file.exists() else "a shirt")
    print("garment description:", desc)
    norm = T.Compose([T.ToTensor(), T.Normalize([0.5], [0.5])])
    cloth, human = garments[0].resize((768, 1024)), person.resize((768, 1024))
    small = human.resize((384, 512))
    keypoints = openpose(small)
    parse, _ = parsing(small)
    mask, _ = get_mask_location("hd", "upper_body", parse, keypoints)
    mask = mask.resize((768, 1024))
    if JOB.get("keep_mask"):  # an open layer: the strip showing the garment underneath is not repainted
        from PIL import ImageChops
        keep = Image.open(JOB["keep_mask"]).convert("L").resize((768, 1024)).point(lambda v: 255 if v > 127 else 0)
        mask = ImageChops.subtract(mask.convert("L"), keep)
    args = apply_net.create_argument_parser().parse_args((
        "show", "./configs/densepose_rcnn_R_50_FPN_s1x.yaml", f"{W}/densepose/model_final_162be9.pkl",
        "dp_segm", "-v", "--opts", "MODEL.DEVICE", "cuda"))
    pose = args.func(args, convert_PIL_to_numpy(_apply_exif_orientation(small), format="BGR"))
    pose = Image.fromarray(pose[:, :, ::-1]).resize((768, 1024))
    gpu = dict(device="cuda", dtype=torch.float16)
    with torch.no_grad(), torch.cuda.amp.autocast(), torch.inference_mode():
        pe, npe, ppe, nppe = pipe.encode_prompt("model is wearing " + desc, num_images_per_prompt=1,
                                                do_classifier_free_guidance=True, negative_prompt=NEGATIVE)
        pc, _, _, _ = pipe.encode_prompt(["a photo of " + desc], num_images_per_prompt=1,
                                         do_classifier_free_guidance=False, negative_prompt=[NEGATIVE])
        return pipe(prompt_embeds=pe.to(**gpu), negative_prompt_embeds=npe.to(**gpu),
                    pooled_prompt_embeds=ppe.to(**gpu), negative_pooled_prompt_embeds=nppe.to(**gpu),
                    num_inference_steps=STEPS, generator=torch.Generator("cuda").manual_seed(seed), strength=1.0,
                    pose_img=norm(pose).unsqueeze(0).to(**gpu), text_embeds_cloth=pc.to(**gpu),
                    cloth=norm(cloth).unsqueeze(0).to(**gpu), mask_image=mask, image=human, height=1024, width=768,
                    ip_adapter_image=cloth, guidance_scale=GUIDANCE)[0][0]


if __name__ == "__main__":
    main(load, infer, ["top"], STEPS)
