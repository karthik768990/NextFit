#!/bin/bash
# Shows the app in a browser with sample clothes: no phone, no APK, no server.
#   bash app/preview.sh        then open http://localhost:8085 (VS Code forwards the port by itself)
# Saved changes are picked up by themselves: reload the browser page to see them. Press q to stop.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
export PATH="$PWD/../.toolchain/flutter/bin:$PATH"
WASM=https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.3/sqlite3.wasm
[ -s web/sqlite3.wasm ] || { curl -fsSL "$WASM" -o web/sqlite3.wasm.tmp && mv web/sqlite3.wasm.tmp web/sqlite3.wasm; }
PID=$(mktemp); SEEN=$(mktemp)
# Tells Flutter to rebuild whenever a file in lib/ was saved.
( while sleep 1; do
    if [ -s "$PID" ] && [ -n "$(find lib -name '*.dart' -newer "$SEEN" -print -quit)" ]; then touch "$SEEN"; kill -USR2 "$(cat "$PID")" 2>/dev/null || true; fi
  done ) & WATCH=$!
PORT=${PORT:-8085}; python3 preview_proxy.py "$PORT" $((PORT + 1)) & PROXY=$!
trap 'kill $WATCH $PROXY 2>/dev/null; rm -f "$PID" "$SEEN"' EXIT
flutter run -d web-server --web-hostname 127.0.0.1 --web-port $((PORT + 1)) --pid-file "$PID" -t lib/preview.dart "$@"
