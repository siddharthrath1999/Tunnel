#!/usr/bin/env bash
# Cuts the website's film clips from Blender Studio's open films (scripts/fetch-open-films.sh
# puts them in testdata/open-films/). Uses Homebrew's ffmpeg as a tool; nothing is downloaded.
#
#   scripts/fetch-open-films.sh && scripts/make-film-clips.sh
#
# Out, in site/assets/clips/: each clip as a silent H.264 MP4 that fades in and out, so its
# loop is soft, with a still a second in as its poster (<name>.jpg); and the stills of Charge
# that the player's timeline preview shows. design/round-3/clips.md says why each moment was
# picked. The films' title logos, which their licence doesn't cover, are left out.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FILMS="$ROOT/testdata/open-films"
OUT="$ROOT/site/assets/clips"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
[ -f "$FILMS/Spring (2019).mp4" ] || { echo "Run scripts/fetch-open-films.sh first." >&2; exit 1; }
mkdir -p "$OUT"

clip() { # clip <film> <start s> <length s> <width> <name>
  local film="$FILMS/$1.mp4" start="$2" length="$3" width="$4" name="$5"
  local out_at; out_at=$(echo "$length - 0.5" | bc)
  ff -ss "$start" -t "$length" -i "$film" -an \
     -vf "scale=$width:-2:flags=lanczos,fade=t=in:st=0:d=0.4,fade=t=out:st=$out_at:d=0.5,format=yuv420p" \
     -c:v libx264 -preset slow -crf 23 -profile:v high -r 24 -movflags +faststart "$OUT/$name.mp4"
  ff -ss "$(echo "$start + 1.2" | bc)" -i "$film" -frames:v 1 -vf "scale=$width:-2:flags=lanczos" -q:v 3 "$OUT/$name.jpg"
  echo "$name: $(( $(stat -f %z "$OUT/$name.mp4") / 1024 )) KB"
}

clip "Spring (2019)" 383 12 1600 spring                 # the first screen: the girl and her dog, then the valley
clip "Charge (2022)" 160 12 1280 charge                 # the player, up close: by the fire
clip "Sprite Fright (2021)" 164 10 960 reel-sprite-fright
clip "Tears of Steel (2012)" 25 10 960 reel-tears-of-steel
clip "Spring (2019)" 346 10 960 reel-spring
clip "Charge (2022)" 46 10 960 reel-charge
clip "Caminandes S01E03 Llamigos" 6 10 960 reel-llamigos
clip "Caminandes S01E02 Gran Dillama" 113 13 960 up-next   # its credits roll six seconds in

for at in 24 50 100 141 183; do  # what the timeline preview shows as the pointer glides along
  ff -ss "$at" -i "$FILMS/Charge (2022).mp4" -frames:v 1 -vf "scale=480:-2:flags=lanczos" -q:v 4 "$OUT/charge-at-$at.jpg"
done
ls -l "$OUT" | tail -n +2
