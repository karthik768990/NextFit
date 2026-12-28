# NextFit: implementation plan

Status: **approved on 21 December 2026, with one change (D2). Being built.**
Date: 21 December 2026. Based on the FitCall system design (20 December) and the validation results (21 December).

## 1. What we are building

An Android app that plans outfits for Monday to Saturday, shows each one on Karthik's own photo, and reminds him to iron until he marks it done.

- **Phone (Flutter):** makes every decision, and keeps planning and reminding when the server is off.
- **Server (FastAPI on the L40):** keeps the master copy of the data and draws the try-on pictures.
- **Connection:** Tailscale HTTPS plus a secret token.

**Done when:** the app is installed on Karthik's phone, his real wardrobe is in it, and one full Sunday 3 AM plan has produced six pictures and the week's reminders without help.

### Already done
- The try-on engine: photo repair, dressing, best of 3, checks and final picture. It runs from the command line.
- Validation: 96 of 96 test pictures rendered. V6a (best of 3 + fast upscale) is the default.

### Not started
Server API, job queue, all of the phone app, Tailscale. Flutter, the Android build tools and Tailscale are not installed on this server.

## 2. Decisions for Karthik

The plan uses the "Plan uses" column unless you change it.

| # | Question | Plan uses | Why |
|---|---|---|---|
| D1 | Should the server fetch pictures from Flipkart links? | **No, set aside.** You share the picture or a screenshot from Flipkart straight into the app. | You told me not to scrape Flipkart. Sharing takes about as many taps and does not break when their site changes. |
| D2 | What if other jobs are using the GPU, on Sunday or mid-week? | **Pause them with `gpupreempt`, for a limited time,** then let them continue where they left off. When there is enough room, nothing is paused. | Karthik's decision as server admin, 21 December. Details in section 5. |
| D3 | What is a layered outfit? | **A shirt marked "can be a layer", worn open over a tee.** Allowed on any day; the trouser and shoe rules of that day still apply. | The design does not say what goes under the layer. |
| D4 | When layering moves an outfit to next week, can its clothes be used again this week? | **No, they stay reserved.** | Otherwise the same clothes could come up twice within a few days. |
| D5 | App name | **NextFit** | It matches the repo. |

## 3. Where the plan differs from the design document

| Design says | Plan does | Reason |
|---|---|---|
| Trousers with FASHN, then shirt, then shoes | **Shoes (OmniTry), then trousers (FastFit), then shirt and layer (IDM-VTON)** | Fixed the hem and the plastic-looking trousers |
| About 4 minutes per outfit | **About 7.6 minutes of model time with best of 3.** Six together should take about 35–40 minutes, and much less once the shoes are stored (below) | 12 best-of-3 outfits took 65 minutes, before the short upscale |
| Pasted shoe photo as the last fallback | FastFit is the shoe fallback. If a garment still fails, the app shows item photos | The paste version was never built, and a wrong picture is worse than none |
| Full 45 GB GPU every day | **The app pauses other jobs for a limited time when the GPU is busy** | Only 10 GB was free when I checked today |
| Render Monday first, one by one | All six in one batch, ready at about the same time | Each model loads once instead of six times. Nobody is waiting at 3 AM |

**A useful side effect of shoes first:** the shoe step depends only on the body photo and the shoe. It takes most of the time (on average 377 of 458 seconds) and the most GPU memory (25 GB). So the server renders each shoe **once** and reuses it. After that:
- an outfit should take about 1.5 minutes of model time instead of 7.6, plus loading the models;
- it needs about 19 GB at peak instead of 25 GB, so it finds room on a shared GPU more often.

Both numbers come from the validation logs and still have to be confirmed on the real queue.

## 4. Repo layout

```
NextFit/
  app/                    Flutter app
    lib/engine/           planner, rules, scoring, learning (pure Dart, no Flutter imports)
    lib/data/             Drift tables, file store
    lib/services/         server client, alarms, notifications, sync
    lib/state/            Riverpod
    lib/screens/          home, wardrobe, week, history, settings, setup
    test/
  server/
    api/                  FastAPI routes, database, encryption
    worker/               job queue and GPU worker
    pipeline/             the try-on engine (exists)
    deploy/               service files, setup script
    tests/
  validation/             (exists)
  docs/
  .toolchain/             Flutter and Android SDK, not in git
```

Private data (wardrobe, body photo, renders, database) goes in `server/data/`: not in git, readable only by your account.

## 5. Server

Two services that restart by themselves: **API** (always quick, no GPU) and **worker** (one GPU job at a time). A crash in a model cannot take the API down.

### API
| Route | Purpose |
|---|---|
| `GET /health` | GPU name, free memory, queue length, disk space |
| `POST /items/ingest` | Photo in; cut-out, main colour, tone and type guess out |
| `PUT /items/{id}`, `DELETE /items/{id}`, `GET /items` | Master copy of the wardrobe |
| `POST /mannequin` | Upload and prepare the body photo, then render each shoe once |
| `POST /render` | Send one or more outfits; an outfit already rendered returns at once |
| `GET /render/status/{job}`, `GET /render/{job}/image` | Progress and result (phone size or full size) |
| `DELETE /render/{job}` | Cancel, for example after a flag |
| `PUT /backup`, `GET /backup` | Copy of history, taste and settings, sent after every change; restore on a new phone |

Every route needs the token. Uploads are limited in size and type. The API listens only on the server itself, and Tailscale is the only way in.

### Adding clothes works without the GPU
Background removal, colour and type guess run on the processor, so a busy GPU never blocks adding clothes. The type guess needs one small extra model (SigLIP, Apache-2.0).

- **Tone:** from the lightness of the main colour. Starting thresholds are set from the test garments, then tuned on your real clothes.
- **Shirt description:** IDM-VTON needs a short text such as "navy formal shirt". The app builds it from type and colour, and you can edit it.

### Queue
- Jobs are stored in SQLite, so a restart loses nothing.
- States: queued, waiting for GPU, running, done, failed.
- The nearest outfit date goes first. Outfits that are waiting together are rendered as one batch.
- Enough GPU memory free: the batch simply runs. Not enough: other jobs are paused with `gpupreempt`, the batch runs, and they continue where they left off.
- **Time limit:** each batch gets a worst-case limit worked out from its size, never more than 60 minutes. At the limit our job is stopped and the others continue. Finished steps are kept, so the next try goes on from there.
- If pausing is not possible (not set up, too little RAM, another pause active), the job waits and tries again.
- The pause needs admin rights. They are limited to one fixed command, installed once by Karthik and not editable by the app.
- A result with a failed garment is marked failed, and the app shows item photos.

### Storage
- Nightly clean-up: renders and history older than 365 days, step images older than 2 weeks.
- New renders stop, with a message in the app, when less than 20 GB of disk is free. The shared disk is 99 % full (105 GB free).
- The body photo and backups are encrypted on disk and unpacked only in memory. **Limit:** the key is on the same server, so this protects copied files, not against someone with admin rights there. Finished renders show you too and are protected by folder permissions only, as in your design.

## 6. Phone app

### Outfit engine
- Genre calendar: classic and casual alternate; the starting genre flips each week from the anchor Monday.
- Hard rules, exactly as in the design. If no outfit fits, it alerts you and names the rule that blocked the day.
- Shade rule (added in 1.6.4): tops and trousers are grouped by shade (black · grey/charcoal/ash/silver · white/cream/off-white · beige/khaki/tan/sand · brown · blue/denim/sky blue · navy · green/olive · red/burgundy/maroon · pink/peach · orange · yellow/mustard · purple/violet/lavender). The shade comes from the first colour word in the item's description or name, otherwise from the measured colour. A shade is worn at most twice a week per group, with at least two full days in between (Monday, then Thursday at the earliest). The two days carry over into the next week (worn on Saturday, then Tuesday at the earliest); the count of two starts again each Monday. It is a hard rule: if the wardrobe cannot fill the week, the app says which shades it needs more of. Days already planned that break it are planned again from tomorrow on.
- Shoe rule: the same pair of shoes is never worn on two wearing days in a row (Saturday and Monday count as in a row); another pair of the same colour may follow. It is a hard rule. Among the outfits allowed, shoes that blend in score higher: white with anything, black with black/grey/white/navy/blue pants, brown with brown/beige/blue/navy/green/white pants, and a bonus when the shoes repeat a colour of the top or pants.
- Six days planned together by seeded random search with backtracking, picking among the top 3.
- Re-planning for flag, item swap, layering and not worn.
- **Plan the week again** (1.7.1, a button on the week screen): every planned day from tomorrow to Saturday (on Sunday: the coming week) gets a new outfit with the Sunday rules and a new reroll, so the choices change. Today stays, since it may be worn already. Each new picture replaces the day's old job: the server cancels it if it has not started (one already drawing finishes, unused). If the wardrobe cannot fill the week, the old plan stays.
- If you install mid-week, it plans the days that are left.

### Taste learning
A small online model with three groups of weights: items, pairs and colour patterns. It starts from the rule-based scores. About one day in ten it tries something it is less sure of. It never touches hard rules, it asks before lowering a preference, and it has a reset button and a "Why this outfit?" line.

### Alarms and reminders
| When | What |
|---|---|
| Sunday 3 AM | Plan the week, send the renders. No notification |
| Sunday–Friday 7 PM | Text with tomorrow's outfit; starts the ironing task if needed |
| Every hour, except 2–6 AM | Ironing reminder with Done and Remind later. Swiping it away means it returns next hour |
| Saturday 7 PM | "Tomorrow is your day off" |

- Alarms are set again after a restart, app update or time-zone change.
- Pictures download in the background as they finish, instead of keeping the phone awake.
- **Main risk:** many phones kill background apps to save battery. The setup screen asks for the needed permissions, and a "Test alarms" button proves they work on your phone. If the 3 AM alarm was missed, the app plans the next time it runs.

### Screens
Setup, Home, Wardrobe (add, edit, share-in from other apps), This week, History, Settings.

## 7. Build order

Each phase ends with a check that must pass before the next one starts.

| Phase | Work | Passes when |
|---|---|---|
| 0. Prepare | Commit current work; install Flutter and Android tools inside the repo folder; server skeleton | An empty app builds into an APK |
| 1. Server | Database, API, token, ingest on the processor, queue, worker, shoe reuse, clean-up, encryption | A script adds 4 garments, renders an outfit and downloads it. Restarting mid-job loses nothing. A full GPU makes it pause others or wait, never fail |
| 2. Engine | Rules, planner, scoring, learning | Automatic tests plan 1,000 random weeks with no broken rule |
| 3. App core | Local database, server client, Setup, Wardrobe, Home, This week | Add an item, plan, and see the picture; with the server off, see item photos |
| 4. Reminders | Alarms, notifications, ironing, reboot handling | A shortened test clock runs a full week correctly; then the test on your phone |
| 5. The rest | History, ratings, layering, swap, backup and restore, "Why this outfit?" | Restore on a clean install gives back wardrobe, taste and settings |
| 6. Quality | Make the picker reject dark patches and flared cuffs; check the engine on your own photo and clothes | You approve pictures of 3 of your real outfits |
| 7. Real use | One real Sunday run and the following week | The "Done when" line in section 1 |

**My time:** roughly 2–4 hours of working time for phases 0 to 5. This is a rough estimate: writing the code is the short part, and builds, tests and fixes are the rest. My usage limit may split it into more than one sitting. Phase 6 depends on your photos and a free GPU, and phase 7 needs a real week.

## 8. What I need from you

| When | What |
|---|---|
| Before phase 0 | Your answers to D1–D5, and a yes to commit and push the current code |
| After phase 1 (needs your admin password, so you run the commands I give you) | Install Tailscale on the server, sign in, switch on HTTPS for your account, install the GPU pause command, and let the services keep running when you are logged out |
| Phase 4 | Phone model and Android version; install the APK; press "Test alarms" |
| Phase 6 | One full-body photo (front, plain wall, fitted clothes, feet visible) and photos of your clothes. At least 6 tops and 6 trousers are needed for a week without repeats: 3 or more shirts, 3 or more casual tops, and 3 or more jeans or cargos |

## 9. Kept out of this sprint

- **Correct printed text and logos on shirts.** The shirt model scrambled the lettering in every try I checked. Fixing it needs separate work. Plain and patterned clothes are not affected by this.
- **Flipkart link fetching** (D1).
- **iPhone, several users, Play Store.**
- **Selling the app.** IDM-VTON, FastFit and the FLUX model behind OmniTry are licensed for non-commercial use only. The plan assumes this stays your personal app.

## 10. Risks

| Risk | Plan |
|---|---|
| GPU busy | Other jobs are paused for a limited time. If that fails, item photos stand in and renders retry |
| A paused job does not come back | `gpupreempt` has a watchdog that restores it; the server checks after every run and shows a warning in the app |
| Phone kills alarms | Permissions at setup, test button, plan on next run |
| The engine has been tested on only one person photo | Your photo is tested in phase 6. This can be moved earlier, right after phase 1, if you send it |
| Disk fills up | Limits and clean-up in section 5 |
| Lost phone | At most one week of learning lost; wardrobe is on the server |
