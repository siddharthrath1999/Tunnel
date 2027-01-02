#!/bin/bash
# Runs the app's self-tests (app/Sources/Tunnel/App/SelfTest.swift) in test copies of
# build/Tunnel.app (or TUNNEL_APP), muted, and prints a line for each. The screen has to be unlocked.
#   scripts/check-app.sh           all of them
#   scripts/check-app.sh player    the player and its controls, two at a time
#   scripts/check-app.sh others    posters, previews, lists, My List and genres, subtitles, intros and credits, sound formats, Dialogue Boost and Night Mode, damaged films, speeds, frame steps, chapters, one click on every button
#   scripts/check-app.sh windows   the library, and the player's clicks and hovers again in front, one after another:
#                                  nothing may cover their windows, so leave the Mac alone for these six minutes
#   scripts/check-app.sh clicks library ...   only those with one of these words in their name
#   scripts/check-app.sh windows match ...    the same, in one of the groups (or more: player others match ...)
# `player` and `others` don't get in the way of anybody using the Mac: their windows are all but
# invisible in the corners, let the mouse through and never take the keyboard (SelfTest.inCorner).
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
groups="player others windows" words=()
case "${1:-all}" in
  all) ;;
  player|windows|others)
    groups=$1; shift
    while [[ "${1:-}" =~ ^(player|windows|others)$ ]]; do groups="$groups $1"; shift; done
    words=("$@") ;;
  *) words=("$@") ;;
esac
# The copies run from the startup disk, as in scripts/check-formats.sh, each with an identity of
# its own, so they never touch the owner's settings or library, or each other's.
copies=$(mktemp -d) logs="$PWD/build/check-app"
trap 'rm -rf "$copies"' EXIT
mkdir -p "$logs"
ln -s "$PWD/testdata" "$copies/testdata" # the library's checks look for it two folders up
copy() { # a number
  ditto "${TUNNEL_APP:-build/Tunnel.app}" "$copies/$1/Tunnel.app"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.check$1" "$copies/$1/Tunnel.app/Contents/Info.plist"
  codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$copies/$1/Tunnel.app" 2> /dev/null
}
run() { # copy, name, seconds at most, mode, probe, film
  local log="$logs/$2.txt" film=() word wanted=0
  for word in ${words[@]+"${words[@]}"}; do [[ "$2" == *"$word"* ]] && wanted=1; done
  (( ${#words[@]} == 0 || wanted )) || return 0
  touch "$copies/ran"
  [[ -n "${6:-}" ]] && film=("testdata/$6")
  [[ -n "${TUNNEL_SHAPED:-}" ]] && film=(testdata/shaped/*.mka) # (scripts/make-shaped-sound-clips.sh)
  if [[ -n "${TUNNEL_TV:-}" ]]; then
    film=()
    while IFS= read -r -d '' word; do film+=("$word"); done < <(find testdata/formats -name "$TUNNEL_TV" ! -name "*.srt" ! -name "either*" -print0)
  fi
  local code=0 passed failed
  rm -f "$log" # (a run that never starts mustn't be read off the last one's)
  if [[ -n "${FRONT:-}" ]]; then
    # Opened as Finder opens it: macOS lets it come in front of the app somebody used last. (What it reads
    # and writes has to be on the startup disk then: macOS asks about removable drives, and won't start it with its log on one.)
    [[ -n "${6:-}" ]] && cp -n "testdata/$6" "$copies/" && film=(--args "$copies/$(basename "$6")")
    perl -e 'alarm shift; exec @ARGV' "$3" open -W -n --env TUNNEL_SELFTEST="$4" --env TUNNEL_PROBE="$5" --env TUNNEL_TEST_VOLUME0=1 \
      --env TUNNEL_DEMO="${TUNNEL_DEMO:-}" --env TUNNEL_NEWS="${TUNNEL_NEWS:-}" --env TUNNEL_PART="${TUNNEL_PART:-}" --stdout "$copies/log" --stderr "$copies/log" -a "$copies/$1/Tunnel.app" ${film[@]+"${film[@]}"} || code=$?
    [[ -e "$copies/log" ]] && mv "$copies/log" "$log" || echo "it never started" > "$log"
    pkill -f "$copies/$1/Tunnel.app" || true
    (( code != 0 )) || grep -qE '(all passed|[0-9]+ failed)$' "$log" || code=1 # it ended before its last check
  else
    TUNNEL_SELFTEST=$4 TUNNEL_PROBE=$5 TUNNEL_TEST_VOLUME0=1 perl -e 'alarm shift; exec @ARGV' "$3" \
      "$copies/$1/Tunnel.app/Contents/MacOS/Tunnel" ${film[@]+"${film[@]}"} > "$log" 2>&1 || code=$?
  fi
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
episode="episodes/Harbour Lights S01E01.mkv"
player() { # (more than two at a time, and a busy Mac's late clock fails Up Next's countdown)
  copy 4; copy 5
  export TUNNEL_SLOT_WIDTH=1120
  ( export TUNNEL_SLOT=0
    run 4 player 240 1 "" "$episode"
    run 4 player-clicks 200 qa clicks "$episode"
    run 4 outside 60 qa outside "$episode"
    run 4 loading 120 qa loading "$episode"
    TUNNEL_TEST_SPACE=pause run 4 pause 60 qa pause "$episode"
    TUNNEL_TEST_SPACE=opening run 4 opening 60 qa opening "library/Films/The Quiet Orchard (2026).mkv" ) &
  ( export TUNNEL_SLOT=1
    run 5 episodes 240 qa episodes "$episode"
    run 5 credits 120 qa credits "credits/The Night Ferry (2024).mkv"
    run 5 menu 180 qa menu "tracks/Many Tracks.mkv"
    run 5 sound-panel 100 qa sound-panel app-multi-track.mkv
    run 5 rested 100 qa rested "open-films/Charge (2022).mp4"
    run 5 subtitle-place 60 qa subtitle-place p3-sdr-srt.mkv
    run 5 subtitle-look 40 qa subtitle-look p3-sdr-srt.mkv
    run 5 subtitle-seek-srt 120 qa subtitle-seek p3-sdr-srt.mkv
    run 5 subtitle-seek-ass 120 qa subtitle-seek p3-sdr-ass.mkv ) &
  wait
  unset TUNNEL_SLOT_WIDTH
}
windows() {
  copy 0
  run 0 library 300 library ""
  run 0 odd-files 120 library odd-files
  run 0 match 90 library match
  run 0 titles 60 library titles
  run 0 spare 60 library spare
  # (Kept behind another app, the library takes no keys, its sidebar no clicks, and What's New's picture stands still: these
  # have to come in front. The mouse's two clicks on a drive in the sidebar are left out here, with the demo on the startup disk.)
  ditto testdata/demo "$copies/demo"
  FRONT=1 TUNNEL_DEMO="$copies/demo" TUNNEL_NEWS=new run 0 whatsnew 60 library-demo whatsnew
  FRONT=1 TUNNEL_DEMO="$copies/demo" run 0 keys 60 library-demo keys
  FRONT=1 TUNNEL_DEMO="$copies/demo" run 0 settings-in-front 120 library-demo settings
  TUNNEL_DEMO="$copies/demo" TUNNEL_NEWS=new FRONT=1 run 0 mouse 100 library-demo mouse
  FRONT=1 TUNNEL_DEMO="$copies/demo" TUNNEL_PART=hover run 0 hover 40 library-demo one-click
  run 0 new-files 150 library new-files
  FRONT=1 run 0 clicks 200 qa clicks "$episode"
  run 0 full-screen 60 qa subtitle-place p3-sdr-srt.mkv
}
others() {
  copy 1; copy 2; copy 3
  export TUNNEL_SLOT=0
  ( run 1 subtitles 900 qa subtitles "subs/Spoken Word.mkv"
    run 1 subtitles-make 600 qa subtitles-make "subs/Short Talk.mkv"
    run 1 choices 60 qa choices "choices/Two Tongues (2020).mkv"
    run 1 said 90 qa said "choices/Foreign Lines (2022).mkv"
    run 1 said-listening 90 qa said "subs/Short Talk.mkv"
    run 1 speeds 40 qa speeds "episodes/Harbour Lights S01E01.mkv"
    run 1 closes 30 qa closes "library/Films/Saltwater (2019).mkv"
    TUNNEL_PAUSED=1 run 1 closes-paused 30 qa closes "library/Films/Saltwater (2019).mkv"
    run 1 chapters 40 qa chapters "episodes/Harbour Lights S01E01.mkv"
    run 1 steps 60 qa steps "formats/plays - Blu-ray M2TS.m2ts"
    run 1 speeds-decoded-here 40 qa speeds "formats/plays - VP9 WebM.webm"
    TUNNEL_TEST_SPACE=one-click TUNNEL_DEMO="$PWD/testdata/demo" run 1 one-click 200 library-demo one-click ) &
  ( export TUNNEL_SLOT=1
    TUNNEL_TEST_SPACE=previews TUNNEL_DEMO="$PWD/testdata/previews" run 2 previews 200 library-demo previews
    TUNNEL_TEST_SPACE=posters TUNNEL_DEMO="$PWD/testdata/demo" run 2 posters 90 library-demo posters
    TUNNEL_TEST_SPACE=lists TUNNEL_DEMO="$PWD/testdata/demo" run 2 lists 90 library-demo lists
    TUNNEL_TEST_SPACE=shelves TUNNEL_DEMO="$PWD/testdata/demo" run 2 shelves 90 library-demo shelves
    TUNNEL_TEST_SPACE=versions TUNNEL_DEMO="$PWD/testdata/versions" run 2 versions 90 library-demo versions
    TUNNEL_TEST_SPACE=series TUNNEL_DEMO="$PWD/testdata/series" run 2 series 75 library-demo series
    TUNNEL_TEST_SPACE=artwork TUNNEL_DEMO="$PWD/testdata/artwork" run 2 artwork 75 library-demo artwork
    TUNNEL_TEST_SPACE=settings TUNNEL_DEMO="$PWD/testdata/demo" run 2 settings 120 library-demo settings
    TUNNEL_TEST_SPACE=layout TUNNEL_DEMO="$PWD/testdata/odd" run 2 layout 260 library-demo layout
    TUNNEL_TEST_SPACE=intro-list TUNNEL_NO_CHAPTERS=1 TUNNEL_DEMO="$PWD/testdata/demo" TUNNEL_DEMO_MORE="$PWD/testdata/episodes" run 2 intro-list 100 library-demo intro-list
    TUNNEL_TEST_SPACE=matching run 2 matching 120 qa matching "season/Lighthouse S01E02.mkv"
    TUNNEL_TEST_SPACE=matching-busy TUNNEL_BUSY="$PWD/testdata/open-films/Charge (2022).mp4" run 2 matching-busy 120 qa matching "season/Lighthouse S01E02.mkv"
    run 2 subtitles-translate 600 qa subtitles-translate "subs/Quiet Words.mkv" ) &
  ( export TUNNEL_SLOT=2
    # Lip Sync: a clock that ticks, and where each tick ends up as its sound is moved about.
    for film in aac dts eac3 flac; do
      run 3 "lip-sync-$film" 60 shaped "" "shaped/ticking/$film.mka" &
      TUNNEL_FEED=callbacks run 3 "lip-sync-$film-callbacks" 60 shaped "" "shaped/ticking/$film.mka" &
    done
    wait
    # A film on a TV (AirPlay), without one: the stream made of every format, read back and played in Apple's player; then the player's own side of it.
    for part in "tv-formats-1 plays - [A-F]*" "tv-formats-2 plays - [HX]*" "tv-formats-3 plays - [MPT]*" "tv-formats-4 plays - [VWi]*"; do
      TUNNEL_TV="${part#* }" run 3 "${part%% *}" 150 tv "" "" &
    done
    wait
    TUNNEL_SLOT_WIDTH=1120 run 3 tv-player 100 qa tv-player "$episode" # (its button is only there in a window as big as people have)
    # Dialogue Boost and Night Mode: every speaker of every format, then a film they're switched on and off in, by both ways of feeding Apple.
    TUNNEL_SHAPED=1 run 3 shaped-formats 150 shaped "" ""
    run 3 shaped 110 qa shaped "open-films/Charge (2022).mp4"
    TUNNEL_FEED=callbacks run 3 shaped-callbacks 90 qa shaped "open-films/Charge (2022).mp4"
    run 3 speakers 40 qa speakers "open-films/Charge (2022).mp4"
    TUNNEL_FEED=callbacks run 3 speakers-callbacks 40 qa speakers "open-films/Charge (2022).mp4"
    for film in testdata/sound-*.*; do run 3 "$(basename "$film")" 120 sound "" "$(basename "$film")"; done
    for film in testdata/damaged/*.*; do run 3 "damaged $(basename "$film")" 60 qa damaged-play "damaged/$(basename "$film")"; done ) &
  wait
  unset TUNNEL_SLOT
}
for group in $groups; do $group; done
[[ -e "$copies/ran" ]] || { echo "No check has a name like that."; exit 2; }
[[ ! -e "$copies/failed" ]]
