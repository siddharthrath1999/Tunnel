#!/bin/bash
# Makes the README's first moving picture (play.gif, from the real player controls drawn frame by frame:
# TUNNEL_SNAPSHOT_MOTION in SelfTest.swift, over the demo library's art) and the library's tour in What's New
# (library.mp4 and library.jpg, from pictures of it in site/assets/shots), both in site/assets/loops. The README's other
# GIFs, and every other film of the player, come from scripts/make-demos.sh. Uses Homebrew's ffmpeg as a tool; nothing is downloaded.
#
#   scripts/build-app.sh && scripts/make-demo-library.sh && scripts/make-loops.sh [play|library]
#
# While macOS is still asking whether a new build may read the external drive, the app can't open the films there: point
# TUNNEL_APP, TUNNEL_DEMO and TUNNEL_FRAMES at copies on the Mac's own disk.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
APP="${TUNNEL_APP:-$ROOT/build/Tunnel.app}"
DEMO="${TUNNEL_DEMO:-$ROOT/testdata/demo}"
FRAMES="${TUNNEL_FRAMES:-$ROOT/build/loops}"
OUT="$ROOT/site/assets/loops"
LOGS="${TMPDIR:-/tmp}/tunnel-loops"
mkdir -p "$FRAMES" "$OUT" "$LOGS"

FILM="$DEMO/Films/The Last Lighthouse (2025)"
[ -d "$FILM" ] || { echo "Run scripts/make-demo-library.sh first." >&2; exit 1; }
ONLY=" $* "
want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }

shoot() { # shoot <frames folder> <scene> <picture> <film> [still]: the app draws the frames
  local still=()
  if [ $# -ge 5 ]; then still=(--env TUNNEL_MOTION_STILL=1); fi
  open -W -n --env TUNNEL_SELFTEST=qa --env TUNNEL_TEST_VOLUME0=1 --env TUNNEL_SNAPSHOT_MOTION="$1" \
       --env TUNNEL_SNAPSHOT_FRAME="$3" --env TUNNEL_MOTION_SCENE="$2" ${still[@]+"${still[@]}"} \
       --stdout "$LOGS/$2.log" --stderr /dev/null -a "$APP" --args "$4"
  tail -1 "$LOGS/$2.log"
}
gif() { # gif <input> <out> [input options]: 800 wide, 15 a second, with its own palette
  local input="$1" out="$2"; shift 2
  ff "$@" -i "$input" -vf "fps=15,scale=800:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff:max_colors=160[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" "$out"
}

if want play; then # (with the picture still, so the GIF stays small)
  shoot "$FRAMES/play-still" play "$FILM/fanart.jpg" "$FILM/The Last Lighthouse (2025).mkv" still
  gif "$FRAMES/play-still/frame-%04d.jpg" "$OUT/play.gif" -framerate 30
fi

# The library: Home, Films and a show's page, each easing in, with soft dissolves between them.
want library || exit 0
S=site/assets/shots
ff -loop 1 -t 3.2 -i "$S/library-home.jpg" -loop 1 -t 3.2 -i "$S/library-films.jpg" -loop 1 -t 3.2 -i "$S/show-page.jpg" -loop 1 -t 3.2 -i "$S/library-home.jpg" \
   -filter_complex "[0]scale=1180:760,setsar=1,fps=30[a];[1]scale=1180:760,setsar=1,fps=30[b];[2]scale=1180:760,setsar=1,fps=30[c];[3]scale=1180:760,setsar=1,fps=30[d];\
[a][b]xfade=transition=fade:duration=0.6:offset=2.6[ab];[ab][c]xfade=transition=fade:duration=0.6:offset=5.2[abc];[abc][d]xfade=transition=fade:duration=0.6:offset=7.8,format=yuv420p[v]" \
   -map "[v]" -t 8.4 -c:v libx264 -preset slow -crf 20 -movflags +faststart -an "$OUT/library.mp4"
cp "$S/library-home.jpg" "$OUT/library.jpg"
