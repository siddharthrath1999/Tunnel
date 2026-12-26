#!/bin/bash
# Makes the website's pictures of the library, from the real app's own window: stills in
# site/assets/shots (Home, Films, a film's page, a show's page) and What's New's moving ones in
# site/assets/library, over the demo library of made-up films. Names: titles (with Home and a film's
# page), keys (with Films), show, away (a drive that's been unplugged) and updates.
#
#   scripts/build-app.sh && scripts/make-demo-library.sh && scripts/make-library-pictures.sh [name...]
#
# Works on copies of the app and the demo library on the Mac's own disk, muted, under a test
# identity: never the installed Tunnel or its library. Needs an unlocked screen, macOS's leave to
# see it, to run outside a sandbox, and the Mac left alone for the minute it takes (the window has
# to stay in front for its buttons to have their colours). Homebrew's ffmpeg is used as a tool.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
WORK="${TUNNEL_WORK:-${TMPDIR:-/tmp}/tunnel-library-pictures}"
FILMED="$ROOT/build/library-pictures" # the recordings, which are big, and go once the pictures are made
SHOTS="$ROOT/site/assets/shots" CLIPS="$ROOT/site/assets/library"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
ONLY=" $* "
want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }
[ -d testdata/demo/Films ] || { echo "Run scripts/make-demo-library.sh first." >&2; exit 1; }
mkdir -p "$WORK" "$FILMED" "$SHOTS" "$CLIPS"

rm -rf "$WORK/Tunnel.app"
ditto build/Tunnel.app "$WORK/Tunnel.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.picture" "$WORK/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$WORK/Tunnel.app" 2>/dev/null
rsync -a --delete testdata/demo/Films testdata/demo/Shows "$WORK/Demo/"
[ "$WORK/record-window" -nt scripts/record-window.swift ] || xcrun swiftc -O -suppress-warnings scripts/record-window.swift -o "$WORK/record-window"

trap '[ -z "${APP:-}" ] || kill "$APP" 2>/dev/null || true' EXIT

JOBS=()
film() { # film <name> <seconds> <page> <tour>: the window, from the tour's start, in $FILMED/<name>.mov
  for _ in 1 2 3; do
    take "$@"
    grep -q "took the keyboard" "$WORK/$1.log" || return 0
    echo "$1: another window came in front, so it's filmed again" >&2
  done
  echo "$1: leave the Mac alone for a minute, then try again" >&2; exit 1
}

take() {
  local name="$1" seconds="$2" log="$WORK/$1.log"
  env TUNNEL_SELFTEST=library-demo TUNNEL_TEST_VOLUME0=1 TUNNEL_TEST_SPACE="$name" TUNNEL_DEMO="${DEMO:-$WORK/Demo}" TUNNEL_WINDOW="{1180, 760}" \
    TUNNEL_DEMO_PAGE="$3" TUNNEL_DEMO_KEYS="$4" "$WORK/Tunnel.app/Contents/MacOS/Tunnel" > "$log" 2>&1 & APP=$!
  for _ in $(seq 100); do grep -q "tour: ready" "$log" && break; perl -e 'select(undef, undef, undef, 0.1)'; done
  "$WORK/record-window" "$APP" "$((seconds + 5))" "$FILMED/$name-all.mov" > "$WORK/$name-first.txt"
  kill "$APP"; wait "$APP" 2>/dev/null || true; APP=""
  local from first
  from=$(awk '/^tour: from/ {print $3}' "$log"); first=$(awk '/^first/ {print $2}' "$WORK/$name-first.txt")
  [ -n "$from" ] && [ -n "$first" ] || { echo "$name: nothing was recorded (see $log)" >&2; exit 1; }
  from=$(awk -v from="$from" -v first="$first" 'BEGIN { printf "%.3f", (from > first ? from - first : 0) }')
  ff -ss "$from" -t "$seconds" -i "$FILMED/$name-all.mov" -c copy "$FILMED/$name.mov"
}

still() { # still <name> <recording> <when>: a moment of a recording, for site/assets/shots
  ff -ss "$3" -i "$FILMED/$2.mov" -frames:v 1 -vf "scale=1770:-2:flags=lanczos" -q:v 3 "$SHOTS/$1.jpg"
}

clip() { # clip <name> <seconds> <page> <when its still is> <tour> [crop]: a loop that fades at its ends
  want "$1" || return 0
  local name="$1" seconds="$2" crop="${6:+crop=$6,}"
  film "$name" "$seconds" "$3" "$5"
  { # the pictures are put together while the next one is filmed
  ff -i "$FILMED/$name.mov" -vf "fps=30,${crop}scale=1600:-2:flags=lanczos,fade=t=in:d=0.35:color=0x0a0a0c,fade=t=out:st=$((seconds - 1)).65:d=0.35:color=0x0a0a0c,format=yuv420p" \
     -c:v libx264 -preset slow -crf 21 -movflags +faststart -an "$CLIPS/$name.mp4"
  ff -ss 0.6 -i "$CLIPS/$name.mp4" -frames:v 1 -q:v 3 "$CLIPS/$name.jpg"
  ff -ss "$4" -i "$CLIPS/$name.mp4" -frames:v 1 -q:v 3 "$CLIPS/$name-still.jpg"
  } & JOBS+=($!)
}

# Home, a film's own page, down to who's in it, and back.
clip titles 11 home 4.5 "wait:2.3 film:Northbound wait:2.4 scroll:330 wait:3.4 scroll:0 wait:1.6 back wait:2"
want titles && still library-home titles 1 && still film-page titles 4.4
# The arrow keys go from poster to poster, Return opens one, Escape goes back.
clip keys 9 movies 2.4 "wait:0.9 right wait:0.3 right wait:0.25 right wait:0.25 down wait:0.5 left wait:0.6 enter wait:1.2 escape wait:0.8 left wait:2"
want keys && still library-films keys 0.5
want show && film show 1 "show:The Cartographers" "wait:1" && still show-page show 0.5
# Two of the films are on a drive (a disk image, of 2 TB but nearly empty) that's pulled out like a cable: the
# app plugs it in, unplugs it and asks for one of them (TUNNEL_DEMO_AWAY), which takes it a while.
if want away; then
  if [ ! -f "$WORK/Archive.sparseimage" ]; then
    hdiutil create -quiet -size 1863g -type SPARSE -fs APFS -volname "Film Archive" "$WORK/Archive.sparseimage"
    drive=$(hdiutil attach -nobrowse "$WORK/Archive.sparseimage" | awk -F'\t' '/Volumes/ {print $NF}')
    mkdir "$drive/Films" && cp -R "$WORK/Demo/Films/Northbound (2026)" "$WORK/Demo/Films/Paper Moons (2024)" "$drive/Films/"
    hdiutil detach -quiet "$drive"
  fi
  rsync -a --delete --exclude "Northbound (2026)" --exclude "Paper Moons (2024)" "$WORK/Demo/" "$WORK/DemoAway/"
  export TUNNEL_DEMO_AWAY="$WORK/Archive.sparseimage" TUNNEL_DEMO_AWAY_FILM="Northbound" DEMO="$WORK/DemoAway"
  take away 16 home "wait:16" # (its page is a sheet, which has the keyboard)
  unset TUNNEL_DEMO_AWAY TUNNEL_DEMO_AWAY_FILM DEMO
  still drive-away away 15.5
fi
# The line in the sidebar when a new version has arrived, seen from close by.
clip updates 6 home 4 "wait:1.8 news wait:5" "960:618:0:902"
for job in ${JOBS[@]+"${JOBS[@]}"}; do wait "$job"; done
rm -f "${FILMED:?}"/*.mov

ls -l "$SHOTS" "$CLIPS" | awk 'NF > 8 {print $5, $NF}'
