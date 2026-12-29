#!/bin/bash
# Cuts the drawings' scenes from the open films (scripts/fetch-open-films.sh), at their own size, into the folder given.
set -euo pipefail
films="$(cd "$(dirname "$0")/../.." && pwd)/testdata/open-films"; out="$1"; mkdir -p "$out"
cut() { film="$1"; shift; for pair in "$@"; do
  /opt/homebrew/bin/ffmpeg -nostdin -loglevel fatal -y -ss "${pair#*=}" -i "$films/$film" -frames:v 1 -q:v 2 "$out/${pair%%=*}.jpg" &
  while [ "$(jobs -r | wc -l)" -ge 8 ]; do wait -n 2>/dev/null || sleep 0.1; done; done; }
cut "Spring (2019).mp4" fog=25 girl=56 spring=72 fern=188 deep=200 lowcloud=344 cotton=360 meadow=398 stone=416
cut "Sprite Fright (2021).mp4" snail=16 woods=76 sprite=165 camp=240 night=301 knife=480
cut "Charge (2022).mp4" desk=17 charge=50 green=84 master=119 signal=141 hearth=182
cut "Tears of Steel (2012).mp4" canal=34 circuit=49 steel=112 crew=208 lookout=340 room=366
cut "Caminandes S01E03 Llamigos.mp4" llama=14 rail=41 mine=64 cliff=112
cut "Caminandes S01E02 Gran Dillama.mp4" bush=40 sun=90
wait
