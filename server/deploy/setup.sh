#!/bin/bash
# Installs and starts the two services for your own account. No admin rights needed. Safe to run again.
#   bash server/deploy/setup.sh            first time: also prints the token for the phone
#   bash server/deploy/setup.sh new-token  replaces the token
set -euo pipefail
S=$(cd "$(dirname "$0")/.." && pwd); cd "$S"; umask 077
mkdir -p data ~/.config/systemd/user
if [ ! -f data/token.sha256 ] || [ "${1:-}" = new-token ]; then
  T=$(envs/api/.venv/bin/python -c 'import secrets; print(secrets.token_urlsafe(32))')
  printf %s "$T" | sha256sum | cut -d' ' -f1 > data/token.sha256
  echo "Token for the phone (shown only once):  $T"
fi
for u in api worker; do sed "s#@SERVER@#$S#g" "deploy/nextfit-$u.service" > ~/.config/systemd/user/nextfit-$u.service; done
systemctl --user daemon-reload
systemctl --user enable nextfit-api nextfit-worker
systemctl --user restart nextfit-api nextfit-worker
sleep 2; systemctl --user --no-pager --lines=0 status nextfit-api nextfit-worker | grep -E "●|Active"
loginctl show-user "$USER" -p Linger | grep -q yes || echo "Still to do, so they keep running after you log out:  sudo loginctl enable-linger $USER"
