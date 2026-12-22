# Models used by NextFit

The phone app uses no AI models. Planning, the rules, the watch choice, learning your taste, the reminders and the holiday pause are plain code in [app/lib/](app/lib/). Every model runs on the server ([server/](server/)), on the shared NVIDIA L40. The models do three jobs:

1. **Reading a photo** when you add an item: cutting it out and guessing its kind and colour.
2. **Drawing the outfit** on your body photo, one piece after the other.
3. **Finishing** the picture.

## In brief: which model does what

| Purpose | Model | When it runs | GPU memory |
|---|---|---|---|
| Cut the item out of its background (quick) | BiRefNet-lite | Adding an item (on the processor) | none |
| Cut the item out of its background (fine) | BiRefNet_HR | Before the first picture with that item | in the vision helper, 2–6 GB in total |
| Find body parts and clothes in a photo | FASHN human parser (SegFormer) | Adding an item worn by someone; the body photo; after every drawing step | vision helper |
| Top, bottom, shoes or watch, and which kind | FashionCLIP | Adding an item | vision helper or processor |
| How close is the drawn garment to its photo? | DINOv2-base | After every drawing step, to pick the best try | vision helper |
| Remove JPEG blocks | FBCNN | Item and body photos that are clearly compressed | vision helper |
| Enlarge | Real-ESRGAN x2plus / x4plus | Small item photos, the body photo once, the finished picture | vision helper |
| **Draw the shoes** | **OmniTry** (FLUX.1-Fill-dev + OmniTry LoRA); FastFit if it fails | First step of every outfit | 27 GB |
| **Draw the trousers** | **FastFit**; FASHN VTON v1.5 if it fails | Second step | 8 GB |
| **Draw the top and the open layer** | **IDM-VTON** | Third (and fourth) step | 20 GB |
| **Roll the shirt sleeves up to below the elbow** | **FLUX.1-Fill-dev** on its own | After the clothes, button-up shirts only | 27 GB |
| **Put the watch on the left wrist** | **OmniTry**, bracelet mode | Last drawing step, when you own watches | 27 GB |
| Finer enlargement (optional, off by default) | Stable Diffusion x4 upscaler | Finishing, only with `finish.upscale: quality` | 14 GB |

The order of one outfit is: shoes → trousers → top → layer → rolled sleeves → watch → your own face and hair pasted back (no model) → enlarged ×2. The shoes come first so the trouser hem can be drawn over them. Each drawing step makes 3 tries (seeds 123, 42 and 2026, set in [server/config/pipeline.yaml](server/config/pipeline.yaml)) and keeps the best. The rolled sleeves and the watch make 2 tries each.

If a check fails on the rolled sleeves or the watch, the outfit is kept without that touch; it never fails the whole picture.

---

## The details, model by model

Sizes are width × height in pixels. "Close-up" means the part of your body photo around the garment, cut out and scaled to the model's size ([server/pipeline/render/regions.py](server/pipeline/render/regions.py)). After every drawing step, only the garment's area is pasted back into the full photo. So the rest of you stays exactly as photographed.

### Reading photos (vision helper)

All of these run in one long-lived helper, [server/pipeline/vision_worker.py](server/pipeline/vision_worker.py). It loads each model on first use. Together they need about 2–6 GB on the GPU, or none when the helper runs on the processor while you add clothes.

#### BiRefNet-lite and BiRefNet_HR: background removal
- **Purpose:** separate the item from its background.
- **Input:** an RGB photo. Lite works at 768 × 768 (quick cut-out shown in the wardrobe); HR works at 2048 × 2048 (the clean garment the drawing models use).
- **Output:** a greyscale matte the size of the photo (255 = item, 0 = background). The pipeline turns it into a transparent cut-out, then a 768 × 1024 garment image on white (`prepared.png`).
- **Code:** `alpha()` in the vision helper; [server/worker/ingest_service.py](server/worker/ingest_service.py) and `clean_garment()` in [server/pipeline/ingest/clean.py](server/pipeline/ingest/clean.py).

#### FASHN human parser (SegFormer): body and clothing map
- **Purpose:** find the face, hair, top, trousers, arms, hands, legs and feet, so that each step changes only what it should. It is also used to tell whether an item photo shows a person wearing it, and to find the elbows and wrists for the rolled sleeves and the watch.
- **Input:** an RGB photo of any size.
- **Output:** a label map the size of the photo, one number per pixel (18 classes: background, face, hair, top, dress, skirt, pants, belt, bag, hat, scarf, glasses, arms, hands, legs, feet, torso, jewellery).
- **Code:** `parse()` in the vision helper; the class numbers are in `ID` in [regions.py](server/pipeline/render/regions.py).

#### FashionCLIP: kind of item
- **Purpose:** zero-shot guess of the item's group (top, bottom, footwear or watch), then its kind within the group (shirt, T-shirt, sweatshirt, hoodie, cotton trousers, jeans, cargos, sneakers, slippers, boots, leather shoes, watch). The kind you pick in the app always wins over this guess.
- **Input:** the cut-out item on white, plus short English descriptions of each choice ([server/worker/clothing.py](server/worker/clothing.py)).
- **Output:** a score per choice, adding up to 1. The highest one is the guess.
- **Not used for:** spotting a chest pocket. In a test on your 23 tops it scored your navy shirt, which has a pocket, lower than plain sweatshirts.

#### DINOv2-base: similarity
- **Purpose:** score how much each drawn try still looks like the garment's photo, to pick the best of the 3 tries.
- **Input:** the garment's photo, and the garment cut out of each try (both squared and scaled to 448 × 448).
- **Output:** a similarity from 0 to 1 per try.

#### FBCNN: JPEG repair
- **Purpose:** remove compression blocks from item and body photos.
- **Input:** an RGB photo. The model first estimates the JPEG quality on a 512 × 512 centre patch.
- **Output:** the repaired photo (same size), only when the estimated quality is below 70. Otherwise the photo is left alone.

#### Real-ESRGAN x2plus and x4plus: enlargement
- **Purpose:**
  - Enlarge item photos whose garment is under 1024 px, by ×2 or ×4.
  - Enlarge the body photo ×2 once, so close-ups keep detail.
  - Enlarge the finished picture ×2.
- **Input:** an RGB image, processed in 512 px tiles.
- **Output:** the same image at 2× or 4× the size.

### Drawing the outfit (one process per model, [server/pipeline/render/runners/](server/pipeline/render/runners/))

The worker frees enough GPU memory first: it waits, or briefly pauses other jobs with the admin's pause command (28 GB per batch).

#### OmniTry (FLUX.1-Fill-dev + OmniTry LoRA): shoes and watch
- **Purpose:** put an object on a person without a mask. NextFit uses it for the shoes and, in its "trying on bracelet" mode, for the watch. OmniTry has no watch mode, and a metal-link watch sits on the wrist like a bracelet.
- **Input:**
  - **Shoes:** an 896 × 896 close-up around the feet.
  - **Watch:** a 1024 × 1024 close-up of the left wrist: a square about five wrists wide around it, with the hand and the lower forearm. On the whole upper body the wrist was only some 75 pixels wide and the watch came out as a smear.
  - **Both:** the item's 768 × 1024 photo on white, and a fixed text, "replacing the shoe" or "trying on bracelet". 20 steps, guidance 30.
- **Output:** the close-up with the shoes or the watch drawn in, at up to 1024 × 1024 pixels.
  - Shoes: the shoe area is pasted back.
  - Watch: only the watch itself is pasted back: the part of the close-up that changed, joined into one piece near the wrist, with a soft edge. A try is rejected when no watch-sized change is found there, or when the hand or arm changed too (more than 12 of 255 on average). Of the tries that pass, the one that changed the rest of the close-up least is kept; in tests that was the clearer watch.
- **Which watch:** the app picks it from the top that shows: the silver watch with a dark top, the black watch with a light or medium top ([app/lib/engine/rules.dart](app/lib/engine/rules.dart), `watchFor`).
- **Code:** [omnitry.py](server/pipeline/render/runners/omnitry.py); the watch step is `watch()` in [server/pipeline/render/extras.py](server/pipeline/render/extras.py).

#### FastFit: trousers (and a fallback for shoes)
- **Purpose:** draw the trousers, keeping their folds and seams.
- **Input:** a 768 × 1024 close-up of the legs, the trouser photo (detail up to 1024 px high), a leg mask, and the body pose. FastFit finds the pose itself with DWPose, and the mask with its own SCHP and DensePose parsers. 50 steps, guidance 2.5.
- **Output:** the close-up wearing the new trousers. A wrong top hem is removed, and the colour is corrected towards the photo.

#### FASHN VTON v1.5: trousers fallback
- **Purpose:** used only when every FastFit try fails its checks.
- **Input:** the 768 × 1024 close-up, the trouser photo marked as "flat-lay", and the category "bottoms". 30 steps, guidance 1.5.
- **Output:** the close-up wearing the trousers.

#### IDM-VTON: top and open layer
- **Purpose:** draw the shirt, T-shirt, sweatshirt or hoodie. With a layer, it also draws the open shirt over a T-shirt.
- **Input:**
  - a 768 × 1024 close-up of the upper body and the top's photo;
  - **the item's description as text**, for example "a navy button-up pattern shirt with collar and front buttons";
  - the person's pose (OpenPose) and parsing, which it computes itself.
  - For a layer, it also gets a mask of the strip down the middle that stays open, so the T-shirt underneath shows.
  - 30 steps, guidance 2.0.
- **Output:** the close-up wearing the top.
- **Small details:** IDM-VTON can drop details such as a chest pocket, as it did on your navy shirt. Naming the detail in the item's description is the way to ask for it, for example "… and a patch pocket on the left chest". The test of whether this brings the pocket back has not finished yet.

#### FLUX.1-Fill-dev on its own: rolled sleeves
- **First, without a model:** the shirt photo itself is rolled before IDM-VTON sees it. On photos with the sleeves hanging beside the body, each sleeve is found by the outward jump of the outline at its cuff, cut at 78 % of its length, and the shirt's own cuff is moved up to the new end ([rolled.py](server/pipeline/render/rolled.py)). IDM-VTON then draws bare forearms below a shorter sleeve, as it does for a T-shirt. The FLUX passes below still run after it, and alone when the sleeves cannot be found in the photo.
- **Purpose:** roll the sleeves of a button-up shirt up to just below the elbow, the way you wear them. It runs only when the shirt that shows is of the kind "Shirt" in the app, and it leaves sleeves that are already short alone.
- **Two passes**, because asked for both at once FLUX drew the cuff at the wrist and kept the forearm covered:
  1. **Forearms.** Input: the 768 × 1024 close-up of the finished top, with the forearms roughly underpainted first: the sleeve area is filled with the wall colour on the outer side and around it, and a forearm in the colour of your hands is painted in. A mask from just below the fold (56 % of the way from shoulder to wrist) down to the wrist, 1.5 arm-widths wide, hands kept out. Text: "photo of bare human forearms and wrists, natural skin, sleeves pushed up above the elbows, same light" (naming the shirt here brought the sleeve back). Strength 0.9: it starts from the underpaint, partly noised. Output kept only if the forearms show at least 50 % skin.
  2. **Cuff.** Input: the result of pass 1 and a mask around the fold. Text: "photo of a man wearing ⟨the shirt's description⟩, the sleeves neatly rolled up to just below the elbows with a thick folded cuff, bare forearms, same fabric and pattern". Kept if the forearms still show at least 45 % skin and the upper sleeves are still at least 60 % shirt.
  - 28 steps, guidance 30, 2 tries (seeds) per pass.
- **Output:** the forearms and cuffs pasted back with a soft edge. If no try passes, the shirt keeps its full sleeves ("skipped"). In tests the cuff comes out a little lower than asked, around the middle of the forearm, and not every try works.
- **Code:** [flux_fill.py](server/pipeline/render/runners/flux_fill.py); `sleeves()` in [extras.py](server/pipeline/render/extras.py).

### Finishing

- **Your face and hair** are copied back from your original photo. No model is involved, so your face is never redrawn.
- **Real-ESRGAN x2** enlarges the picture to its final size (4800 × 6400 from your photo). The phone gets a WebP copy and a 256 px thumbnail.
- **Stable Diffusion x4 upscaler** (optional): with `finish.upscale: quality` it redraws fine detail in 384 px tiles (30 steps, noise level 5), with the face masked out. It is off by default.

## Licences

IDM-VTON, FastFit and FLUX.1-Fill-dev (used by OmniTry and by the rolled sleeves) allow **non-commercial use only**. The full table is in the [README](README.md#licences).
