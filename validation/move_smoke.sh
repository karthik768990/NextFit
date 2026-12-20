#!/usr/bin/env bash
# Proves the move from ~/fitcall-tryon-test worked: same chain, same inputs, same seeds as its final image.
set -euo pipefail
S=~/project_playground/NextFit/server; P=~/fitcall-tryon-test/prepared; O=~/project_playground/NextFit/validation/runs/move_smoke; R=$S/pipeline/render/runners
free=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits)
[ "$free" -ge 30000 ] || { echo "FAIL only $free MiB VRAM free"; exit 1; }
run() { # env script args...
  local e=$1 r=$2; shift 2
  for t in 1 2; do echo "$(date +%T) RUN $r try $t"; timeout 900 $S/envs/$e/.venv/bin/python $R/$r.py "$@" > ~/project_playground/NextFit/logs/move_smoke_$r.log 2>&1 && { tail -1 ~/project_playground/NextFit/logs/move_smoke_$r.log; return 0; }; done
  echo "FAIL $r"; tail -5 ~/project_playground/NextFit/logs/move_smoke_$r.log; return 1; }
run fashn-vton fashn_vton_masked --person $P/person_768x1024.png --garment $P/bottom.png --slot bottom --seed 123 --out $O/1.png
run idm-vton idm_vton --person $O/1.png --garment $P/top.png --slot top --seed 123 --out $O/2.png
run omnitry omnitry --person $O/2.png --garment $P/shoe.png --slot shoe --seed 2026 --out $O/3_omnitry.png
run fastfit fastfit --person $O/2.png --garment $P/shoe.png --slot shoe --seed 42 --out $O/3_fastfit.png
$S/envs/tools/.venv/bin/python - <<'PY'
import numpy as np; from pathlib import Path; from PIL import Image
o=Path.home()/'project_playground/NextFit/validation/runs/move_smoke'; c=Path.home()/'fitcall-tryon-test/results/chain'
for n,m in (('1','1_bottom_fashn-vton-masked_seed123'),('2','2_top_idm-vton_seed123_on_bottom123'),('3_omnitry','3_outfit_omnitry_picked'),('3_fastfit','3_outfit_fastfit_picked')):
    a,b=(np.asarray(Image.open(p).convert('RGB'),float) for p in (o/f'{n}.png',c/f'{m}.png'))
    print('COMPARE',n,'mean abs diff vs old result',round(abs(a-b).mean(),3),'max',abs(a-b).max())
PY
echo SMOKE DONE
