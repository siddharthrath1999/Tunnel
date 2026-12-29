#!/usr/bin/env bash
# Makes the home page's own pictures and films (site/assets/home), each only when named:
#
#   scripts/make-home-pictures.sh tunnel   the tunnel at the top and the light at its end (about six minutes)
#   scripts/make-home-pictures.sh clips    close cuts of the app's own films (site/assets/player, loops, library),
#                                          so that their words can be read at the size they're shown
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

tunnel() {
  scripts/tunnel-scenes.sh "$WORK/scenes"
  swiftc -O scripts/tunnel-art.swift -o "$WORK/tunnel-art"
  local art="$WORK/tunnel-art" scenes="$WORK/scenes"
  "$art" "$scenes" 1920 1334 960 747 880 film 528 1.6 \
    | ff -f rawvideo -pix_fmt rgba -s 1920x1334 -r 24 -i - -c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p "$WORK/tunnel-master.mp4"
  ff -i "$WORK/tunnel-master.mp4" -an -vf scale=1800:-2:flags=lanczos -c:v libx264 -preset slow -crf 28.5 -profile:v high -pix_fmt yuv420p -movflags +faststart "$OUT/tunnel.mp4"
  ff -i "$WORK/tunnel-master.mp4" -frames:v 1 -q:v 4 "$OUT/tunnel.jpg" # the film's first picture, so it starts without a blink
  "$art" "$scenes" 1170 2100 585 1230 900 still "$WORK/tunnel-phone.png" 1.6
  TUNNEL_END=1.62 "$art" "$scenes" 2160 1500 1080 885 990 still "$WORK/end.png" 0.9
  TUNNEL_END=2.4 "$art" "$scenes" 1170 1500 585 1000 1150 still "$WORK/end-phone.png" 0.9
  local n; for n in tunnel-phone end end-phone; do ff -i "$WORK/$n.png" -q:v 4 "$OUT/$n.jpg"; done
}

cut() { # cut <name> <film> <quality> <crop> [more filters]
  # The film loses the fades to black at its ends; instead its end melts into its beginning, so it goes
  # round without a blink. Its first picture is its poster; the still has the player's controls up.
  local length end; length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$2.mp4"); end=$(echo "$length - 0.6" | bc)
  ff -i "$2.mp4" -an -filter_complex "[0]fps=24,crop=$4${5:-},split[a][b];[a]trim=1.05:$end,setpts=PTS-STARTPTS[film];[b]trim=0.55:1.05,setpts=PTS-STARTPTS[start];[film][start]xfade=duration=0.5:offset=$(echo "$end - 1.55" | bc)" \
    -c:v libx264 -preset slow -crf "$3" -profile:v high -pix_fmt yuv420p -movflags +faststart "$OUT/$1.mp4"
  ff -i "$OUT/$1.mp4" -frames:v 1 -q:v 3 "$OUT/$1.jpg"
  ff -i "$2-still.jpg" -vf "crop=$4${5:-}" -q:v 3 "$OUT/$1-still.jpg"
}

clips() {
  cut first "$A/player/first" 22 1600:670:0:0 &
  cut chapters "$A/player/chapters" 23 1600:670:0:0 &
  cut chapters-phone "$A/player/chapters" 25 840:620:100:50 &
  wait
  cut make "$A/loops/make" 22 1600:900:0:0 &
  cut skip "$A/loops/skip" 23 1080:608:840:472 ,scale=900:506:flags=lanczos &
  cut said "$A/player/said" 25 1100:618:250:50 &
  cut pause "$A/library/pause" 23 1100:618:0:170 &
  wait
  cut credits "$A/player/skip-credits" 25 900:506:700:80 &
  cut next "$A/player/upnext" 23 900:506:700:394 &
  wait
  local n crop; for n in library:1600:988:0:0 library-phone:1010:900:590:80; do # posters opening, then round again
    crop=${n#*:} n=${n%%:*}
    ff -ss 0.8 -t 6.7 -i "$A/library/posters.mp4" -an -vf "crop=$crop" -c:v libx264 -preset slow -crf 22 -profile:v high -pix_fmt yuv420p -movflags +faststart "$OUT/$n.mp4"
    ff -i "$OUT/$n.mp4" -frames:v 1 -q:v 3 "$OUT/$n.jpg"
    ff -ss 2.2 -i "$OUT/$n.mp4" -frames:v 1 -q:v 3 "$OUT/$n-still.jpg"
  done
}

[ $# -gt 0 ] || { sed -n '2,12p' "$0" | cut -c3-; exit 1; }
for what in "$@"; do "$what"; done
ls -l "$OUT" | awk 'NR > 1 { print $5, $9 }'
