#!/bin/sh
# Makes testdata/tracks: a short film with 24 subtitle files beside it, for checking that the
# Audio and Subtitles panel scrolls and works by keyboard (TUNNEL_SELFTEST=1 TUNNEL_PROBE=menu).
# Needs testdata/tmdb from scripts/make-library-clips.sh.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC="$ROOT/testdata/tmdb/Qzxv Lumbering Teapot (2031).mkv"
OUT="$ROOT/testdata/tracks"
[ -f "$SRC" ] || { echo "run scripts/make-library-clips.sh first" >&2; exit 1; }
mkdir -p "$OUT"
cp "$SRC" "$OUT/Many Tracks.mkv"
for lang in en fr de es it pt nl sv da no fi pl cs hu ro el tr ru uk ar he hi ja ko; do
  printf '1\n00:00:01,000 --> 00:00:04,000\nA line in %s.\n\n2\n00:00:05,000 --> 00:00:08,000\nAnother line.\n' "$lang" > "$OUT/Many Tracks.$lang.srt"
done
echo "made $OUT: a film and 24 subtitle files"
