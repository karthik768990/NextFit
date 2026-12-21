#!/bin/bash
# Shows the app in a browser with sample clothes: no phone, no APK, no server.
#   bash app/preview.sh        then open http://localhost:8085 (VS Code forwards the port by itself)
# Saved changes show up in the open page by themselves. Press q to stop.
#   bash app/preview.sh stop   stops a copy that is still running (PORT=... picks another copy)
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
export PATH="$PWD/../.toolchain/flutter/bin:$PATH"
WASM=https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.3/sqlite3.wasm
[ -s web/sqlite3.wasm ] || { curl -fsSL "$WASM" -o web/sqlite3.wasm.tmp && mv web/sqlite3.wasm.tmp web/sqlite3.wasm; }
PORT=${PORT:-8085}
if ss -ltn | grep -qE "127.0.0.1:($PORT|$((PORT + 1))) "; then
  echo "The preview is already running, or another program uses port $PORT or $((PORT + 1))."
  echo "Stop it with:  bash $PWD/preview.sh stop"
  [ "${1:-}" = stop ] || exit 1
fi
if [ "${1:-}" = stop ]; then
  pkill -u "$(id -u)" -f "web-port $((PORT + 1)) .*lib/preview.dart" || true; pkill -u "$(id -u)" -f "preview_proxy.py $PORT " || true
  echo "Stopped."; exit 0
fi
echo "Starting. This takes about a minute."
PID=$(mktemp); SEEN=$(mktemp)
# Tells Flutter to rebuild whenever a file in lib/ was saved.
( while sleep 1; do
    if [ -s "$PID" ] && [ -n "$(find lib -name '*.dart' -newer "$SEEN" -print -quit)" ]; then touch "$SEEN"; kill -USR2 "$(cat "$PID")" 2>/dev/null || true; fi
  done ) & WATCH=$!
python3 preview_proxy.py "$PORT" $((PORT + 1)) & PROXY=$!
trap 'kill $WATCH $PROXY 2>/dev/null; rm -f "$PID" "$SEEN"' EXIT
# The address Flutter prints is the inner one, so ours is shown when it is ready.
( until curl -sf -o /dev/null "http://127.0.0.1:$((PORT + 1))/"; do sleep 1; done; sleep 1; printf '\n>>> READY. Open http://localhost:%s <<<   (q stops it)\n\n' "$PORT" ) &
flutter run -d web-server --web-hostname 127.0.0.1 --web-port $((PORT + 1)) --pid-file "$PID" -t lib/preview.dart "$@"
