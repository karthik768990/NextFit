# NextFit

A personal Android app that plans an outfit for every day from Monday to Saturday, shows it on a photo of you, and reminds you to iron. The phone does all the planning and reminding, also when the server is off. A GPU server you own draws the pictures.

<p align="center">
  <img src="docs/images/demo-before-after.webp" alt="The demo photo, and the same person in two outfits drawn by NextFit" width="760">
</p>
<p align="center"><sub>Left: the demo photo. Middle and right: a classic and a casual outfit drawn on it by the server, from the shoes up to the watch.</sub></p>

## What it does

| | |
|---|---|
| 📅 **Plans the week** | Every Sunday at 3 AM it plans Monday to Saturday: classic and casual days take turns, and a shade is worn at most twice a week, with two days in between, also from Saturday into the next week. The same shoes are never worn two days in a row. If the wardrobe cannot fill the week, it says which rule blocked which day. **Plan the week again** on the week screen does the same any time for the days still to come. |
| 🧍 **Shows it on you** | Each outfit is drawn on your own body photo, with your face and hair kept as photographed. |
| 👖 **Fits** | Pants can be Regular, Slim, Straight or Loose, and are drawn that way. |
| ⌚ **Watches** | A silver watch goes with dark tops and a black one with lighter tops. It is drawn on your left wrist from the watch's own photo. |
| 🧺 **Ironing** | At 7 PM it tells you tomorrow's outfit, then reminds you every hour (not 2–6 AM) until you mark the ironing as done. |
| 🔁 **Learns** | "Not this one", swaps and likes teach it your taste; "Why this outfit?" says why it chose a look. |
| 🏖️ **Holidays** | No outfits and no reminders while you are away. |

## Screens

<p align="center">
  <img src="docs/images/screen-home.webp" alt="Today: the outfit drawn on the demo photo, with the ironing reminder" width="200">
  <img src="docs/images/screen-week.webp" alt="This week: swipe through the days, or tap a day" width="200">
  <img src="docs/images/screen-wardrobe.webp" alt="Wardrobe with the tabs All, Tops, Pants, Footwear and Watches" width="200">
  <img src="docs/images/screen-item.webp" alt="An item, with the fit for pants" width="200">
</p>
<p align="center"><sub>Today · This week (swipe between days) · Wardrobe tabs · An item with its fit. The screenshots use the app's test wardrobe, shown with garment photos from the validation set, and the demo outfit as the picture.</sub></p>

## How it fits together

| Part | What it does |
|---|---|
| [app/](app/) | Flutter app: planning rules, learning, reminders, all screens. Works without the server |
| [server/api/](server/api/) | FastAPI on 127.0.0.1:8765. Tailscale is the only way in, and every route needs the token |
| [server/worker/](server/worker/) | Draws the pictures in batches; waits for the GPU or pauses other jobs for a limited time |
| [server/pipeline/](server/pipeline/) | The try-on pipeline: one model per job, behind a small interface |

| Document | Read it for |
|---|---|
| [docs/architecture.md](docs/architecture.md) | The map: every module, model and route, how they are joined, and what breaks where |
| [model-usage.md](model-usage.md) | Which model draws what, with which settings, and why |
| [docs/implementation-plan.md](docs/implementation-plan.md) | The rules: outfits, shades, ironing, holidays, and the design decisions |
| [app/TESTING.md](app/TESTING.md) | What only a real phone can show |
| [CLAUDE.md](CLAUDE.md) | Working rules for Claude Code in this repo |

## Set up the server

    bash server/deploy/setup.sh                      # starts both services, prints the phone's token once
    sudo loginctl enable-linger $USER                # keeps them running after you log out
    sudo tailscale serve --bg 127.0.0.1:8765         # HTTPS inside your own Tailscale network only
    sudo bash server/deploy/install-gpu-pause.sh     # optional: may pause other GPU jobs for at most 60 minutes

Private data (photos, database, key) is in `server/data/`, which git ignores. The body photo and backups are encrypted there; the key is next to them, so the encryption protects copies of the files, not a stolen account.

## Build and test

App (the Flutter toolchain is under `.toolchain/`):

    export ANDROID_HOME=$PWD/.toolchain/android GRADLE_USER_HOME=$PWD/.toolchain/gradle PATH=$PWD/.toolchain/flutter/bin:$PATH
    cd app && dart run build_runner build            # only after changing lib/data/db.dart
    flutter analyze && flutter test
    flutter build apk --release --target-platform android-arm64

    cd android && ./gradlew :app:testDebugUnitTest   # launcher icon, alarms and widget with real Android code, no phone needed

`app/android/key.properties` and the `.jks` file sign the app. They are not in git. Without them a new build cannot update the installed app.

Server:

    cd server
    envs/api/.venv/bin/python -m pytest -q tests                      # API, worker, architecture map; seconds
    PYTHONPATH=. envs/vision/.venv/bin/python tests/test_models.py    # the job each model is given
    PYTHONPATH=. envs/vision/.venv/bin/python tests/test_picker.py    # choice among tries
    envs/api/.venv/bin/python tests/end_to_end.py WORK_DIR            # real picture on the GPU

## Draw one outfit by hand

    cd server
    envs/api/.venv/bin/python deploy/test_render.py --list            # item ids
    envs/api/.venv/bin/python deploy/test_render.py --top ID --bottom ID --shoes ID [--watch ID] [--fit slim]
    envs/api/.venv/bin/python deploy/test_render.py --person ../docs/images/demo-mannequin.jpg --top ID --bottom ID --shoes ID

It uses the same batch path as the worker. `--fit` tries a fit for the pants, and `--person` draws on another photo instead of your body photo (the pictures above were made this way). The result lands in `server/data/renders/test_<time>/`; `--clean` removes the test pictures.

The pipeline also runs alone on a YAML file of photos, for experiments:

    envs/vision/.venv/bin/python -m pipeline.run --outfits FILE.yaml --out DIR [--only o01] [--set finish.upscale=quality]

Rendering waits up to `runtime.wait_for_vram_min` minutes (15) for free GPU memory. The FLUX steps need the most: 27 GB free. Every switch and threshold is in [server/config/pipeline.yaml](server/config/pipeline.yaml).

## Release an update

From version 1.6.0 on, the app updates itself from your server; an APK is copied to the phone only once.

1. Raise `version:` in `app/pubspec.yaml` (the number after `+` must go up).
2. Build: `flutter build apk --release --target-platform android-arm64` in `app/`.
3. Publish: `python3 server/deploy/publish_app.py app/build/app/outputs/flutter-apk/app-release.apk --notes "What changed"`.

The script refuses another app, a version that is not newer, and an APK signed with another key. The phone notices the new version when it is opened (at most every 6 hours) and in the background every few hours, notifies once, downloads over Tailscale and checks the SHA-256 before it hands the file to Android. Settings → App updates → Check now asks at once.

The first update asks to allow "Install unknown apps" for NextFit and to confirm. After that, on Android 12 and newer, updates from NextFit itself install without a question (tested on Android 15). Keep `app/android/nextfit-release.jks` and `key.properties` safe: without them there are no more updates.

A change to how pictures are drawn raises `RENDER_VERSION` in `server/api/settings.py`. Pictures already on the phone are drawn again only when a release raises `Sync.pictureVersion` in the app.

## The logo of the day

Classic, casual or day off: the launcher icon, the widget, notifications, the start screen and the header on Home follow **today**. They change at midnight, also when Home already shows tomorrow (from 7 PM).

- **Design:** `branding/kit/svg/` is the only source. After a change run `branding/build_assets.py`; it makes every file, checks the icons against Google's renderer and copies them into the app. Set it up once with `cd branding && uv venv --python 3.12 .venv && VIRTUAL_ENV=.venv uv pip install -r requirements.txt`.
- **On the phone:** the app works out the next 60 days and hands them to `app/packages/nextfit_brand`. That part sets its own alarm for midnight and 7 PM, and sets it again after a restart, an update or a change of clock or time zone.
- **What Android does when the icon changes:** the app has one launcher entry per logo, and switches one on and the others off. Some launchers blink, sort the icon to another place, or drop it from the home screen (it stays in the app list). NextFit also leaves the list of recent apps at that moment. So it never changes while the app is open, or while the camera or photo picker is open on top of it. **Settings → Change app icon with the day** turns it off; the icon then stays classic.

## Validation

The test set that chose the pipeline's settings, in `validation/`:

    cd validation
    PY=../server/envs/vision/.venv/bin/python
    $PY run_validation.py preflight      # then: plan, render, metrics, sheets
    $PY run_validation.py reveal         # only after filling in sheets/scores.csv

An interrupted stage continues when you run the same command again. `render` accepts `--variants V0 V6a` and `--outfits o01 o04`.

| Variant | Adds |
|---|---|
| V0 | Basic chain, no input repair |
| V1 | Input repair: JPEG clean-up, upscaling, larger background-removal size |
| V2 | Only the garment's region is changed |
| V3 | Close-up crop per garment |
| V4 | Colour correction |
| V5 | Best of 3 seeds |
| V6a | Original face and hair restored, fast ×2 upscale (the default) |
| V6b | As V6a, with the slower diffusion upscale |

## Licences

**IDM-VTON, FastFit, FLUX.1-Fill-dev (which OmniTry, the rolled sleeves and Insert Anything need) and FLUX.1-Redux-dev (Insert Anything) are licensed for non-commercial use.** Commercial use of this chain needs permission or different models. FASHN v1.5 is Apache-2.0, but the human parser the pipeline uses has NVIDIA's separate SegFormer licence, which needs checking before commercial use.

| Helper | Licence |
|---|---|
| BiRefNet_HR, BiRefNet_lite, FashionCLIP, Insert Anything (LoRA and code) | MIT |
| DINOv2-base, FBCNN | Apache-2.0 |
| Stable Diffusion x4 upscaler | OpenRAIL++-M |

Code commits are in `server/models/sources.lock`. Weight revisions and checksums are in `weights.lock.json`, `vision/vision.lock.json`, `sd-x4-upscaler/lock.json` and `insert-anything/weights/*/lock.json` (downloaded by `download_insert_anything.py`), all under `server/models/`.

Test images are CC BY, CC BY-SA or CC0, plus photos supplied by the project owner. `validation/dataset/manifest.csv` gives the source, author and licence of each one. The demo photo in `docs/images/` was supplied by the project owner for these docs. The garment photos in the screenshots are CC BY 4.0 and CC0 images from that validation set (no share-alike ones); their authors are in the manifest, Nauman, F. (Wargon Innovation), *Clothing Dataset for Second-Hand Fashion v3*; Amazon.com, *Amazon Berkeley Objects* (the shoes); and Ocdp (one pair of cargos, CC0).
