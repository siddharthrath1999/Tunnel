#!/bin/bash
# Checks films and library folders on a network drive (decision D69), with a pretend one
# (scripts/pretend-nas.py) that pauses, fails, goes away and is too slow: about a minute and a
# half. All at the same time, each on a drive of its own:
#   network             a film, on macOS 27's way of feeding (on macOS 26, the older one)
#   network-callbacks   the same on macOS 26's way
#   network-library     a library folder
#   scripts/check-network.sh [network|network-callbacks|network-library]
# Needs scripts/fetch-open-films.sh and scripts/make-library-clips.sh, an unlocked screen, and to
# run outside a sandbox. Nothing leaves this Mac, and no password is asked for.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d) servers=() film="Tears of Steel (2012).mp4"
clean() {
  for part in "$work"/*/; do umount -f "$part/mount" 2> /dev/null || true; done
  kill ${servers[@]+"${servers[@]}"} 2> /dev/null || true
  rm -rf "$work"
}
trap clean EXIT
mkdir -p build/check-app
# Each has a number (for its port, corner and settings) and a drive's name, so that no drive has
# another's address.
prepare() { # name, number, the drive's name
  local at=$work/$1 port=$((11920 + $2 * 2)) try
  mkdir -p "$at/served" "$at/mount" "$at/a"
  cp "testdata/open-films/$film" "$at/served/"
  [[ $1 != network-library ]] || cp "testdata/library/Films/Saltwater (2019).mkv" "$at/Late Arrival (2021).mkv" # (put on the drive later, as if by another computer)
  python3 scripts/pretend-nas.py "$at/served" "$port" > /dev/null & servers+=($!)
  disown
  ditto build/Tunnel.app "$at/a/Tunnel.app"
  if [[ -n "${TUNNEL_FRESH:-}" ]]; then # (the program just built, not yet packed)
    cp app/.build/release/Tunnel "$at/a/Tunnel.app/Contents/MacOS/Tunnel"
    cp app/Info.plist "$at/a/Tunnel.app/Contents/Info.plist"
  fi
  ln -s "$PWD/testdata" "$at/testdata"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check$2" "$at/a/Tunnel.app/Contents/Info.plist"
  codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$at/a/Tunnel.app" 2> /dev/null
  # (acregmin=0: macOS asks the drive before every opening. Otherwise it may open a film the library
  # has just read from memory, and a drive that's asleep isn't noticed.)
  for try in 1 2 3 4 5 6 7 8 9 10; do
    mount_nfs -o "vers=3,tcp,nolocks,rdonly,soft,intr,port=$port,mountport=$port,acdirmin=1,acdirmax=1,acregmin=0,acregmax=0" "localhost:/$3" "$at/mount" 2> /dev/null && return
    perl -e 'select(undef,undef,undef,0.3)'
  done
  echo "the pretend drive didn't start"; exit 1
}
check() { # name, number, the drive's name, then what the app is started with
  local at=$work/$1 log=build/check-app/$1 code=0 passed failed
  TUNNEL_TEST_SPACE=$1 TUNNEL_NAS="$((11920 + $2 * 2))|$at/mount|$at/served|$3" TUNNEL_TEST_VOLUME0=1 TUNNEL_TRACE=$PWD/$log.trace TUNNEL_SLOT=$2 \
    perl -e 'alarm 150; exec @ARGV' env "${@:4}" > "$log.txt" 2>&1 || code=$?
  passed=$(grep -c 'self-test PASS' "$log.txt" || true) failed=$(grep -c 'self-test FAIL' "$log.txt" || true)
  if (( code == 0 && failed == 0 && passed > 0 )); then
    printf 'PASS  %-34s %s checks\n' "$1" "$passed"
  else
    touch "$work/failed"
    printf 'FAIL  %-34s %s passed, %s failed, ended with %s\n' "$1" "$passed" "$failed" "$code"
    grep -E 'FAIL|Fatal|crash' "$log.txt" | head -8 | cut -c1-240 | sed 's/^/      /' || true
  fi
}
wanted() { [[ -z "${only:-}" || "$only" == "$1" ]]; }
only=${1:-} app=a/Tunnel.app/Contents/MacOS/Tunnel
if wanted network; then
  prepare network 1 Cinema
  check network 1 Cinema TUNNEL_SELFTEST=qa TUNNEL_PROBE=network "$work/network/$app" "$work/network/mount/$film" &
fi
if wanted network-callbacks; then
  prepare network-callbacks 2 Movies
  check network-callbacks 2 Movies TUNNEL_SELFTEST=qa TUNNEL_PROBE=network TUNNEL_FEED=callbacks "$work/network-callbacks/$app" "$work/network-callbacks/mount/$film" &
fi
if wanted network-library; then
  prepare network-library 3 Films
  check network-library 3 Films TUNNEL_SELFTEST=library TUNNEL_PROBE=network-library "$work/network-library/$app" &
fi
wait
[[ ! -e "$work/failed" ]]
