#!/usr/bin/env bash
# Has the app draw the frames of its demos (its own controls over a film), twice as sharp as a point and without a
# pointer, into build/demos/<name>/frame-0000.jpg on: scripts/make-demos.sh moves closer to them and adds a pointer.
#
#   scripts/build-app.sh && scripts/draw-demo-frames.sh [name...]      (all of them take about a minute and a half)
#
# Needs scripts/fetch-open-films.sh and scripts/make-demo-library.sh. Four at a time, each in a copy of the app under a
# test name with an all but invisible window in a corner of the screen, so the Mac stays free to use. The scenes are in
# SelfTest.swift (motion); the made-up ones run at 30 pictures a second, those over a real film at the film's own 24.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD" OUT="$PWD/build/demos" FILMS="$PWD/testdata/open-films" DEMO="$PWD/testdata/demo"
WORK="$(mktemp -d)"; trap 'rm -rf "${WORK:?}"' EXIT
ff() { /opt/homebrew/bin/ffmpeg -nostdin -hide_banner -loglevel error -y "$@"; }
ONLY=" $* "; want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }
mkdir -p "$OUT"
ditto "${TUNNEL_APP:-build/Tunnel.app}" "$WORK/Tunnel.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.demo" "$WORK/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$WORK/Tunnel.app" 2>/dev/null

slot=0
app() { # app <name> <scene> <picture> <film> [more settings...]
  local name="$1" scene="$2" picture="$3" film="$4"; shift 4
  rm -rf "${OUT:?}/$name"
  env TUNNEL_SELFTEST=qa TUNNEL_TEST_VOLUME0=1 TUNNEL_SLOT=$slot TUNNEL_TEST_SPACE="demo-$name" TUNNEL_SNAPSHOT_MOTION="$OUT/$name" \
    TUNNEL_SNAPSHOT_FRAME="$picture" TUNNEL_MOTION_SCENE="$scene" TUNNEL_MOTION_SCALE=2 TUNNEL_MOTION_POINTER=none "$@" \
    "$WORK/Tunnel.app/Contents/MacOS/Tunnel" "$film" > "$WORK/$name.log" 2>&1
  echo "$name: $(grep '^qa: drew' "$WORK/$name.log" || tail -2 "$WORK/$name.log")"
}
real() { # real <name> <film> <from, s> <length, s> <scene> <height for 1280 wide> [its pictures go on from, s]
  local name="$1" film="$FILMS/$2.mp4" from="$3" length="$4" frames="$OUT/$1-film"
  rm -rf "${frames:?}"; mkdir -p "$frames"
  ff -ss "$from" -t "$length" -i "$film" -an -vf scale=1920:-2:flags=lanczos -q:v 2 -start_number 0 "$frames/frame-%04d.jpg"
  [ -z "${7:-}" ] || ff -ss "$7" -t 8 -i "$film" -an -vf scale=1920:-2:flags=lanczos -q:v 2 -start_number $((length * 24)) "$frames/frame-%04d.jpg"
  app "$name" "$5" "$frames/frame-0000.jpg" "$film" TUNNEL_MOTION_FRAMES="$frames" TUNNEL_MOTION_FPS=24 TUNNEL_MOTION_START="$from" TUNNEL_MOTION_HEIGHT="$6"
}
# A copy of a film whose sound says what language it's in, as most films' does.
spoken() { ff -i "$1" -map 0 -c copy -metadata:s:a:0 language="$2" "$WORK/$(basename "$1")"; echo "$WORK/$(basename "$1")"; }
DINER="$DEMO/Films/Golden Hour Diner (2023)" MOONS="$DEMO/Films/Paper Moons (2024)"
SHOW="$DEMO/Shows/The Cartographers" FIRES="$DEMO/Films/Signal Fires (2022)" FERRY="$DEMO/Films/Midnight Ferry (2026)"
draw() {
  case $1 in
    skip) # Past the intro the episode shows another scene: the coast at night, the other way round.
      local episode="$SHOW/Season 1/The Cartographers S01E02.mkv" i
      ff -i "$DEMO/art/The Last Lighthouse (2025)-fanart.jpg" -vf hflip -q:v 2 "$WORK/episode.jpg"
      app skip skip "$SHOW/fanart.jpg" "$episode"; app skip-after skip "$WORK/episode.jpg" "$episode"
      for i in $(seq -f %04.0f 83 209); do mv "$OUT/skip-after/frame-$i.jpg" "$OUT/skip/frame-$i.jpg"; done; rm -rf "${OUT:?}/skip-after" ;;
    make) app make make "$FIRES/fanart.jpg" "$(spoken "$FIRES/Signal Fires (2022).mkv" spa)" ;;
    sync) app sync sync "$FERRY/fanart.jpg" "$(spoken "$FERRY/Midnight Ferry (2026).mkv" eng)" ;;
    sound) app sound sound "$DINER/fanart.jpg" "$(spoken "$DINER/Golden Hour Diner (2023).mkv" eng)" ;;
    lips) app lips lips "$MOONS/fanart.jpg" "$(spoken "$MOONS/Paper Moons (2024).mkv" eng)" ;;
    first) real first "Spring (2019)" 383 12 film 536 ;;
    chapters) real chapters "Sprite Fright (2021)" 200 12 chapters 536 ;;
    said) real said "Tears of Steel (2012)" 22 15 said 534 ;;
    credits) real credits "Tears of Steel (2012)" 634 5 skip-credits 534 709.9 ;;
    next) real next "Caminandes S01E02 Gran Dillama" 116.75 13 credits 720 ;;
    speed) real speed "Caminandes S01E03 Llamigos" 72 15 speed 720 ;;
  esac
}
for name in chapters first said make credits next speed skip sync sound lips; do
  want "$name" || continue
  draw "$name" &
  slot=$(((slot + 1) % 4))
  while [ "$(jobs -rp | wc -l)" -ge 4 ]; do perl -e 'select(undef, undef, undef, 0.2)'; done
done
wait
for folder in "$OUT"/*; do [[ "$folder" == *-film ]] || echo "$(basename "$folder") $(find "$folder" -name 'frame-*.jpg' | wc -l | tr -d ' ')"; done
