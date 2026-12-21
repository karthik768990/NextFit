#!/bin/sh
# Runs one prepared batch as the normal user. The argument is only a batch name, never a path.
cd "$(dirname "$0")/.." || exit 1
case "$1" in *[!0-9_]*|"") echo "bad batch name" >&2; exit 2;; esac
umask 077
exec envs/vision/.venv/bin/python -m worker.run_batch "$1"
