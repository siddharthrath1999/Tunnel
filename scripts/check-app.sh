#!/bin/bash
# Runs the app's self-tests (app/Sources/Tunnel/App/SelfTest.swift) in test copies of
# build/Tunnel.app, muted, and prints a line for each. The screen has to be unlocked.
#   scripts/check-app.sh           all of them: windows first, then the rest three at a time
#   scripts/check-app.sh windows   the player, the library and their controls, one after another:
#                                  they hover and click in their windows, so nothing may cover them
#   scripts/check-app.sh others    subtitles, intros and credits, sound formats, damaged films, speeds, frame steps, chapters
#   scripts/check-app.sh clicks library ...   only those with one of these words in their name
#   scripts/check-app.sh windows match ...    the same, in one of the two groups
# The pictures on screen have their own check, scripts/check-formats.sh, and so do the subtitles on
# screen, scripts/check-disc-subtitles.sh, and films on a network drive, scripts/check-network.sh:
# run them too before a release. The library's checks keep
# pictures in ~/Library/Caches, so they need to run outside a sandbox. The volume level's hover
# checks only run with Tunnel in front (see probeClicks), and are skipped here.
set -euo pipefail
cd "$(dirname "$0")/.."
# On a locked Mac nothing hovers or shows, and once it sleeps, a test's clicks and its clock bunch up.
if [[ "$(ioreg -n Root -d1 -a | plutil -extract IOConsoleUsers.0.CGSSessionScreenIsLocked raw - 2> /dev/null)" == true ]]; then
  echo "The screen is locked: unlock the Mac first."
  exit 2
fi
groups="windows others" words=()
case "${1:-all}" in
  all) ;;
  windows|others) groups=$1 words=("${@:2}") ;;
  *) words=("$@") ;;
esac
# The copies run from the startup disk, as in scripts/check-formats.sh, each with an identity of
# its own, so they never touch the owner's settings or library, or each other's.
copies=$(mktemp -d) logs=build/check-app
trap 'rm -rf "$copies"' EXIT
mkdir -p "$logs"
ln -s "$PWD/testdata" "$copies/testdata" # the library's checks look for it two folders up
copy() { # a number
  ditto build/Tunnel.app "$copies/$1/Tunnel.app"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check$1" "$copies/$1/Tunnel.app/Contents/Info.plist"
  codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$copies/$1/Tunnel.app" 2> /dev/null
}
run() { # copy, name, seconds at most, mode, probe, film
  local log="$logs/$2.txt" film=() word wanted=0
  for word in ${words[@]+"${words[@]}"}; do [[ "$2" == *"$word"* ]] && wanted=1; done
  (( ${#words[@]} == 0 || wanted )) || return 0
  [[ -n "${6:-}" ]] && film=("testdata/$6")
  local code=0 passed failed
  TUNNEL_SELFTEST=$4 TUNNEL_PROBE=$5 TUNNEL_TEST_VOLUME0=1 perl -e 'alarm shift; exec @ARGV' "$3" \
    "$copies/$1/Tunnel.app/Contents/MacOS/Tunnel" ${film[@]+"${film[@]}"} > "$log" 2>&1 || code=$?
  passed=$(grep -cE 'self-test PASS|qa: ok' "$log" || true) failed=$(grep -cE '(self-test|qa:?) FAIL' "$log" || true)
  # It quits by itself: any other end is a crash, or the time running out (142).
  if (( code == 0 && failed == 0 && passed > 0 )); then
    printf 'PASS  %-34s %s checks\n' "$2" "$passed"
    grep -h '^qa: skip' "$log" | sed 's/^qa: /      /' || true
  elif (( code == 0 && failed == 0 )) && [[ "$2" == damaged* ]] && grep -q "self-test: can't play .*: It doesn't look like a film" "$log"; then
    printf 'PASS  %-34s says why it can’t open\n' "$2"
  else
    touch "$copies/failed"
    printf 'FAIL  %-34s %s passed, %s failed, ended with %s\n' "$2" "$passed" "$failed" "$code"
    grep -E 'FAIL|Fatal|crash' "$log" | head -8 | cut -c1-240 | sed 's/^/      /' || true
  fi
}
windows() {
  copy 0
  local episode="episodes/Harbour Lights S01E01.mkv"
  run 0 player 240 1 "" "$episode"
  run 0 library 300 library ""
  run 0 odd-files 120 library odd-files
  run 0 match 90 library match
  run 0 titles 60 library titles
  TUNNEL_DEMO="$PWD/testdata/demo" TUNNEL_NEWS=new run 0 whatsnew 60 library-demo whatsnew
  TUNNEL_DEMO="$PWD/testdata/demo" run 0 keys 60 library-demo keys
  TUNNEL_DEMO="$PWD/testdata/demo" TUNNEL_NEWS=new run 0 mouse 100 library-demo mouse
  run 0 new-files 150 library new-files
  run 0 clicks 200 qa clicks "$episode"
  run 0 loading 120 qa loading "$episode"
  run 0 episodes 240 qa episodes "$episode"
  run 0 credits 120 qa credits "credits/The Night Ferry (2024).mkv"
  run 0 menu 180 qa menu "tracks/Many Tracks.mkv"
  run 0 subtitle-seek-srt 120 qa subtitle-seek p3-sdr-srt.mkv
  run 0 subtitle-seek-ass 120 qa subtitle-seek p3-sdr-ass.mkv
}
others() {
  copy 1; copy 2; copy 3
  ( run 1 subtitles 900 qa subtitles "subs/Spoken Word.mkv"
    run 1 subtitles-make 600 qa subtitles-make "subs/Short Talk.mkv"
    TUNNEL_SLOT=0 run 1 choices 60 qa choices "choices/Two Tongues (2020).mkv"
    TUNNEL_SLOT=0 run 1 said 90 qa said "choices/Foreign Lines (2022).mkv"
    TUNNEL_SLOT=0 run 1 said-listening 90 qa said "subs/Short Talk.mkv"
    TUNNEL_SLOT=0 run 1 speeds 40 qa speeds "episodes/Harbour Lights S01E01.mkv"
    TUNNEL_SLOT=0 run 1 closes 30 qa closes "library/Films/Saltwater (2019).mkv"
    TUNNEL_PAUSED=1 TUNNEL_SLOT=0 run 1 closes-paused 30 qa closes "library/Films/Saltwater (2019).mkv"
    TUNNEL_SLOT=0 run 1 chapters 40 qa chapters "episodes/Harbour Lights S01E01.mkv"
    TUNNEL_SLOT=0 run 1 steps 60 qa steps "formats/plays - Blu-ray M2TS.m2ts"
    TUNNEL_SLOT=0 run 1 speeds-decoded-here 40 qa speeds "formats/plays - VP9 WebM.webm" ) &
  ( run 2 matching 900 qa matching "season/Lighthouse S01E02.mkv"
    run 2 subtitles-translate 600 qa subtitles-translate "subs/Quiet Words.mkv" ) &
  ( for film in testdata/sound-*.*; do run 3 "$(basename "$film")" 120 sound "" "$(basename "$film")"; done
    for film in testdata/damaged/*.*; do run 3 "damaged $(basename "$film")" 60 qa damaged-play "damaged/$(basename "$film")"; done ) &
  wait
}
for group in $groups; do $group; done
[[ ! -e "$copies/failed" ]]
