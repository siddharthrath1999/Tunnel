#!/bin/bash
# Checks how TV recordings and DVDs come out (testdata/tv, made by scripts/make-tv-clips.sh), in a
# test copy of build/Tunnel.app: every picture is compared with the original the recording was made
# from (TUNNEL_PROBE=halves), then 100 jumps and steps in each, on screen (TUNNEL_PROBE=steps).
# About a minute. The steps need an unlocked screen; their windows are all but invisible.
#   scripts/check-tv.sh             all of it
#   scripts/check-tv.sh halves      only the comparison (or: steps)
#   TUNNEL_FEED=callbacks ...       through macOS 26's way of feeding Apple's renderers
set -euo pipefail
cd "$(dirname "$0")/.."
copy=$(mktemp -d) logs=build/check-tv
trap 'rm -rf "$copy"' EXIT
app=$copy/Tunnel.app
rm -rf build/check-tv
mkdir -p "$logs"
ditto build/Tunnel.app "$app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.picture" "$app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$app" 2> /dev/null

films=("TV 1080i.ts|original 50p.mkv" "TV 1080i lower first.mkv|original 50p.mkv" "DVD 576i.vob|original 50p DVD.mkv"
       "DVD film 480i.vob|original film.mkv" "TV film 1080i.ts|original film 25p.mkv")
# `run PROBE N`: one film, in its own corner of the screen.
run() {
  local film="${films[$2]%|*}" original="${films[$2]#*|}"
  TUNNEL_SELFTEST=qa TUNNEL_PROBE=$1 TUNNEL_SLOT=$(($2 % 4)) TUNNEL_TEST_VOLUME0=1 TUNNEL_ORIGINAL="testdata/tv/$original" \
    perl -e 'alarm 150; exec @ARGV' "$app/Contents/MacOS/Tunnel" "testdata/tv/$film" > "$logs/$1 $film.txt" 2>&1 || true
}
failed=0
for probe in halves steps; do
  if (( $# )) && [[ "$1" != "$probe" ]]; then continue; fi
  numbers=(0 1 2 3 4)
  # (A film spread over TV's halves shows one picture for two or three of them: no telling steps apart.)
  if [[ "$probe" == steps ]]; then numbers=(0 1 2); fi
  for n in "${numbers[@]}"; do run $probe $n & done
  wait
  for n in "${numbers[@]}"; do
    log="$logs/$probe ${films[$n]%|*}.txt"
    if grep -q "self-test: all passed" "$log"; then echo "PASS  $probe: ${films[$n]%|*}"; else failed=$((failed + 1)); echo "FAIL  $probe: ${films[$n]%|*}"; fi
    grep -E "^self-test (PASS|FAIL)|Fatal|problem" "$log" | cut -c1-300 | sed 's/^/      /' || true
  done
done
(( failed == 0 ))
