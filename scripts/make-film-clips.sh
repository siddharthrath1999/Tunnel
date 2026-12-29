#!/usr/bin/env bash
# Cuts the website's film clips from Blender Studio's open films (scripts/fetch-open-films.sh
# puts them in testdata/open-films/). Uses Homebrew's ffmpeg as a tool; nothing is downloaded.
#
#   scripts/fetch-open-films.sh && scripts/make-film-clips.sh
#
# Out, in site/assets/clips/: the reel's clips, each a silent H.264 MP4 in the reel's own shape,
# with its first picture as its poster (<name>.jpg), so that a film starts without a blink, and a small one to pick it by (pick-….jpg). The clips with the
# player over them come from scripts/make-player-clips.sh. design/round-3/clips.md says why each
# moment was picked. The films' title logos, which their licence doesn't cover, are left out.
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
  ff -ss "$start" -t "$length" -i "$film" -an \
     -vf "scale=$width:-2:flags=lanczos,crop=$width:$((width * 5 / 24 * 2)),format=yuv420p" \
     -c:v libx264 -preset slow -crf 24 -profile:v high -r 24 -movflags +faststart "$OUT/$name.mp4"
  ff -i "$OUT/$name.mp4" -frames:v 1 -q:v 3 "$OUT/$name.jpg"
  ff -i "$OUT/$name.jpg" -vf "scale=184:-2:flags=lanczos" -q:v 3 "$OUT/${name/reel/pick}.jpg" # the small one to pick it by
  echo "$name: $(( $(stat -f %z "$OUT/$name.mp4") / 1024 )) KB"
}

clip "Sprite Fright (2021)" 164 10 1680 reel-sprite-fright
clip "Tears of Steel (2012)" 25 10 1680 reel-tears-of-steel
clip "Spring (2019)" 346 10 1680 reel-spring
clip "Charge (2022)" 50 10 1680 reel-charge
clip "Caminandes S01E03 Llamigos" 13.5 10 1680 reel-llamigos
ls -l "$OUT" | tail -n +2
