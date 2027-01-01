#!/bin/zsh
# Весь 3D-ролик: звук, экран, кадры Blender, титры, mp4. Прерванный рендер продолжается с места остановки.
#   PY=<python с numpy и pillow> ./make.sh
# Самой модели ноутбука (macbook.py, legends.swift) в репозитории нет, без неё ролик не соберётся.
# Кадры до 4-й секунды и с 14-й одинаковы для обоих языков, поэтому рендерятся один раз.
set -eo pipefail
cd "${0:h}"; B=${B:-../../build/3d}; PY=${PY:-python3}; FONT=${FONT:-../../build/promo/Nunito.ttf}; SAMPLES=${SAMPLES:-96}
mkdir -p $B/en $B/ru
for l in en ru; do
  [[ -f $B/$l/events.json ]] || $PY score.py $l $B/$l ../../Resources/Sounds
  [[ -f $B/$l/screens/01139.jpg ]] || node screens.mjs $B/$l $B/$l/screens 30
done
shoot() { caffeinate -is blender -b --factory-startup -P anim.py -- --norender --dir $B/$1 --screens $B/$1/screens --out $2 --range $3 --samples $SAMPLES | grep --line-buffered -E "FRAME|Error|Traceback"; }
shoot en $B/raw 420:1140; shoot en $B/raw 0:120; shoot en $B/en/raw 120:420; shoot ru $B/ru/raw 120:420
swiftc -O -swift-version 5 ../encode.swift -o $B/encode
for l in en ru; do
  $PY compose.py $B/raw $B/$l $B/$l/out $FONT
  $B/encode $B/$l/out $B/$l/audio.wav $B/keyrora-$l-master.mp4 30 40
  blender -b --factory-startup -P light.py -- $B/$l/out $B/$l/audio.wav $B/keyrora-$l.mp4 2040 | grep LIGHT      # для README: до 10 МБ
done
