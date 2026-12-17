#!/bin/bash
# Makes testdata/damaged: films broken the ways real files break, for TUNNEL_PROBE=damaged-play
# (the player copes: plays what it can, ends cleanly, never hangs) and the plain message a film
# that can't open gets. Made from the test clips scripts/make-test-clips.sh and
# make-sub-clips.sh write; the damage is the same every time.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/damaged
MKV=testdata/p3-sdr-srt.mkv   # 60 s, H.264 + AAC + SRT
MP4=testdata/app-long-1080p24.mp4
for f in "$MKV" "$MP4"; do [ -f "$f" ] || { echo "missing $f: make the test clips first" >&2; exit 1; }; done
mkdir -p "$OUT"
size() { stat -f %z "$1"; }
# The same bytes every time: a repeating phrase, not random noise.
garbage() { perl -e 'my $n = shift; print substr("tunnel damage " x ($n / 14 + 1), 0, $n)' "$1"; }
spoil() { # file, offset, length
  garbage "$3" | dd of="$1" bs=1 seek="$2" conv=notrunc status=none
}
for src in "$MKV" "$MP4"; do
  ext="${src##*.}"; n=$(size "$src")
  head -c $((n / 2)) "$src" > "$OUT/Cut Short.$ext"                          # a download that stopped halfway
  cp "$src" "$OUT/Scrambled Middle.$ext"; spoil "$OUT/Scrambled Middle.$ext" $((n * 2 / 5)) 2000000  # bad sectors
  cp "$src" "$OUT/Broken Start.$ext"; spoil "$OUT/Broken Start.$ext" 0 4096    # its beginning overwritten
done
: > "$OUT/Empty.mkv"                                                           # a file that never got its data
echo "made $(ls "$OUT" | wc -l | tr -d ' ') damaged films in $OUT"
