#!/usr/bin/env bash
# Feeds the engine thousands of broken films and looks whether it's still alive: short pieces of the
# made-up test films (every container, picture, sound and subtitle format in testdata) with a few of
# their bytes changed, opened, played and jumped about in (crates/tunnel-capi/examples/shake.rs).
#   scripts/shake-engine.sh [seconds] [seed]      (60 seconds; another seed breaks them another way)
# Half of the copies run with macOS's guard around every piece of memory (libgmalloc), which stops
# them the moment something reads or writes past its end. No window, no sound; it keeps the Mac busy.
# A film that crashed one is kept in build/shake/found, for a test of its own.
set -uo pipefail
cd "$(dirname "$0")/.."
seconds=${1:-60} seed=${2:-1} work=build/shake
mkdir -p "$work/pieces" "$work/found"
cargo build --release -q -p tunnel-capi --example shake || exit 1

if [[ -z "$(ls "$work/pieces")" ]]; then
  command -v ffmpeg > /dev/null || { echo "Needs Homebrew's ffmpeg to cut the pieces." >&2; exit 1; }
  shopt -s nullglob
  number=0
  for film in testdata/formats/*.* testdata/disc-subs/*.* testdata/tv/*.* testdata/sound-*.* testdata/shaped/*.* testdata/tracks/*.mkv testdata/p*-*.mkv testdata/versions/Films/*.mkv; do
    case "${film##*.}" in srt | ass | vtt | sup | idx | sub | txt | json | png | jpg | nfo) continue ;; esac
    number=$((number + 1)) piece="$work/pieces/$(printf %03d $number)-$(basename "$film" | tr ' ' '_')"
    ffmpeg -v error -y -i "$film" -map 0 -c copy -t 1.2 "$piece" < /dev/null 2> /dev/null || { rm -f "$piece"; head -c 300000 "$film" > "$piece"; }
    [[ "$(stat -f %z "$piece")" -lt 1200000 ]] || { head -c 700000 "$piece" > "$piece.cut"; mv "$piece.cut" "$piece"; }
  done
  find testdata/disc-subs testdata/subs testdata/tracks \( -name "*.sup" -o -name "*.srt" -o -name "*.ass" -o -name "*.vtt" \) -size -600k -exec cp {} "$work/pieces/" \;
fi

failed=0
one() { # its number, and whether it's guarded
  local at="$work/$1" code=0
  rm -rf "$at"; mkdir -p "$at"
  if [[ "$2" == guarded ]]; then
    DYLD_INSERT_LIBRARIES=/usr/lib/libgmalloc.dylib MALLOC_FILL_SPACE=1 target/release/examples/shake "$seconds" "$((seed * 100 + $1))" "$at" "$work"/pieces/* > "$at/said" 2> "$at/errors" || code=$?
  else
    MallocScribble=1 MallocPreScribble=1 target/release/examples/shake "$seconds" "$((seed * 100 + $1))" "$at" "$work"/pieces/* > "$at/said" 2> "$at/errors" || code=$?
  fi
  if ((code == 0)); then
    echo "PASS  $1 ($2): $(tail -1 "$at/said")"
  else
    for film in "$at"/shaken-*; do last="$film"; done
    last=$(ls -t "$at"/shaken-* | head -1)
    cp "$last" "$work/found/$seed-$1-$(basename "$last")"
    echo "FAIL  $1 ($2): ended with $code on $(tail -1 "$at/said"); kept as $work/found/$seed-$1-$(basename "$last")"
    grep -v "^$\|GuardMalloc" "$at/errors" | tail -3 | cut -c1-200 | sed 's/^/      /'
    return 1
  fi
}
for number in 1 2 3 4 5 6; do
  if ((number % 2)); then one $number guarded & else one $number plain & fi
done
for job in $(jobs -p); do wait "$job" || failed=1; done
exit $failed
