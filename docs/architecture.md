# NextFit architecture

How the parts of NextFit are joined, and where each join can break. Every module, model and API route is named here. `server/tests/test_architecture.py` fails when one is missing, so this map must be updated in the same commit as the code ([CLAUDE.md](../CLAUDE.md)).

## How the arrows are labelled

| Label | Meaning | How easy to swap |
|---|---|---|
| `call` | A direct function call or constructor | Hard: the caller names the concrete thing |
| `interface` | Through an abstract class (port), so a stand-in or another implementation fits | Easy |
| `http GET /x` | HTTPS request over Tailscale, with the token | Easy, as long as the route stays |
| `subprocess+json` | A model runner process started per batch, given a JSON job file; results are PNG files with a JSON sidecar | Easy: one runner file per model |
| `pipe` | A long-lived helper process spoken to in JSON lines on stdin/stdout | Medium |
| `file` | Files in an agreed folder | Medium: both sides must agree on names |
| `db` | SQLite on the server (shared by two processes) or Drift on the phone | Medium |
| `sudo` | A root-owned command the user may run without a password | Hard: owned by the admin |
| `provider` | A Riverpod provider: screens read state, never services | Easy |

## 1. The whole system

```mermaid
flowchart LR
  subgraph Phone["Phone (Flutter app)"]
    UI[Screens] -->|provider| ST[state.dart]
    ST -->|call| CORE[Core]
    ST -->|call| SYNC[Sync]
    ST -->|call| UPD[Updater]
    CORE -->|db| DRIFT[(Drift DB)]
    SYNC -->|interface Server| HTTP[HttpServerApi]
    UPD -->|interface Server| HTTP
    UPD -->|interface Installer| INST[AndroidInstaller]
    CORE -->|interface Phone| PH[AndroidPhone: alarms, notifications, widget]
  end
  HTTP -->|http over Tailscale| API
  subgraph Server["Server (user systemd units)"]
    API[nextfit-api<br/>api/main.py] -->|db jobs, items, renders, notes| SQL[(nextfit.db<br/>SQLite WAL)]
    API -->|pipe| HELP[ingest helper<br/>worker/ingest_service.py]
    API -->|file| VAULT[vault: encrypted body photo, backups]
    WRK[nextfit-worker<br/>worker/main.py] -->|db| SQL
    WRK -->|sudo nextfit-gpu run| PAUSE[gpupreempt<br/>pauses other users' GPU jobs]
    PAUSE -->|call| BATCH[run_batch.sh → run_batch.py]
    WRK -->|call, when enough GPU is free| BATCH
    BATCH -->|subprocess vault_cli| VAULT
    BATCH -->|call| PIPE[pipeline.run]
    PIPE -->|file renders/ , steps/| API
  end
  PUB[deploy/publish_app.py] -->|file data/app| API
  TEST[deploy/test_render.py] -->|sudo nextfit-gpu run / call| BATCH
```

| Join | What breaks it | What happens then |
|---|---|---|
| Phone → API (`http`) | Tailscale down, wrong token, server off | `Offline`: the phone keeps planning and reminding; uploads and redraws wait in the queue |
| API ↔ worker (`db`) | Both processes write `nextfit.db` | WAL with a 30 s busy timeout. A longer lock fails the request; the job stays queued |
| Worker → GPU pause (`sudo`) | A parked job cannot be restored (out of memory, as on 22 Dec) | The worker refuses new batches while a pause runs or is left over, and posts a note to run `sudo /usr/local/sbin/nextfit-gpu restore` |
| Worker → batch, no pause | Memory looked free only because someone else's job was parked | Guarded since 1.6.5: `pause_running()` / `pause_left_over()` are checked before the free-memory shortcut |
| Batch → body photo | The photo is decrypted to `/dev/shm` only | Wiped at the end and on SIGTERM; a kill -9 leaves it in memory until the next batch wipes it |
| API → ingest helper (`pipe`) | The helper hangs or dies | Stopped and restarted once per request; it stops itself after ten idle minutes |

## 2. The phone app

```mermaid
flowchart TB
  subgraph screens["screens/"]
    HOME[home.dart] --> CARDS[cards.dart]
    HOME --> DAY[day.dart]
    WEEK[week.dart<br/>swipe through this week] -->|call FlatLay, DayScreen| DAY
    HIST[history.dart] --> DAY
    WARD[wardrobe.dart<br/>tabs All, Tops, Pants, Footwear, Watches] --> ITEM[item.dart<br/>fit for pants]
    DAY --> ITEM
    SET[settings.dart] --> CARDS
    SETUP[setup.dart] --> CARDS
    UPDS[update.dart]
    COMMON[common.dart, style.dart]
  end
  screens -->|provider| STATE[state/state.dart]
  CARDS -.->|call: HttpServerApi.health, AndroidPhone| PLAT
  UPDS -->|interface Installer| UPDATE
  STATE -->|call| CORE[services/core.dart: Core]
  STATE -->|call| SYNC[services/sync.dart: Sync]
  STATE -->|call| UPDATE[services/update.dart: Updater]
  CORE -->|call| ENGINE[engine/: planner.dart, rules.dart, taste.dart, models.dart]
  CORE -->|db| DB[data/db.dart: AppDb]
  CORE -->|interface Phone| PORTS[services/ports.dart]
  SYNC -->|interface Server| PORTS
  UPDATE -->|interface Server, Installer| PORTS
  PLAT[services/platform.dart: App, AndroidPhone, AndroidInstaller] -->|implements| PORTS
  HTTPS[services/http_server.dart: HttpServerApi] -->|implements Server| PORTS
  PLAT -->|call| HTTPS
  MAIN[main.dart] -->|call| PLAT
  MAIN --> screens
  BRAND[brand/brand.dart] --> screens
  PREVIEW[preview.dart: screenshots without a phone]
```

| Join | What breaks it | What happens then |
|---|---|---|
| `cards.dart` → `HttpServerApi` (`call`, dotted) | The server setup card builds the concrete client to test an address before it is saved | It is the one screen that skips the `Server` port. Fine while there is one kind of server; a second one needs a factory here |
| `cards.dart` → `AndroidPhone` (`call`) | Exact-alarm permission and the test reminder call Android directly | Tests cannot replace these; they run only on a phone |
| Core → engine (`call`) | Rules are plain Dart with no Flutter | A broken rule shows as a failing engine test, not on the phone |
| Sync → server (`interface`) | Offline, 413/422 for one bad photo | One bad photo is reported and skipped; the others still upload |
| Picture redraw | Only when `Sync.pictureVersion` changes, or the outfit's hash does | A server-side drawing change reaches old pictures only with an app release that raises `pictureVersion` |
| Drift schema (`db`) | A migration error (now version 2: `items.fit` added, default regular) | Would lose the wardrobe on the phone; the server backup (`/backup`) still holds it. `test/app/migration_test.dart` opens a version 1 file |

## 3. The server API

| Route | Called by | Does |
|---|---|---|
| `GET /health` | Setup card, Sync | Disk space, body photo present, notes (warnings) |
| `POST /items/ingest` | Sync | Photo → ingest helper → clean garment, type, colour |
| `PUT /items/{id}` | Sync | Saves item details (slot, description, active) |
| `GET /items` | Sync (restore) | All items |
| `DELETE /items/{id}` | Sync | Removes an item |
| `GET /items/{id}/{which}` | Sync | Photo or cut-out of an item |
| `POST /mannequin` | Sync (`uploadBody`, after Setup picks the photo) | New body photo, checked and encrypted |
| `POST /render` | Sync | Queues outfits; the outfit hash includes `RENDER_VERSION` |
| `GET /render/status/{job}` | Sync | Job state and note |
| `GET /render/{job}/image` | Sync | The finished picture |
| `DELETE /render/{job}` | Nobody: the app never calls it | Drops a job |
| `PUT /backup`, `GET /backup` | Sync | Encrypted backup of the phone's data |
| `GET /app/latest`, `GET /app/apk` | Updater | Self-update from `data/app` |

Server modules: [api/main.py](../server/api/main.py) (routes), [api/db.py](../server/api/db.py) (SQLite), [api/helper.py](../server/api/helper.py) (keeps the ingest helper), [api/settings.py](../server/api/settings.py) (paths, limits, `RENDER_VERSION`), [api/vault.py](../server/api/vault.py) and [api/vault_cli.py](../server/api/vault_cli.py) (encryption), [worker/main.py](../server/worker/main.py) (queue, GPU, pause), [worker/run_batch.py](../server/worker/run_batch.py) (one batch), [worker/ingest_service.py](../server/worker/ingest_service.py) and [worker/clothing.py](../server/worker/clothing.py) (photo → garment).

## 4. The drawing pipeline

```mermaid
flowchart TB
  RUN[pipeline/run.py] -->|call| CLEAN[ingest/clean.py: garments and body photo]
  RUN -->|call| CHAIN[render/chain.py]
  CHAIN -->|call| REG[render/regions.py: boxes, masks]
  CHAIN -->|call| CHECKS[checks/checks.py]
  CHAIN -->|call| COLOUR[colour.py]
  CHAIN -->|call| ROLLED[render/rolled.py: sleeves rolled in the shirt photo]
  CHAIN -->|call| EXTRAS[render/extras.py: sleeves, watch]
  EXTRAS -->|call| WRIST[render/wrist.py: wrist finder]
  RUN -->|call| FINISH[finish/finish.py: face back, upscale]
  CHAIN & EXTRAS & FINISH -->|interface: GarmentDrawer, Inpainter, WatchDrawer, Upscaler| MODELSPY[models.py: one adapter per model,<br/>chosen in config/pipeline.yaml]
  MODELSPY -->|call run_model| CORE[core.py: run_model, cache, Vision]
  CHAIN & EXTRAS -->|pipe| VW
  CORE -->|subprocess+json| RUNNERS
  CORE -->|pipe| VW[vision_worker.py: parse, cut-out, similarity, classify, upscale]
  subgraph RUNNERS["render/runners/ (one process per model per batch, common.py harness)"]
    OMNI[omnitry.py: shoes]
    FASTFIT[fastfit.py: trousers, shoe fallback]
    FASHN[fashn_vton.py, fashn_vton_masked.py: trouser fallback]
    IDM[idm_vton.py: tops, layers]
    FLUX[flux_fill.py: rolled sleeves]
    INS[insert_anything.py: watch]
    SDUP[sd_upscale.py: optional detail pass]
  end
```

Order of one outfit: footwear → bottom → top → layer → sleeves → watch → face and hair back → ×2 upscale.

| Model (`MODELS` in core.py) | Adapter in models.py | Job (interface) | Chosen by | Runner | Env | GPU GB |
|---|---|---|---|---|---|---|
| `omnitry` | OmniTry | GarmentDrawer | `render.footwear_models` | omnitry.py | omnitry | 27 |
| `fastfit` | FastFit | GarmentDrawer | `render.bottom_models`, shoe fallback | fastfit.py | fastfit | 8 |
| `fashn` | FashnVton | GarmentDrawer | `render.bottom_models` (fallback) | fashn_vton_masked.py (+ fashn_vton.py) | fashn-vton | 8 |
| `idm` | IdmVton | GarmentDrawer | `render.top_models`, `render.layer_models` | idm_vton.py | idm-vton | 20 |
| `flux_fill` | FluxFill | Inpainter | `models.inpaint` | flux_fill.py | omnitry | 27 |
| `insert_anything` | InsertAnything | WatchDrawer | `models.watch` | insert_anything.py | omnitry | 27 |
| `sd_upscale` | SdUpscale | Upscaler | `models.upscale` | sd_upscale.py | omnitry | 14 |

To swap a model: add a runner file, an entry in `MODELS`, an adapter class for its job in models.py, and name it in the config. No call site changes. Differences between models that the steps need are flags on the adapter (`sees_whole_body`, `redraws_hem`, `reads_text`, `draws_fit`), not tests on the model's name.

| Join | What breaks it | What happens then |
|---|---|---|
| Steps → models.py (`interface`) | An adapter builds different job fields than before | The cache key changes and every picture is drawn again. `tests/test_models.py` pins the job fields of every adapter |
| Trouser fit (`items.fit` → details → spec → `params.fit`) | A drawer without `draws_fit` is the only one left | For a non-regular fit only drawers that can draw it are tried, so FASHN is skipped; if FastFit fails, the bottom step fails. Regular pants keep their old hash and cache key |
| `run_model` cache key | It includes the runner file's digest | Any edit to a runner redraws every picture that used it (seen on 22 Dec: the sleeves ran again) |
| `run_model` → GPU | Someone else takes memory after the batch started | Waits up to 15 min (`wait_for_vram_min`), then the step fails; the batch retries later |
| Runner process | Crash, hang, out of memory | Killed after `load_timeout_s` + `job_timeout_s` per image; one retry; then the step fails |
| A step's tries all fail | Checks reject every seed | Main garments: the garment before it is kept and the job is marked failed. Sleeves or watch: the outfit is kept without that touch ("skipped") |
| Vision helper (`pipe`) | Hangs or dies | Restarted once per request |

## 5. Deploy and tests

- [deploy/setup.sh](../server/deploy/setup.sh), [nextfit-api.service](../server/deploy/nextfit-api.service), [nextfit-worker.service](../server/deploy/nextfit-worker.service): install and run the two user units.
- [deploy/install-gpu-pause.sh](../server/deploy/install-gpu-pause.sh): the admin installs `nextfit-gpu` (the `sudo` join).
- [deploy/publish_app.py](../server/deploy/publish_app.py): puts a new APK in `data/app` (`file` join to `/app/latest`).
- [deploy/test_render.py](../server/deploy/test_render.py): one outfit outside the app, same batch path as the worker. `--fit` sets the pants' fit; `--person PHOTO` puts `demo_person` in the spec, and `worker/run_batch.py` then draws on that plain photo instead of decrypting the body photo (nothing is stored for it). The README pictures come from `--person docs/images/demo-mannequin.jpg`.
- Model downloads: [models/download_vision.py](../server/models/download_vision.py), [models/download_upscaler.py](../server/models/download_upscaler.py), [models/download_insert_anything.py](../server/models/download_insert_anything.py); pinned in `models/sources.lock` and the `lock.json` files.
- Tests: [tests/test_server.py](../server/tests/test_server.py), [tests/test_picker.py](../server/tests/test_picker.py), [tests/end_to_end.py](../server/tests/end_to_end.py), [tests/test_architecture.py](../server/tests/test_architecture.py); app tests in `app/test/`.

## Known weak spots

1. Fixed on 23 Dec: two worker notes named an old restore command; all now say `sudo /usr/local/sbin/nextfit-gpu restore`.
2. Fixed on 23 Dec: steps call models through one interface per job (`pipeline/models.py`), chosen in the config.
3. Runner edits invalidate the cache for every picture that runner made.
4. `cards.dart` and the reminder test call Android and the HTTP client directly.
5. A server drawing change needs an app release (`pictureVersion`) to redraw old pictures.
6. `DELETE /render/{job}` is never called: the phone cannot cancel a queued picture for an outfit that changed, so the server may still draw it.
