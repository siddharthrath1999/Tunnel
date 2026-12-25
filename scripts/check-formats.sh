#!/bin/bash
# Plays every film in testdata/formats (scripts/make-format-clips.sh) in a test copy of
# build/Tunnel.app, four at a time, and checks the picture on screen, after jumps and frame by
# frame: TUNNEL_PROBE=picture in app/Sources/Tunnel/App/SelfTest.swift. About two minutes. The
# screen has to be unlocked; the test windows are all but invisible, and don't take the focus.
#   scripts/check-formats.sh            all of them
#   scripts/check-formats.sh TS AVI     those with TS or AVI in their name
#   TUNNEL_FEED=callbacks ...           through macOS 26's way of feeding Apple's renderers
set -euo pipefail
cd "$(dirname "$0")/.."
# On a locked Mac nothing hovers or shows, and once it sleeps, a test's clicks and its clock bunch up.
if [[ "$(ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers.0.CGSSessionScreenIsLocked raw - 2> /dev/null)" == true ]]; then
  echo "The screen is locked: unlock the Mac first."
  exit 2
fi
# The copy runs from the startup disk: on a disk that's being backed up, macOS can take a
# running app for the backup's own copy of it, and not find its frameworks.
copy=$(mktemp -d) logs=build/check
trap 'rm -rf "$copy"' EXIT
app=$copy/Tunnel.app
rm -rf build/check
mkdir -p "$logs"
ditto build/Tunnel.app "$app"
# Its own identity, so it never touches the owner's settings or library.
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.picture" "$app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$app" 2> /dev/null

films=()
for film in testdata/formats/*.*; do
  [[ "$film" == *.srt ]] && continue
  if (( $# )); then
    wanted=0
    for word in "$@"; do [[ "$film" == *"$word"* ]] && wanted=1; done
    (( wanted )) || continue
  fi
  films+=("$film")
done
# Four lanes, each with its own corner of the screen.
lane() {
  local i
  for (( i = $1; i < ${#films[@]}; i += 4 )); do
    # It quits by itself; one that doesn't within 60 s is stopped, and fails.
    TUNNEL_SELFTEST=qa TUNNEL_PROBE=picture TUNNEL_SLOT=$1 TUNNEL_TEST_VOLUME0=1 perl -e 'alarm 60; exec @ARGV' \
      "$app/Contents/MacOS/Tunnel" "${films[i]}" > "$logs/$(basename "${films[i]}").txt" 2>&1 || true
    grep -q "this window can't be seen" "$logs/$(basename "${films[i]}").txt" && touch "$logs/unseen"
    [[ ! -e "$logs/unseen" ]] || return 0
  done
}
for n in 0 1 2 3; do lane $n & done
wait
if [[ -e "$logs/unseen" ]]; then
  echo "The test windows can't be seen (is something in full screen?), so macOS doesn't draw them. Nothing was checked."
  exit 2
fi

failed=0
for film in "${films[@]}"; do
  log="$logs/$(basename "$film").txt"
  if grep -q "self-test: all passed" "$log"; then
    echo "PASS  $(basename "$film")$(grep -q "the viewer is told" "$log" && echo "  (says its picture can't play)" || true)"
  else
    failed=$((failed + 1))
    echo "FAIL  $(basename "$film")"
    grep -E "self-test FAIL|can't play|^picture:|Fatal|problem|decode" "$log" | head -14 | cut -c1-260 | sed 's/^/      /' || true
  fi
done
echo "$((${#films[@]} - failed)) of ${#films[@]} passed"
(( failed == 0 ))
