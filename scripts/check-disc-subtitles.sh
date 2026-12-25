#!/bin/bash
# Plays the films in testdata/disc-subs (scripts/make-disc-subtitle-clips.sh) in a test copy of
# build/Tunnel.app, four at a time, and checks the subtitles on screen: TUNNEL_PROBE=disc-subtitles
# in app/Sources/Tunnel/App/SelfTest.swift. Under a minute. The screen has to be unlocked.
#   scripts/check-disc-subtitles.sh           all of them
#   scripts/check-disc-subtitles.sh DVD TV    those with DVD or TV in their name
# Pictures of what was on screen go to build/check-disc/pictures.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers.0.CGSSessionScreenIsLocked raw - 2> /dev/null)" == true ]]; then
  echo "The screen is locked: unlock the Mac first."
  exit 2
fi
copy=$(mktemp -d) logs=build/check-disc
trap 'rm -rf "$copy"' EXIT
app=$copy/Tunnel.app
rm -rf build/check-disc
mkdir -p "$logs/pictures"
ditto build/Tunnel.app "$app"
# Its own identity, so it never touches the owner's settings or library.
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.picture" "$app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$app" 2> /dev/null
films=()
for film in testdata/disc-subs/*.{mkv,m2ts,vob,ts,avi,mp4}; do
  wanted=$(( $# == 0 ))
  for word in "$@"; do [[ "$film" == *"$word"* ]] && wanted=1; done
  (( wanted )) && films+=("$film")
done
lane() {
  local i name
  for (( i = $1; i < ${#films[@]}; i += 4 )); do
    name=$(basename "${films[i]}")
    TUNNEL_SELFTEST=qa TUNNEL_PROBE=disc-subtitles TUNNEL_SLOT=$1 TUNNEL_TEST_VOLUME0=1 TUNNEL_PICTURES_DIR="$PWD/$logs/pictures" TUNNEL_TRACE="$PWD/$logs/$name.trace" \
      perl -e 'alarm 60; exec @ARGV' "$app/Contents/MacOS/Tunnel" "${films[i]}" > "$logs/$name.txt" 2>&1 || true
  done
}
for n in 0 1 2 3; do lane $n & done
wait
failed=0
for film in "${films[@]}"; do
  log="$logs/$(basename "$film").txt"
  if grep -q "self-test: all passed" "$log"; then
    echo "PASS  $(basename "$film")  ($(grep -c "self-test PASS" "$log") checks)"
  else
    failed=$((failed + 1))
    echo "FAIL  $(basename "$film")"
    grep -E "self-test FAIL|can't play|Fatal" "$log" | head -12 | cut -c1-220 | sed 's/^/      /' || true
  fi
done
echo "$((${#films[@]} - failed)) of ${#films[@]} passed"
(( failed == 0 ))
