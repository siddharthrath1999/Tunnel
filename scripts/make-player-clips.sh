#!/usr/bin/env bash
# Makes the website's pictures of the player: Tunnel's own controls, drawn by the app itself
# frame by frame (TUNNEL_MOTION_SCENE film, peek and credits in SelfTest.swift) over short
# scenes of Blender Studio's open films. Uses Homebrew's ffmpeg as a tool; nothing is downloaded.
#
#   scripts/build-app.sh && scripts/fetch-open-films.sh && scripts/make-player-clips.sh [name...]
#
# Out, in site/assets/player/: <name>.mp4 (silent H.264, 1600 wide, at the film's 24 frames a
# second), <name>.jpg, a frame of the film alone for its poster, and <name>-still.jpg, a moment
# with the controls up, for people who ask their Mac for less motion:
#   first    Spring from 6:23: the first screen. The controls come up a while, then leave the film be.
#   peek     Charge (in 4K) from 2:40: the pointer runs along the timeline, showing the film's own pictures.
#   upnext   Caminandes 2 from 1:56.75: Up Next comes up as the credits roll and counts its ten seconds.
# and for the stories of What's New (site/whats-new):
#   said     Tears of Steel from 0:22: "What did they say?" goes back ten seconds, with the lines this Mac really
#            hears there (the film has no subtitles, so the app listens as it would for a viewer).
#   speed    Caminandes 3 from 1:12: the row of speeds, and the film running at one and a half.
#   chapters Sprite Fright from 3:20: the pointer along a timeline with chapters (names made up: the film has none).
#   skip-credits  Tears of Steel from 10:34: Skip to Scene, over credits with one more scene after them.
#   tv       testdata/tv's TV recording (scripts/make-tv-clips.sh), as it's stored and as Tunnel shows it.
#
# Each scene is drawn in a window of its film's shape, as Tunnel's player window takes the film's.
# While macOS is still asking whether a new build may read the external drive, the app can't
# open the films there: point TUNNEL_APP, TUNNEL_FILMS and TUNNEL_WORK at copies on the Mac's own
# disk (TUNNEL_FILMS needs both Caminandes episodes, so Up Next knows the next one).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FILMS="${TUNNEL_FILMS:-$ROOT/testdata/open-films}"
APP="${TUNNEL_APP:-$ROOT/build/Tunnel.app}"
WORK="${TUNNEL_WORK:-$ROOT/build/player-clips}"
OUT="$ROOT/site/assets/player"
TV="${TUNNEL_TV:-$ROOT/testdata/tv/TV 1080i.ts}"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
LOGS="${TMPDIR:-/tmp}/tunnel-player-clips"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
[ -f "$FILMS/Spring (2019).mp4" ] || { echo "Run scripts/fetch-open-films.sh first." >&2; exit 1; }
mkdir -p "$WORK" "$OUT" "$LOGS"
ONLY=" $* "
want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }

scene() { # scene <name> <film> <start s> <length s> <scene> <height for 1280 wide> [when the still is, 5 s] [the film's pictures go on from, s] [CRF]
  local name="$1" film="$FILMS/$2.mp4" start="$3" length="$4" kind="$5" height="$6"
  want "$name" || return 0
  local frames="$WORK/$name-film" drawn="$WORK/$name"
  rm -rf "$frames" "$drawn"
  mkdir -p "$frames"
  # The film's own frames, one picture each, for the app to draw its controls over.
  ff -ss "$start" -t "$length" -i "$film" -an -vf "scale=1920:-2:flags=lanczos" -q:v 2 -start_number 0 "$frames/frame-%04d.jpg"
  # (Its last eight seconds from further on, when the scene jumps there.)
  if [ -n "${8:-}" ]; then
    ff -ss "$8" -t 8 -i "$film" -an -vf "scale=1920:-2:flags=lanczos" -q:v 2 -start_number $((length * 24)) "$frames/frame-%04d.jpg"
  fi
  open -W -n --env TUNNEL_SELFTEST=qa --env TUNNEL_TEST_VOLUME0=1 --env TUNNEL_SNAPSHOT_MOTION="$drawn" \
       --env TUNNEL_SNAPSHOT_FRAME="$frames/frame-0000.jpg" --env TUNNEL_MOTION_SCENE="$kind" \
       --env TUNNEL_MOTION_FRAMES="$frames" --env TUNNEL_MOTION_FPS=24 --env TUNNEL_MOTION_START="$start" \
       --env TUNNEL_MOTION_HEIGHT="$height" --stdout "$LOGS/$name.log" --stderr /dev/null -a "$APP" --args "$film"
  grep "^qa:" "$LOGS/$name.log" | tail -3
  local count; count=$(find "$drawn" -name 'frame-*.jpg' | wc -l | tr -d ' ')
  [ "$count" -gt 0 ] || { echo "$name: the app drew nothing (see $LOGS/$name.log)" >&2; exit 1; }
  # A soft loop: the film fades in and out at the ends, where the controls are away.
  local out_at; out_at=$(echo "$count / 24 - 0.5" | bc -l)
  ff -framerate 24 -i "$drawn/frame-%04d.jpg" \
     -vf "scale=1600:-2:flags=lanczos,fade=t=in:st=0:d=0.4,fade=t=out:st=$out_at:d=0.5,format=yuv420p" \
     -c:v libx264 -preset slow -crf "${9:-22}" -profile:v high -movflags +faststart -an "$OUT/$name.mp4"
  ff -i "$frames/frame-0012.jpg" -vf "scale=1600:-2:flags=lanczos" -q:v 3 "$OUT/$name.jpg"
  ff -ss "${7:-5}" -i "$OUT/$name.mp4" -frames:v 1 -q:v 3 "$OUT/$name-still.jpg"
  echo "$name: $count frames, $(( $(stat -f %z "$OUT/$name.mp4") / 1024 )) KB"
}

scene first  "Spring (2019)"                  383    12 film    536   # 2.39 : 1
scene peek   "Charge (2022)"                  160    12 peek    536   # 2.39 : 1, the 4K file
scene upnext "Caminandes S01E02 Gran Dillama" 116.75 13 credits 720   # 16 : 9; the credits roll at 1:59.25
scene said     "Tears of Steel (2012)"          22    15 said     534 6
scene speed    "Caminandes S01E03 Llamigos"     72    15 speed    720 3.7 "" 26
scene chapters "Sprite Fright (2021)"           200   12 chapters 536
scene skip-credits "Tears of Steel (2012)"      634   5  skip-credits 534 3.5 709.9
if want tv; then
  # A TV recording as it's stored, and as Tunnel shows it: a line goes over from one to the other and back. Half
  # speed, close to the picture, so the stripes can be seen.
  rm -rf "$WORK/tv"
  open -W -n --env TUNNEL_SELFTEST=qa --env TUNNEL_TEST_VOLUME0=1 --env TUNNEL_SNAPSHOT_HALVES="$WORK/tv" \
       --stdout "$LOGS/tv.log" --stderr /dev/null -a "$APP" --args "$TV"
  grep "^qa:" "$LOGS/tv.log" | tail -1
  edge="(1280*(0.5-0.42*cos(2*PI*T/6)))"
  ff -framerate 12.5 -i "$WORK/tv/stored-%04d.png" -framerate 25 -i "$WORK/tv/made-%04d.png" -f lavfi -i "color=white:s=3x720:r=25" -t 6 -filter_complex \
     "[0]fps=25,crop=1280:720:0:360,format=gbrp[a];[1]crop=1280:720:0:360,format=gbrp[b];[a][b]blend=all_expr='if(lt(X,$edge),A,B)'[c];\
[c][2]overlay=x='1280*(0.5-0.42*cos(2*PI*t/6))-1':eval=frame,scale=1600:900:flags=lanczos,format=yuv420p" \
     -c:v libx264 -preset slow -crf 20 -profile:v high -movflags +faststart -an "$OUT/tv.mp4"
  ff -ss 1.5 -i "$OUT/tv.mp4" -frames:v 1 -q:v 3 "$OUT/tv.jpg"; cp "$OUT/tv.jpg" "$OUT/tv-still.jpg"
fi
ls -l "$OUT" | tail -n +2
