#!/usr/bin/env bash
# Makes the website's demos: the app's own pictures (scripts/draw-demo-frames.sh, and films of its window in
# site/assets/library) with a camera that moves closer to what matters, a pointer that glides there and clicks, and
# the rest a little darker (scripts/demo-camera.swift). Nothing of Tunnel is drawn here, only shown.
#
#   scripts/draw-demo-frames.sh && scripts/make-demos.sh [name...]     (all of them take about five minutes)
#   scripts/make-library-pictures.sh guides && scripts/make-demos.sh guides      only the guides' (recorded off the window)
#   scripts/make-library-pictures.sh famous && scripts/make-demos.sh famous      those with real films' posters (site-films, not in git)
#   scripts/make-demos.sh readme                                                 the README's, out of the website's (docs/images)
#
# Out: site/assets/home/<name>.mp4 (What's New shows them too), site/assets/player/<name>.mp4 for What's New alone and
# site/assets/guides/<name>.mp4 (silent H.264), with <name>.jpg (its first picture, for those that go round) and
# <name>-still.jpg, the picture that says the most, for people who ask for less motion and as the picture of an evening's
# moments. Places are points of the player's window, which is 1280 wide, and times seconds; see demo-camera.swift for what
# each line means.
set -euo pipefail
cd "$(dirname "$0")/.."
FRAMES="$PWD/build/demos" HOMEPAGE=site/assets/home TOOL=build/demos/demo-camera
ff() { /opt/homebrew/bin/ffmpeg -nostdin -hide_banner -loglevel error -y "$@"; }
ONLY=" $* "; want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }
[ "$TOOL" -nt scripts/demo-camera.swift ] || xcrun swiftc -O -suppress-warnings scripts/demo-camera.swift -o "$TOOL"
JSON="$(mktemp -d)"; trap 'rm -rf "${JSON:?}"' EXIT

# demo <out, without .mp4> <width> <height> <quality> <when its picture is, s, or none> <when its still is, s> <round: melt the end into the
# beginning, yes or no> <JSON> [a film to take the pictures from, and its size]
demo() {
  local out="$1" w="$2" h="$3" crf="$4" picture="$5" still="$6" round="$7" json="$8" film="${9:-}" name; name="$(echo "$1" | tr / -)"
  json="${json//@\//$FRAMES/}" # (@/ is where the frames are)
  echo "$json" > "$JSON/$name.json"
  local fps length; fps=$(sed -n 's/.*"fps": *\([0-9.]*\).*/\1/p' <<< "$json" | head -1); length=$(sed -n 's/.*"length": *\([0-9.]*\).*/\1/p' <<< "$json" | head -1)
  local filter="[0]null[v]"
  if [ "$round" = yes ]; then
    filter="[0]split[a][b];[a]trim=0.6,setpts=PTS-STARTPTS[film];[b]trim=0:0.6,setpts=PTS-STARTPTS[start];[film][start]xfade=duration=0.6:offset=$(echo "$length - 1.2" | bc)[v]"
  fi
  # (The colours are said outright, so a film and its picture look the same in every browser.)
  local colours="scale=out_color_matrix=bt709:out_range=tv,format=yuv420p"
  # (A film longer than its demo is left before its end: that's no fault.)
  { if [ -n "$film" ]; then ff -i "$film" -vf "fps=$fps,scale=in_color_matrix=${10:-bt709},format=rgba" -f rawvideo - 2>/dev/null || true; fi; } \
    | "$TOOL" "$JSON/$name.json" "$w" "$h" \
    | ff -f rawvideo -pix_fmt rgba -s "${w}x$h" -r "$fps" -i - -filter_complex "$filter;[v]$colours[o]" -map "[o]" -c:v libx264 -preset veryslow -crf "$crf" -aq-mode 3 -profile:v high \
      -colorspace bt709 -color_primaries bt709 -color_trc iec61966-2-1 -movflags +faststart "$out.mp4"
  [ "$picture" = none ] || ff -ss "$picture" -i "$out.mp4" -frames:v 1 -vf scale=in_color_matrix=bt709:in_range=tv:out_color_matrix=bt601:out_range=pc,format=yuvj420p -q:v 3 "$out.jpg"
  ff -ss "$still" -i "$out.mp4" -frames:v 1 -vf scale=in_color_matrix=bt709:in_range=tv:out_color_matrix=bt601:out_range=pc,format=yuvj420p -q:v 3 "$out-still.jpg"
  printf '%-24s %5s KB\n' "$out" "$(($(stat -f %z "$out.mp4") / 1024))"
}

# steps <name> <s>...: pictures for a guide's steps, <name>-1.jpg on, out of its film (in site/assets/guides)
steps() {
  local out="site/assets/guides/$1" i=0 at; shift
  for at in "$@"; do i=$((i + 1))
    ff -ss "$at" -i "$out.mp4" -frames:v 1 -vf scale=1200:-2:flags=lanczos:in_color_matrix=bt709:in_range=tv:out_color_matrix=bt601:out_range=pc,format=yuvj420p -q:v 3 "$out-$i.jpg"
  done
}

# GitHub shows films in a README only as moving pictures: smaller, fifteen pictures a second, as WebP, which is a fraction of
# a GIF and has all the colours. From the films in git alone: no studio's poster goes to GitHub (D134).
moving() { # moving <name> <film, in site/assets> <width> <quality>
  local frames; frames="$(mktemp -d "${TMPDIR:-/tmp}/tunnel-moving.XXXXXX")"
  ff -i "site/assets/$2.mp4" -an -vf "fps=15,scale=$3:-2:flags=lanczos" "$frames/%04d.png"
  (cd "$frames" && "${IMG2WEBP:-/opt/homebrew/bin/img2webp}" -loop 0 -lossy -q "$4" -m 4 -d 66 ./*.png -o moving.webp > /dev/null)
  mv "$frames/moving.webp" "docs/images/$1.webp"; rm -r "$frames"
  printf '%-24s %5s KB\n' "docs/images/$1.webp" "$(($(stat -f %z "docs/images/$1.webp") / 1024))"
}
if [ "$ONLY" = " readme " ]; then
  moving play home/first 1200 50 & moving library player/library-home 1100 52 & moving skip home/skip 720 55 & moving next home/next 720 55 & moving make home/make 720 55 & moving sound player/sound 720 55 & wait
  exit 0
fi

source scripts/demos.sh
mkdir -p site/assets/guides
[ "$ONLY" != " guides " ] || ONLY=" $GUIDES "
[ "$ONLY" != " famous " ] || ONLY=" $FAMOUS "
[ "$ONLY" != "  " ] || FAMOUS="" # (they need recordings of their own, and are made only when asked for)
mkdir -p site-films/assets/{home,player,shots}
for name in $DEMOS $GUIDES $FAMOUS; do
  want "$name" || continue
  "$name" &
  while [ "$(jobs -rp | wc -l)" -ge 4 ]; do perl -e 'select(undef, undef, undef, 0.2)'; done
done
wait
