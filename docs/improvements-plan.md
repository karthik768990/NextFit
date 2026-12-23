# Improvements plan

This plan covers the six points in `improvements.md`. For each one it says what changes, where in the code, how it is tested, and what could break.

## Order

| Step | Point | Why at this point | App release? | Status (23 Dec) |
|---|---|---|---|---|
| 1 | 2. architecture.md | Shows the map of the system before anything moves, so you can mark weak links first | No | Done |
| 2 | 3. Model interfaces | Easier once the map exists; no change in behaviour | No | Done |
| 3 | 4. Duplicate code | Follows the interfaces, because much of the repeated code is model-calling code | No | Done. Runner files are left alone: an edit there redraws every picture |
| 4 | 1. Trouser fit | New feature, built on the new interfaces | Yes | Done, fits approved from test renders |
| 5 | 6. Week slide and wardrobe tabs | App screens only | Yes (same release as step 4: 1.7.0) | Done |
| 6 | 5. Docs and README pictures | Last, so the screenshots show the final screens | No | Done, on the demo photo in `docs/images/` |

Steps 1–3 must not change a single picture.

Step 2 is checked with a golden test: for a fixed set of outfits, the jobs sent to each model must stay exactly the same before and after the change. Then the cache hits and nothing is redrawn, so no GPU time is spent.

---

## Step 1: architecture.md (point 2)

**What**

A new file, `docs/architecture.md`, holds Mermaid diagrams at three levels:

1. **System:** phone app ↔ server API ↔ worker ↔ GPU pipeline ↔ the `nextfit-gpu`/gpupreempt pause, plus the update channel.
2. **App:**
   - screens → Riverpod state → `Core` service → engine (planner, rules, taste, shades) → Drift DB;
   - `Sync` → `ports.dart` → HTTP.
3. **Pipeline:**
   - ingest → render chain (footwear → bottom → top/layer → sleeves → watch) → face paste → upscale;
   - the vision helper process;
   - the runner processes, one per model.

Every arrow is labelled with how the two parts are joined, so you can see which links are hard-wired:

| Label | Meaning |
|---|---|
| `call` | Direct function call (tight coupling) |
| `interface` | Through an interface or port (can be swapped) |
| `http` | HTTP, with the route named |
| `subprocess+json` | A model runner process fed a JSON job |
| `pipe` | The vision helper's stdin/stdout |
| `file` | Shared files on disk, with the folder named |
| `db` | Drift (app) or sqlite (server) |
| `sudo-wrapper` | The GPU pause |

Each block also lists its failure mode in one line, for example "GPU full → batch waits", "model fails all seeds → garment before it is kept", "phone offline → queue".

**How Claude Code is made to keep it up to date.** A note alone can be ignored, so the rule has teeth:

- **The written rule.** A short `CLAUDE.md` in the repo root says: any change that adds, removes or rewires a module, model, route or table must update `docs/architecture.md` in the same commit.
- **A test that fails when the map is stale.** `server/tests/test_architecture.py` lists:
  - every Python module under `server/pipeline`, `server/api` and `server/worker`;
  - every Dart file under `app/lib`;
  - every model in `MODELS`;
  - every API route.

  It fails if one of them is not named in `architecture.md`. The test runs with the usual server tests, so a stale map shows up as a red test.

**Risk:** small. The only cost is keeping the map in step, which the test enforces.

**Your part:** you read the diagrams and mark the links you think can break. I then turn those into fixes.

---

## Step 2: Model interfaces (point 3)

**Today**

- The pipeline calls `run_model("idm", jobs, …)`, `run_model("flux_fill", …)`, `run_model("omnitry", …)` and `run_model("sd_upscale", …)` by model name in four places: `chain.py`, `extras.py` (twice) and `finish.py`.
- Each call site builds its job dict by hand, with model-specific keys (`leg_margin`, `description`, `strength`, `keep_mask`).
- Swapping a model therefore means editing the call sites.

**New:** `server/pipeline/models/`, with one interface per *job to be done*, not per model:

| Interface (role) | Method | Today's model(s) |
|---|---|---|
| `TopDrawer` | `draw(person, shirt, description, keep_mask=None, seeds) → tries` | IDM-VTON |
| `BottomDrawer` | `draw(person, trousers, fit, seeds) → tries` | FastFit, then FASHN |
| `ShoeDrawer` | `draw(person, shoes, seeds) → tries` | OmniTry, then FastFit |
| `WatchDrawer` | `draw(wrist_crop, watch, seeds) → tries` | OmniTry |
| `Inpainter` | `fill(image, mask, prompt, strength, seeds) → tries` | FLUX.1-Fill (sleeves) |
| `Upscaler` | `upscale(image) → image` | SD upscaler |
| `Parser`, `Similarity` | `parse(image)`, `score(ref, images)` | The vision helper |

- **Adapters.** Each model gets a small adapter class, for example `IdmTopDrawer` or `FastFitBottomDrawer`. It turns the role's arguments into that runner's job dict and calls `run_model`.
- **Config.** `config/pipeline.yaml` names the adapter per role (`roles: {top: [idm], bottom: [fastfit, fashn], …}`), replacing `bottom_models` and friends. A new model then needs one adapter file, one runner file and one line of config. No call site changes.
- **Call sites change shape**, as in your example. The current

  ```python
  outputs = run_model(model, jobs, cfg, work)
  ```

  becomes

  ```python
  tries = roles.top_drawer(cfg).draw(person, shirt, description, seeds=…)
  ```

- **App side.** The app already talks to the server through `services/ports.dart`. I'll check that every screen goes through it and that nothing calls HTTP directly, and fix any that do.

**What could break**

- **Cache keys.** If an adapter builds a job even slightly differently (key order is fine; a missing key, a float written as an int or a new default is not), the cache key changes. Every outfit would then redraw: hours of GPU time and pauses of other people's jobs.
  - Guard: the golden test records the job dicts that today's code sends for 6 fixed outfits (all slots, with and without a layer, rolled, watch). The new code must produce byte-identical dicts.
- **The retry and fallback order** (best of 3 seeds, extra seeds, fallback model) lives in `render_step`. It stays there and only asks the role for the next adapter, so the order can't drift.
- **Checks that branch on the model name.** For example, `remove_false_hem` runs only for FASHN. Each becomes a flag on the adapter (`redraws_hem = True`) rather than a name test.

**Test:** server pytest plus the golden test, then one real test render. It must show a 100% cache hit and finish in seconds with no GPU pause.

---

## Step 3: Remove duplicate code (point 4)

**How I find it:** pylint's duplicate-code check on the server, plus a read through the Dart screens. The pylint check is already in the server env; if it isn't, I'll ask before installing anything.

**Known candidates**

- **Server.** `extras.sleeves` and `extras.watch` repeat the same pattern: crop → write job → run the model → diff → mask → pick a try → paste back.
  - That becomes one `try_and_paste(crop, role, check, pick)` helper.
  - The `R.cut(...)` / `read_rgb` / `save_png` triplets become a small `View` class with `.cut()` and `.put()`.
- **Runners.** All seven share `common.main`, but each repeats the image resizing and seed setup. Those move into `common`.
- **App.**
  - The repeated `Card + InkWell + Press + Hero + Photo` blocks in `week.dart`, `wardrobe.dart`, `cards.dart` and `day.dart` become one `PhotoCard` widget.
  - The repeated `Notice` and bottom sheets become one `AskSheet`.

**Rule:** behaviour stays the same. Each refactor is its own commit with the tests green, so any one can be undone alone.

**What could break**

- **Screen tests** (`screens_test.dart`) find widgets by type or text. They may need updating, but only where a widget type is renamed, never where the behaviour changes.
- **Line counts.** Some functions get shorter, but a few helpers may add lines. The goal is one place per idea, not fewer lines.

---

## Step 4: Trouser fit (point 1)

**What you see**

- On the item screen, for pants only, there is a "Fit" choice: **Regular (as now)** · Slim · Straight · Loose.
- The default is Regular, which draws exactly as today. No picture changes for trousers you don't touch.

**How it is drawn:** FastFit already draws the trousers inside a "leg mask": the legs widened sideways by `leg_margin` (0.25 today, in `runners/fastfit.py` `leg_mask`). Fit becomes the shape of that mask:

| Fit | Mask |
|---|---|
| Regular | Today's mask, `margin 0.25`, unchanged |
| Slim | `margin 0.08`, tapered to the ankle |
| Straight | The same width from knee to hem (width taken at the knee), `margin 0.25` |
| Loose | `margin 0.6`, wider at the hem |

The text "slim fit"/"loose fit" is also added to the garment description, for the models that read text.

**Plumbing**

1. App:
   - a new `fit` column on `Items`, with a Drift migration from schema 1 to 2 and a default of `regular`;
   - the column is sent in `details` (`sync.dart`) and restored from backup;
   - pants only.
2. Server:
   - the worker copies `fit` into the outfit job;
   - `BottomDrawer.draw(..., fit)` maps it to the mask settings;
   - fit is part of the outfit hash, so changing it redraws just those days.
3. The checks (`check_step`) use the new mask as "inside", so the wider loose legs are not flagged as "changed outside".

**What could break (honest list)**

- **Slim may not get slimmer.** The body photo's own trousers sit in the area being redrawn, and FastFit tends to fill the whole mask with cloth. Slim may therefore come out only a little narrower.
  - Fix if needed: first paint the background over the old trouser area outside the slim mask, as the sleeves now do with the skin underpaint.
- **Loose may look baggy or drift** onto the shoes, which are drawn before the trousers. The shoe hem rule may need a tweak.
- **FASHN (the fallback) has no mask setting**, so a fallback picture would always be regular fit. Plan: for non-regular fits, FASHN is skipped and FastFit gets the extra seeds.
- **The Drift migration** is the riskiest app change: a mistake there loses the wardrobe on the phone.
  - Guard: a migration test that opens a schema-1 database copy and checks every row survives.
  - The server backup still holds everything.

**Test:** one test render per fit on the beige cargos, about 10 minutes each, 4 renders. You choose the margins from a side-by-side, the same way as for the sleeve roll. The app tests cover the migration and the pants-only choice.

---

## Step 5: Week slide and wardrobe tabs (point 6)

**Week**

- My proposal: the week screen becomes a horizontal **swipe through the days**, one big card per day with the full outfit picture. It opens on today, with a row of day dots (Mon–Sat) at the top to jump to a day.
- Tapping still opens the day screen.
- The current list stays available behind a "list" toggle in case you prefer it on some days.

**Wardrobe**

- Tabs at the top: **All** (the default) · Tops · Pants · Footwear · Watches, each with its count.
  - All shows every item, grouped as today.
  - A tab shows only that type, as a picture grid with bigger tiles.
- Swiping left and right moves between tabs.
- The "you still need more clothes" notice stays on All.

**What could break**

- `week_test.dart`, `screens_test.dart` and `holiday_test.dart` look for the week list. They will be updated for the swipe view.
- The Hero animation from a week card to the day screen must keep one tag per day, so a duplicate-tag crash doesn't happen when the dots and the cards are both on screen.
- Away (holiday) days and the "Not worn" and ironing labels must still show on the big cards. The tests check each of them.

---

## Step 6: Docs and README pictures (point 5)

**One home per topic, with no repeats between files**

| File | Covers |
|---|---|
| `README.md` | What NextFit is, pictures, setup, build, release |
| `docs/architecture.md` | The map (step 1) |
| `model-usage.md` | Which model does what, and why |
| `docs/implementation-plan.md` | Feature rules (outfit rules, shades, ironing, holidays) |

Where two files say the same thing today, one keeps it and the other links to it.

**Pictures, kept small (under 300 KB each), in `docs/images/`**

- The home screen and the week swipe, from the emulator, on a demo wardrobe and not your data.
- The wardrobe tabs.
- One finished outfit on the **generic mannequin** (`server/data/mannequin`). Never your own photo.

**README layout:** a hero image, a short "what it does" list with icons, then the screenshots in a row, then the setup steps.

**What could break:** privacy. The repo is public.

- Before committing, I'll check every image for your face, your name or a username, server paths, and the token.
- I'll show you each picture before it goes in.

---

## Decisions so far

- **Week view:** swipe through the days of this week (your answer). The list toggle is dropped unless you ask for it.
- **CLAUDE.md:** goes into the public repo (your answer).
- **Plan:** approved (your answer). Work starts with architecture.md once you approve the watch wrap.
- **Slim fit:** the old trouser area outside the slim mask is first painted over with the background (and legs where needed), like the skin underpaint for the rolled sleeves. FastFit then draws the slim trousers on top, so they can come out narrower than the trousers in the body photo (your answer).
- **Mannequin:** `server/data/mannequin` holds only the body photo the phone uploaded (your own photo), stored encrypted, so it can't be opened in the editor and is not for the README.

- **Fits:** Regular / Slim / Straight / Loose, approved from test renders on 23 Dec. Straight and Loose differ only a little from Regular on trousers that are already straight-cut.
- **Demo photo:** supplied by you on 23 Dec, kept as `docs/images/demo-mannequin.jpg`; `deploy/test_render.py --person` draws on it.
- **Git:** from 23 Dec you make all commits; Claude Code leaves its changes in the working tree.
