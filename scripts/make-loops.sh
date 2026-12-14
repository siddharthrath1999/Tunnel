#!/bin/bash
# Makes the short looping videos of Tunnel for the website, the README and Notion, from the
# real player controls drawn frame by frame (TUNNEL_SNAPSHOT_MOTION in SelfTest.swift) over the
# demo library's art (scripts/make-demo-library.sh), plus a tour of the library window from
# pictures of it in site/assets/shots. Uses Homebrew's ffmpeg as a tool; nothing is downloaded.
#
#   scripts/build-app.sh && scripts/make-demo-library.sh && scripts/make-loops.sh [scene...]
#
# Scenes: play, skip, upnext, library, sync and make (all of them, unless some are named).
# Out: site/assets/loops/<name>.mp4 (1920 x 1080, for the website), <name>.jpg (its first
# frame) and <name>.gif (800 wide, for GitHub and Notion). The website's pictures of the player
# over real films come from scripts/make-player-clips.sh.
#
# While macOS is still asking whether a new build may read the external drive, the app
# can't open the films there: point TUNNEL_APP, TUNNEL_DEMO and TUNNEL_FRAMES at copies on
# the Mac's own disk.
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
SHOW="$DEMO/Shows/The Cartographers"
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

for scene in play skip upnext; do
  want $scene || continue
  case $scene in play) picture="$FILM/fanart.jpg"; film="$FILM/The Last Lighthouse (2025).mkv" ;;
                 *) picture="$SHOW/fanart.jpg"; film="$SHOW/Season 1/The Cartographers S01E02.mkv" ;; esac
  # For the website: the picture drifts slowly under the controls.
  shoot "$FRAMES/$scene" "$scene" "$picture" "$film"
  ff -framerate 30 -i "$FRAMES/$scene/frame-%04d.jpg" -c:v libx264 -preset slow -crf 21 -pix_fmt yuv420p -movflags +faststart -an "$OUT/$scene.mp4"
  cp "$FRAMES/$scene/frame-0000.jpg" "$OUT/$scene.jpg"
  # A moment with the controls up, for people who ask their Mac for less motion.
  case $scene in skip) at=2 ;; *) at=3 ;; esac
  ff -ss $at -i "$OUT/$scene.mp4" -frames:v 1 -vf "scale=1600:-2:flags=lanczos" -q:v 3 "$OUT/$scene-still.jpg"
  # For GitHub and Notion: the same, with the picture still, so the GIF stays small.
  shoot "$FRAMES/$scene-still" "$scene" "$picture" "$film" still
  gif "$FRAMES/$scene-still/frame-%04d.jpg" "$OUT/$scene.gif" -framerate 30
done

# The subtitle superpowers: Sync to the Speech on Midnight Ferry, whose subtitle file runs early,
# and Make Subtitles in English on Signal Fires, whose only subtitles are Spanish: Tunnel translates them.
for scene in sync make; do
  want $scene || continue
  case $scene in sync) name="Midnight Ferry (2026)" ;; make) name="Signal Fires (2022)" ;; esac
  # For the website: the picture drifts slowly under the controls.
  rm -rf "$FRAMES/$scene" "$FRAMES/$scene-still"
  shoot "$FRAMES/$scene" "$scene" "$DEMO/Films/$name/fanart.jpg" "$DEMO/Films/$name/$name.mkv"
  ff -framerate 30 -i "$FRAMES/$scene/frame-%04d.jpg" -vf "scale=1600:-2:flags=lanczos,format=yuv420p" -c:v libx264 -preset slow -crf 22 -movflags +faststart -an "$OUT/$scene.mp4"
  cp "$FRAMES/$scene/frame-0000.jpg" "$OUT/$scene.jpg"
  ff -ss 7.2 -i "$OUT/$scene.mp4" -frames:v 1 -q:v 3 "$OUT/$scene-still.jpg"
  # For GitHub and Notion: the same, with the picture still, so the GIF stays small.
  shoot "$FRAMES/$scene-still" "$scene" "$DEMO/Films/$name/fanart.jpg" "$DEMO/Films/$name/$name.mkv" still
  gif "$FRAMES/$scene-still/frame-%04d.jpg" "$OUT/$scene.gif" -framerate 30
done

# The library: Home, Films and a show's page, each easing in, with soft dissolves between them.
want library || { ls -l "$OUT" | tail -n +2; exit 0; }
S=site/assets/shots
ff -loop 1 -t 3.2 -i "$S/library-home.jpg" -loop 1 -t 3.2 -i "$S/library-films.jpg" -loop 1 -t 3.2 -i "$S/show-page.jpg" -loop 1 -t 3.2 -i "$S/library-home.jpg" \
   -filter_complex "[0]scale=1180:760,setsar=1,fps=30[a];[1]scale=1180:760,setsar=1,fps=30[b];[2]scale=1180:760,setsar=1,fps=30[c];[3]scale=1180:760,setsar=1,fps=30[d];\
[a][b]xfade=transition=fade:duration=0.6:offset=2.6[ab];[ab][c]xfade=transition=fade:duration=0.6:offset=5.2[abc];[abc][d]xfade=transition=fade:duration=0.6:offset=7.8,format=yuv420p[v]" \
   -map "[v]" -t 8.4 -c:v libx264 -preset slow -crf 20 -movflags +faststart -an "$OUT/library.mp4"
cp "$S/library-home.jpg" "$OUT/library.jpg"
gif "$OUT/library.mp4" "$OUT/library.gif"

for f in "$OUT"/*; do printf "%-14s %6s KB\n" "$(basename "$f")" "$(( $(stat -f%z "$f") / 1024 ))"; done
