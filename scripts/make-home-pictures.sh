#!/usr/bin/env bash
# Makes the home page's own pictures (site/assets/home): the tunnel at the top and the light at its end. (Its demos of
# the app come from scripts/make-demos.sh.)
#
#   scripts/make-home-pictures.sh tunnel   all of it (about six minutes)
#   scripts/make-home-pictures.sh film     only the film for the website again, out of build/home/tunnel-master.mp4
#
# The tunnel's walls are scenes of Blender Studio's open films (scripts/fetch-open-films.sh first). The page
# "Add Films and Shows" (add.jpg, add-phone.jpg) is a picture of the app itself, cropped, and share.jpg
# (1280 x 640, shown when somebody shares the website) is the page's headline over the tunnel, taken in a browser.
# Uses Homebrew's ffmpeg as a tool; nothing is downloaded.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=site/assets/home A=site/assets WORK=build/home
mkdir -p "$OUT" "$WORK"
ff() { /opt/homebrew/bin/ffmpeg -nostdin -hide_banner -loglevel error -y "$@"; }

film() { # small, because it's the first thing to come down, and there before the page's words have been read
  ff -i "$WORK/tunnel-master.mp4" -an -vf scale=1600:-2:flags=lanczos -c:v libx264 -preset veryslow -crf 28.5 -aq-mode 3 -profile:v high -pix_fmt yuv420p -movflags +faststart "$OUT/tunnel.mp4"
  ff -i "$WORK/tunnel-master.mp4" -frames:v 1 -q:v 4 "$OUT/tunnel.jpg" # the film's first picture, so it starts without a blink
}

tunnel() {
  scripts/tunnel-scenes.sh "$WORK/scenes"
  swiftc -O scripts/tunnel-art.swift -o "$WORK/tunnel-art"
  local art="$WORK/tunnel-art" scenes="$WORK/scenes"
  "$art" "$scenes" 1920 1334 960 747 880 film 528 1.6 \
    | ff -f rawvideo -pix_fmt rgba -s 1920x1334 -r 24 -i - -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$WORK/tunnel-master.mp4"
  film
  "$art" "$scenes" 1170 2100 585 1230 900 still "$WORK/tunnel-phone.png" 1.6
  TUNNEL_END=1.62 "$art" "$scenes" 2160 1500 1080 885 990 still "$WORK/end.png" 0.9
  TUNNEL_END=2.4 "$art" "$scenes" 1170 1500 585 1000 1150 still "$WORK/end-phone.png" 0.9
  local n; for n in tunnel-phone end end-phone; do ff -i "$WORK/$n.png" -q:v 4 "$OUT/$n.jpg"; done
}

[ $# -gt 0 ] || { sed -n '2,13p' "$0" | cut -c3-; exit 1; }
for what in "$@"; do "$what"; done
ls -l "$OUT" | awk 'NR > 1 { print $5, $9 }'
