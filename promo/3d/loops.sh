#!/bin/zsh
# Картинки для README из 3D-сцены: шапка из готовых кадров ролика и четыре зацикленных эффекта. Сначала make.sh.
#   PY=<python с numpy и pillow> ./loops.sh          нужен img2webp: brew install webp
set -eo pipefail
cd "${0:h}"; B=${B:-../../build/3d}; PY=${PY:-python3}; DOCS=${DOCS:-../../docs}
$PY loops.py $B
for n in wave sparks glow music; do
  d=$B/loop-$n; [[ $n == music ]] && r=60:120 || r=90:180
  node screens.mjs $d $d/screens 30
  caffeinate -is blender -b --factory-startup -P anim.py -- --norender --dir $d --screens $d/screens --out $d/raw --range $r --size 960x540 --samples 96 | grep --line-buffered -E "FRAME|Error|Traceback"
done
$PY webp.py $B $DOCS
