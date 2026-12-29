#!/bin/bash
# Cuts the tunnel's scenes from the open films (scripts/fetch-open-films.sh) into the folder given.
set -euo pipefail
films="$(cd "$(dirname "$0")/../.." && pwd)/testdata/open-films"; out="$1"; mkdir -p "$out"; n=0
cut() { film="$1"; shift; for t in "$@"; do n=$((n+1))
  /opt/homebrew/bin/ffmpeg -nostdin -loglevel fatal -y -ss "$t" -i "$films/$film" -frames:v 1 -vf scale=1024:512:force_original_aspect_ratio=increase,crop=1024:512 -q:v 2 "$out/$(printf %02d $n).jpg" &
  if [ $((n % 8)) = 0 ]; then wait; fi; done; }
cut "Spring (2019).mp4" 25 37 56 72 188 200 304 319 344 360 398 416
cut "Sprite Fright (2021).mp4" 16 47 76 107 165 211 235 240 301 330 345 480 540
cut "Charge (2022).mp4" 17 50 57 84 119 141 166 182
cut "Tears of Steel (2012).mp4" 34 49 112 194 208 290 340 366 418
cut "Caminandes S01E03 Llamigos.mp4" 14 41 50 64 112
cut "Caminandes S01E02 Gran Dillama.mp4" 17 40 90
wait
