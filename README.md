# NextFit try-on pipeline

Takes one person photo and separate garment photos, and returns the person wearing the outfit.

Order: **OmniTry** (footwear; FastFit is the fallback) → **FastFit** (trousers; FASHN v1.5 is the fallback) → **IDM-VTON** (top, then an optional open layer). The shoes come first so that the trouser hem is drawn to fit them. `render.order` changes this.

## Layout

| Path | What it is | Needed by the app |
|---|---|---|
| `server/pipeline/` | Pipeline code; `run.py` is the command line | yes |
| `server/config/pipeline.yaml` | Every switch and threshold | yes |
| `server/envs/` | One pinned Python environment per model or tool | yes |
| `server/models/` | Weights, model code, download scripts, lock files | yes |
| `validation/` | Test images, the variant comparison, metrics and blind sheets | no |
| `logs/` | Run logs and rejected images | no |

## Run the pipeline

    cd ~/project_playground/NextFit/server
    envs/vision/.venv/bin/python -m pipeline.run --outfits FILE.yaml --out DIR
    # one outfit, slower upscaler
    envs/vision/.venv/bin/python -m pipeline.run --outfits FILE.yaml --out DIR --only o01 --set finish.upscale=quality

Rendering waits up to `runtime.wait_for_vram_min` minutes (15) for free GPU memory. OmniTry needs the most: 27 GB free.

## Run the validation

    cd ~/project_playground/NextFit/validation
    PY=../server/envs/vision/.venv/bin/python
    $PY run_validation.py preflight
    $PY run_validation.py plan
    $PY run_validation.py render
    $PY run_validation.py metrics
    $PY run_validation.py sheets
    $PY run_validation.py reveal    # only after filling in sheets/scores.csv

An interrupted stage continues when you run the same command again. `render` accepts `--variants V0 V6a` and `--outfits o01 o04`.

| Variant | Adds |
|---|---|
| V0 | Basic chain, no input repair |
| V1 | Input repair: JPEG clean-up, upscaling, larger background-removal size |
| V2 | Only the garment's region is changed |
| V3 | Close-up crop per garment |
| V4 | Colour correction |
| V5 | Best of 3 seeds |
| V6a | Original face and hair restored, fast ×2 upscale |
| V6b | As V6a, with the slower diffusion upscale |

## Licences

**IDM-VTON, FastFit and FLUX.1-Fill-dev (which OmniTry needs) are licensed for non-commercial use.** Commercial use of this chain needs permission or different models. FASHN v1.5 is Apache-2.0, but the human parser the pipeline uses has NVIDIA's separate SegFormer licence, which needs checking before commercial use.

| Helper | Licence |
|---|---|
| BiRefNet_HR | MIT |
| DINOv2-base, FBCNN | Apache-2.0 |
| Stable Diffusion x4 upscaler | OpenRAIL++-M |

Code commits are in `server/models/sources.lock`. Weight revisions and checksums are in `weights.lock.json`, `vision/vision.lock.json` and `sd-x4-upscaler/lock.json`, all under `server/models/`.

Test images are CC BY, CC BY-SA or CC0, plus photos supplied by the project owner. `validation/dataset/manifest.csv` gives the source, author and licence of each one.
