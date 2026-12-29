#!/usr/bin/env bash
# Makes What's New's film of a TV recording (site/assets/player/tv.mp4, .jpg and -still.jpg): testdata/tv's, as it's
# stored and as Tunnel shows it. Every other film of the player comes from scripts/make-demos.sh. Uses Homebrew's ffmpeg as a tool;
# nothing is downloaded.
#
#   scripts/build-app.sh && scripts/make-tv-clips.sh && scripts/make-player-clips.sh
#
# While macOS is still asking whether a new build may read the external drive, the app can't open the recording there:
# point TUNNEL_APP, TUNNEL_TV and TUNNEL_WORK at copies on the Mac's own disk.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${TUNNEL_APP:-$ROOT/build/Tunnel.app}"
WORK="${TUNNEL_WORK:-$ROOT/build/player-clips}"
OUT="$ROOT/site/assets/player"
TV="${TUNNEL_TV:-$ROOT/testdata/tv/TV 1080i.ts}"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
LOGS="${TMPDIR:-/tmp}/tunnel-player-clips"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
[ -f "$TV" ] || { echo "Run scripts/make-tv-clips.sh first." >&2; exit 1; }
mkdir -p "$WORK" "$OUT" "$LOGS"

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
ls -l "$OUT"/tv*
