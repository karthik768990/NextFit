#!/bin/bash
# Lets the NextFit worker pause other GPU jobs for a limited time. Run ONCE, by an administrator:
#   sudo bash server/deploy/install-gpu-pause.sh
#
# It copies gpupreempt.py to a place only root can change, and allows one fixed command without a password.
# Your account cannot use that command to run anything else as root: the render itself runs as your normal user.
set -euo pipefail
[ "$(id -u)" = 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ] || { echo "Run it with sudo from your own account."; exit 1; }
OWNER=$SUDO_USER
HOME_DIR=$(getent passwd "$OWNER" | cut -d: -f6)
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HOME_DIR/gpupreempt.py}
# Users whose jobs are never paused, separated by spaces. Kept in a private file, because this repository is public.
PROTECT=${NEXTFIT_PROTECT_USERS-$(tr -s '\n' ' ' < "$HERE/data/protect_users" 2>/dev/null || true)}; PROTECT=$(echo $PROTECT)
CKPT=$(command -v cuda-checkpoint) || { echo "cuda-checkpoint was not found"; exit 1; }
SMI=$(command -v nvidia-smi)
[[ "$HERE" =~ ^[A-Za-z0-9_/.-]+$ && "$OWNER" =~ ^[a-z0-9_-]+$ && "$PROTECT" =~ ^[a-z0-9_\ -]*$ ]] || { echo "Unexpected characters in a path or name"; exit 1; }

install -o root -g root -m 755 "$SRC" /usr/local/sbin/gpupreempt
FLAGS=""; for u in $PROTECT; do FLAGS="$FLAGS --protect-user $u"; done
cat > /usr/local/sbin/nextfit-gpu.new <<EOF
#!/bin/bash
# Installed by NextFit. Owned by root on purpose: do not make it writable.
set -eu
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin CUDA_CHECKPOINT_BIN=$CKPT NVIDIA_SMI_BIN=$SMI
unset GPUPREEMPT_TEST GPUPREEMPT_STATE_DIR GPUPREEMPT_LOG PYTHONPATH PYTHONHOME || true
case "\${1:-}" in
  restore) [ \$# = 1 ] || exit 2; exec /usr/bin/python3 -I /usr/local/sbin/gpupreempt restore;;
  run) [ \$# = 4 ] || exit 2;;
  *) echo "usage: nextfit-gpu run NEED_GB MINUTES BATCH | restore" >&2; exit 2;;
esac
[[ "\$2" =~ ^[0-9]{1,2}\$ && "\$2" -ge 1 && "\$2" -le 32 ]] || { echo "bad memory size" >&2; exit 2; }
[[ "\$3" =~ ^[0-9]{1,2}\$ && "\$3" -ge 1 && "\$3" -le 60 ]] || { echo "bad time limit" >&2; exit 2; }
[[ "\$4" =~ ^[0-9]{4}_[0-9]{6}\$ ]] || { echo "bad batch name" >&2; exit 2; }
exec /usr/bin/python3 -I /usr/local/sbin/gpupreempt run --need-gb "\$2" --max-minutes "\$3" --as-user $OWNER$FLAGS --notify -- $HERE/worker/run_batch.sh "\$4"
EOF
chown root:root /usr/local/sbin/nextfit-gpu.new; chmod 755 /usr/local/sbin/nextfit-gpu.new; mv /usr/local/sbin/nextfit-gpu.new /usr/local/sbin/nextfit-gpu
echo "$OWNER ALL=(root) NOPASSWD: /usr/local/sbin/nextfit-gpu" > /etc/sudoers.d/nextfit-gpu.new
chmod 440 /etc/sudoers.d/nextfit-gpu.new
visudo -cf /etc/sudoers.d/nextfit-gpu.new >/dev/null && mv /etc/sudoers.d/nextfit-gpu.new /etc/sudoers.d/nextfit-gpu || { rm -f /etc/sudoers.d/nextfit-gpu.new; echo "The permission file was rejected; nothing was allowed."; exit 1; }
echo "Done. Never paused: ${PROTECT:-nobody}. To undo: sudo rm /etc/sudoers.d/nextfit-gpu /usr/local/sbin/nextfit-gpu"
