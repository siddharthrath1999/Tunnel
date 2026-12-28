#!/bin/bash
# Checks films at the end of a web link (decision D90), with a pretend web server on this Mac
# (scripts/pretend-web.py) that pauses, fails, breaks off, is slow and lets links run out. In a
# corner of the screen; about a minute and a half.
#   scripts/check-web.sh
# Needs scripts/fetch-open-films.sh, make-library-clips.sh and make-track-clips.sh, an unlocked
# screen, and to run outside a sandbox. Nothing leaves this Mac. TUNNEL_FRESH=1 takes the program just built, and
# TUNNEL_LOOK=<folder> keeps pictures. TUNNEL_WEB_LINK=<link> only plays and jumps in a real film
# for a few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/check-app
work=$(cd "$(mktemp -d)" && pwd -P) log=$PWD/build/check-app/web port=11960 server=
clean() { [[ -z "$server" ]] || kill "$server" 2> /dev/null || true; rm -rf "$work"; }
trap clean EXIT
mkdir -p "$work/served" "$work/a"
cp "testdata/open-films/Tears of Steel (2012).mp4" "testdata/library/Films/Saltwater (2019).mkv" \
  "testdata/choices/Another Film (2021).mkv" "testdata/choices/Foreign Lines (2022).mkv" "$work/served/"
python3 scripts/pretend-web.py "$work/served" "$port" > /dev/null & server=$!
disown
ditto build/Tunnel.app "$work/a/Tunnel.app"
[[ -z "${TUNNEL_FRESH:-}" ]] || cp app/.build/release/Tunnel "$work/a/Tunnel.app/Contents/MacOS/Tunnel" # (just built, not yet packed)
[[ -z "${TUNNEL_FRESH:-}" ]] || cp app/Info.plist "$work/a/Tunnel.app/Contents/Info.plist"
ln -s "$PWD/testdata" "$work/testdata"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check5" "$work/a/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$work/a/Tunnel.app" 2> /dev/null
code=0
TUNNEL_WEB="http://127.0.0.1:$port" TUNNEL_TEST_SPACE=web TUNNEL_SELFTEST=library TUNNEL_PROBE=web TUNNEL_TRACE=$log.trace TUNNEL_SLOT=${TUNNEL_SLOT:-1} \
  perl -e 'alarm 180; exec @ARGV' "$work/a/Tunnel.app/Contents/MacOS/Tunnel" > "$log.txt" 2>&1 || code=$?
passed=$(grep -c 'self-test PASS' "$log.txt" || true) failed=$(grep -c 'self-test FAIL' "$log.txt" || true)
if (( code == 0 && failed == 0 && passed > 0 )); then printf 'PASS  %-34s %s checks\n' web "$passed"; else
  printf 'FAIL  %-34s %s passed, %s failed, ended with %s\n' web "$passed" "$failed" "$code"
  grep -E 'FAIL|Fatal|crash' "$log.txt" | head -12 | cut -c1-260 | sed 's/^/      /' || true
  exit 1
fi
