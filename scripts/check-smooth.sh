#!/bin/bash
# Whether films really play smoothly: plays testdata/smooth (scripts/make-smooth-clips.sh) in a test
# copy of build/Tunnel.app, one at a time and silent, and counts from outside, on the screen, the
# pictures that never showed: in full screen, straight on and after a jump. Apple's own counters
# don't notice those (D80). Run it before every release. About three minutes; the screen has to be unlocked and
# the Mac left alone. The terminal needs macOS's leave to see the screen and press keys.
#   scripts/check-smooth.sh              all of them
#   scripts/check-smooth.sh HEVC AV1     those with HEVC or AV1 in their name
#   TUNNEL_VLC=<VLC.app> ...             each in a copy of VLC too, to compare
#   TUNNEL_APP=<Tunnel.app> ...          another version of Tunnel
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers.0.CGSSessionScreenIsLocked raw - 2> /dev/null)" == true ]]; then
  echo "The screen is locked: unlock the Mac first."
  exit 2
fi
films=()
for film in testdata/smooth/*" - "*; do
  [[ -e "$film" ]] || { echo "Run scripts/make-smooth-clips.sh first."; exit 2; }
  wanted=$((! $#))
  for word in "$@"; do [[ "$film" == *"$word"* ]] && wanted=1; done
  (( wanted )) && films+=("$film")
done
(( ${#films[@]} )) || { echo "No film has that in its name."; exit 2; }
# The copy and the films are on the startup disk, so that a slow drive isn't taken for a slow player.
copy=$(mktemp -d) player=
trap '[[ -z "$player" ]] || kill -9 "$player" 2> /dev/null || true; rm -rf "$copy"' EXIT
ditto "${TUNNEL_APP:-build/Tunnel.app}" "$copy/Tunnel.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.picture" "$copy/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$copy/Tunnel.app" 2> /dev/null
mkdir "$copy/tool" "$copy/films"
cp scripts/measure-smooth.swift "$copy/tool/main.swift"
xcrun swiftc -O -suppress-warnings "$copy/tool/main.swift" -o "$copy/measure"

# How much of one processor core the rest of the Mac takes, and who takes most of it.
elsewhere() {
  top -l 2 -s 1 -n 15 -stats cpu,command | awk '/^%CPU/ {n++; next}
    n == 2 && $1 > 0 && !/WindowServer|Tunnel|VLC|top|measure|replayd|coreaudiod|kernel_task|VTDecoder/ {sum += $1; if (!who) who = $2 " " $3}
    END {printf "%d %s\n", sum, who}'
}
calm() { # waits for it, for so many seconds at most
  local until=$((SECONDS + $1)) busy who
  while read -r busy who < <(elsewhere); (( busy >= 60 )); do
    (( SECONDS < until )) || { echo "      (the Mac is busy: $who, $busy%)"; return 0; }
  done
}
play() { # tunnel or vlc, film
  local code=0
  if [[ $1 == vlc ]]; then
    "$TUNNEL_VLC/Contents/MacOS/VLC" --no-macosx-recentitems --macosx-continue-playback 2 --no-video-title-show \
      --no-metadata-network-access --gain 0 --short-jump-size 10 --fullscreen "$2" > /dev/null 2>&1 &
  else
    TUNNEL_SELFTEST=qa TUNNEL_PROBE=watch TUNNEL_TEST_VOLUME0=1 "$copy/Tunnel.app/Contents/MacOS/Tunnel" "$2" > "$copy/log" 2>&1 &
  fi
  player=$!
  "$copy/measure" "$player" "$1" || code=$?
  kill "$player" 2> /dev/null || true
  for _ in {1..20}; do kill -0 "$player" 2> /dev/null || break; perl -e 'select undef, undef, undef, 0.1'; done
  kill -9 "$player" 2> /dev/null || true
  wait "$player" 2> /dev/null || true
  player=
  return $code
}

failed=0
calm 30
for film in "${films[@]}"; do
  name=$(basename "$film")
  cp "$film" "$copy/films/"
  if result=$(play tunnel "$copy/films/$name"); then
    printf 'PASS  %-28s %s\n' "$name" "$result"
  else
    # Another app may have been at work just then: it's forgiven if the next two turns are smooth.
    # (Not one: 1.4.1 left pictures out in one turn, and none in the next.)
    first=$result
    calm 30
    if result=$(play tunnel "$copy/films/$name") && result=$(play tunnel "$copy/films/$name"); then
      printf 'PASS  %-28s %s\n      (the first time: %s)\n' "$name" "$result" "$first"
    else
      failed=$((failed + 1))
      printf 'FAIL  %-28s %s\n      (the first time: %s)\n' "$name" "$result" "$first"
    fi
  fi
  [[ -z "${TUNNEL_VLC:-}" ]] || printf '      %-28s %s\n' VLC "$(play vlc "$copy/films/$name" || true)"
  rm "$copy/films/$name"
done
echo "$((${#films[@]} - failed)) of ${#films[@]} smooth"
(( failed == 0 ))
