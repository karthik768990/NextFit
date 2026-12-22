# NextFit

A personal Android app that plans an outfit for every day from Monday to Saturday, shows it on your own photo, and reminds you to iron. The pictures are drawn on your own GPU server; the phone plans and reminds without it.

| Part | What it does |
|---|---|
| [app/](app/) | Flutter app: planning rules, learning, reminders, all screens. Works without the server |
| [server/api/](server/api/) | FastAPI on 127.0.0.1:8765. Tailscale is the only way in, and every route needs the token |
| [server/worker/](server/worker/) | Draws the pictures in batches; waits for the GPU or pauses other jobs for a limited time |
| [server/pipeline/](server/pipeline/) | The try-on pipeline (below) |
| [docs/implementation-plan.md](docs/implementation-plan.md) | Design and decisions |

## Set up the server

    bash server/deploy/setup.sh                      # starts both services, prints the phone's token once
    sudo loginctl enable-linger $USER                # keeps them running after you log out
    sudo tailscale serve --bg 127.0.0.1:8765         # HTTPS inside your own Tailscale network only
    sudo bash server/deploy/install-gpu-pause.sh     # optional: may pause other GPU jobs for at most 60 minutes

Private data (photos, database, key) is in `server/data/`, which git ignores. The body photo and backups are encrypted there; the key is next to them, so the encryption protects copies of the files, not a stolen account.

## Build and test the app

    export ANDROID_HOME=$PWD/.toolchain/android GRADLE_USER_HOME=$PWD/.toolchain/gradle PATH=$PWD/.toolchain/flutter/bin:$PATH
    cd app && dart run build_runner build            # only after changing lib/data/db.dart
    flutter test
    flutter build apk --release --target-platform android-arm64

    cd android && ./gradlew :app:testDebugUnitTest   # launcher icon, alarms and widget with real Android code, no phone needed

What only a real phone can show is in [app/TESTING.md](app/TESTING.md).

`app/android/key.properties` and the `.jks` file sign the app. They are not in git. Without them a new build cannot update the installed app.

    cd server
    envs/api/.venv/bin/python -m pytest -q tests                      # API and worker, seconds
    PYTHONPATH=. envs/vision/.venv/bin/python tests/test_picker.py    # choice among tries
    envs/api/.venv/bin/python tests/end_to_end.py WORK_DIR            # real picture on the GPU

## Release an update

From version 1.6.0 on, the app updates itself from your server; an APK is copied to the phone only once.

1. Raise `version:` in `app/pubspec.yaml` (the number after `+` must go up).
2. Build: `flutter build apk --release --target-platform android-arm64` in `app/`.
3. Publish: `python3 server/deploy/publish_app.py app/build/app/outputs/flutter-apk/app-release.apk --notes "What changed"`.

The script refuses another app, a version that is not newer, and an APK signed with another key. The phone notices the new version when it is opened (at most every 6 hours) and in the background every few hours, notifies once, downloads over Tailscale and checks the SHA-256 before it hands the file to Android. Settings → App updates → Check now asks at once.

The first update asks to allow "Install unknown apps" for NextFit and to confirm. After that, on Android 12 and newer, updates from NextFit itself install without a question (tested on Android 15). Keep `app/android/nextfit-release.jks` and `key.properties` safe: without them there are no more updates.

## The logo of the day

Classic, casual or day off: the launcher icon, the widget, notifications, the start screen and the header on Home follow **today**. They change at midnight, also when Home already shows tomorrow (from 7 PM).

- **Design:** `branding/kit/svg/` is the only source. After a change run `branding/build_assets.py`; it makes every file, checks the icons against Google's renderer and copies them into the app. Set it up once with `cd branding && uv venv --python 3.12 .venv && VIRTUAL_ENV=.venv uv pip install -r requirements.txt`.
- **On the phone:** the app works out the next 60 days and hands them to `app/packages/nextfit_brand`. That part sets its own alarm for midnight and 7 PM, and sets it again after a restart, an update or a change of clock or time zone.
- **What Android does when the icon changes:** the app has one launcher entry per logo, and switches one on and the others off. Some launchers blink, sort the icon to another place, or drop it from the home screen (it stays in the app list). NextFit also leaves the list of recent apps at that moment. So it never changes while the app is open, or while the camera or photo picker is open on top of it. **Settings → Change app icon with the day** turns it off; the icon then stays classic.

# Try-on pipeline

Takes one person photo and separate garment photos, and returns the person wearing the outfit.

Order: **OmniTry** (footwear; FastFit is the fallback) → **FastFit** (trousers; FASHN v1.5 is the fallback) → **IDM-VTON** (top, then an optional open layer). The shoes come first so that the trouser hem is drawn to fit them. `render.order` changes this.

Then two finishing touches, each kept out of the picture (step status `skipped`) when its checks fail, never failing the outfit:

- **Rolled sleeves**: on a button-up shirt (kind "shirt" in the app), FLUX.1-Fill-dev rolls the sleeves up in two passes: bare forearms first (from a rough underpaint in the colour of the hands), then a folded cuff near the elbow. Tries that keep the forearm covered are dropped, and the shirt then keeps its full sleeves. Shirts whose sleeves are already short are left alone. `render.roll_sleeves: false` turns it off.
- **Watch**: the watch the app chose (a silver one with a dark top, a black one with a light or medium top) is drawn on the left wrist by Insert Anything, copied from the watch's own photo, on a 1024-pixel close-up of the wrist with a mask over the whole wrist; only that area is pasted back. `render.watch: false` turns it off.

IDM-VTON can drop small details such as a chest pocket. Naming them in the item's description is the way to ask for them (still being tested), for example "a navy button-up shirt with collar, front buttons and a patch pocket on the left chest".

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

**IDM-VTON, FastFit, FLUX.1-Fill-dev (which OmniTry and Insert Anything need) and FLUX.1-Redux-dev (Insert Anything) are licensed for non-commercial use.** Commercial use of this chain needs permission or different models. FASHN v1.5 is Apache-2.0, but the human parser the pipeline uses has NVIDIA's separate SegFormer licence, which needs checking before commercial use.

| Helper | Licence |
|---|---|
| BiRefNet_HR, BiRefNet_lite, FashionCLIP, Insert Anything (LoRA and code) | MIT |
| DINOv2-base, FBCNN | Apache-2.0 |
| Stable Diffusion x4 upscaler | OpenRAIL++-M |

Code commits are in `server/models/sources.lock`. Weight revisions and checksums are in `weights.lock.json`, `vision/vision.lock.json`, `sd-x4-upscaler/lock.json` and `insert-anything/weights/*/lock.json` (downloaded by `download_insert_anything.py`), all under `server/models/`.

Test images are CC BY, CC BY-SA or CC0, plus photos supplied by the project owner. `validation/dataset/manifest.csv` gives the source, author and licence of each one.
