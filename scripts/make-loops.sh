#!/bin/bash
# Makes the library's tour in What's New's oldest story (site/assets/loops/library.mp4 and library.jpg) from pictures of it
# in site/assets/shots. The README's moving pictures, and every other film, come from scripts/make-demos.sh. Uses Homebrew's
# ffmpeg as a tool; nothing is downloaded.
#
#   scripts/make-loops.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ff() { "${FFMPEG:-/opt/homebrew/bin/ffmpeg}" -nostdin -hide_banner -loglevel error -y "$@"; }
OUT=site/assets/loops

# The library: Home, Films and a show's page, each easing in, with soft dissolves between them.
S=site/assets/shots
ff -loop 1 -t 3.2 -i "$S/library-home.jpg" -loop 1 -t 3.2 -i "$S/library-films.jpg" -loop 1 -t 3.2 -i "$S/show-page.jpg" -loop 1 -t 3.2 -i "$S/library-home.jpg" \
   -filter_complex "[0]scale=1180:760,setsar=1,fps=30[a];[1]scale=1180:760,setsar=1,fps=30[b];[2]scale=1180:760,setsar=1,fps=30[c];[3]scale=1180:760,setsar=1,fps=30[d];\
[a][b]xfade=transition=fade:duration=0.6:offset=2.6[ab];[ab][c]xfade=transition=fade:duration=0.6:offset=5.2[abc];[abc][d]xfade=transition=fade:duration=0.6:offset=7.8,format=yuv420p[v]" \
   -map "[v]" -t 8.4 -c:v libx264 -preset slow -crf 20 -movflags +faststart -an "$OUT/library.mp4"
cp "$S/library-home.jpg" "$OUT/library.jpg"
