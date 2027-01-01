#!/bin/bash
# Пересобирает ролики и живые картинки для README.
# Нужны: Google Chrome, node, python3 с numpy (можно указать PYTHON=...), img2webp (brew install webp).
set -euo pipefail
cd "$(dirname "$0")"
OUT="$PWD/../build/promo"; DOCS="$PWD/../docs"; PYTHON="${PYTHON:-python3}"
mkdir -p "$OUT/en" "$OUT/ru" "$DOCS"
[ -d node_modules ] || npm ci --silent --no-fund --no-audit
font() { [ -f "$OUT/$1" ] || curl -fsSL -o "$OUT/$1" "https://github.com/google/fonts/raw/main/ofl/$2"; }
font Nunito.ttf "nunito/Nunito%5Bwght%5D.ttf"
font Mono.ttf "jetbrainsmono/JetBrainsMono%5Bwght%5D.ttf"
cp ../Resources/Icon/icon.png "$OUT/icon.png"
swiftc -O -swift-version 5 encode.swift -o "$OUT/encode" 2>/dev/null
for l in en ru; do
  "$PYTHON" score.py $l "$OUT/$l" ../Resources/Sounds
  node render.mjs "$OUT" $l 60
  "$OUT/encode" "$OUT/$l/frames" "$OUT/$l/audio.wav" "$OUT/Keyrora-video-$l.mp4" 60 12
  NOISE=0 node render.mjs "$OUT" $l 30          # для README: до 10 МБ, прикрепляется через редактор GitHub
  "$OUT/encode" "$OUT/$l/frames-clean" "$OUT/$l/audio.wav" "$OUT/keyrora-$l.mp4" 30 2.15
done
node loops.mjs "$OUT" "$DOCS"
