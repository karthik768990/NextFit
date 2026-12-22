# Working rules for Claude Code in NextFit

## Keep the architecture map true
- [docs/architecture.md](docs/architecture.md) is the map of the system: every module, model runner and API route, and how each pair is joined (`call`, `interface`, `http`, `subprocess+json`, `pipe`, `file`, `db`, `sudo`, `provider`).
- Any change that adds, removes, renames or rewires a module, model, route or table updates the map **in the same commit**: the diagram, the join's label, and its "what breaks it / what happens then" row.
- `server/tests/test_architecture.py` fails when a module, model or route is missing from the map. Run it with the server tests.

## Where code goes
- Write code only in this repository. Anything outside it needs the owner's approval first.
- Temporary files go in your scratchpad, not in the repo.

## Safety on the shared server
- No `sudo`, except the one command the admin allows: `sudo -n /usr/local/sbin/nextfit-gpu run|restore`. Never touch other users' processes or files.
- The GPU is shared: check free memory before any GPU step. Never start GPU work while another pause is running or left over (`worker.main.pause_running`, `pause_left_over`).
- The disk is nearly full: check `df -h ~` before downloads and clean up test output you made.
- Stop only processes you started, by their id.

## Secrets and private data
- Never open, print or commit `private_token.md`. Never print tokens; `unset HF_TOKEN` before model commands.
- `server/data/` is private (body photo, wardrobe, renders) and git-ignored. Never commit pictures of the owner or usernames from the server.

## Models and data
- Openly licensed sources only. Pin every package, model revision and tool; record new models in `server/models/sources.lock` or a `lock.json`, and in the licence table of the README.
- Do not scrape shopping sites, and do not get past logins, paywalls or bot checks.
- Ask before installing system packages or SDKs.

## Before you commit
- App: `flutter analyze` and `flutter test` (toolchain under `.toolchain/`, see the README).
- Server: `envs/api/.venv/bin/python -m pytest -q tests/` from `server/`.
- A change to how pictures are drawn raises `RENDER_VERSION` in `server/api/settings.py`. Old pictures are redrawn only when the app's `Sync.pictureVersion` is raised in a release.
- Update [model-usage.md](model-usage.md) when a model or its settings change.
