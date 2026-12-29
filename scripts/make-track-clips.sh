#!/bin/bash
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

# testdata/choices: a show and films with their sound and subtitles in several languages, each episode
# with its tracks in another order, for checking that the viewer's choice stays (TUNNEL_PROBE=choices).
OUT="$ROOT/testdata/choices"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
rm -rf "$OUT" && mkdir -p "$OUT"
cd "$OUT"
printf '1\n00:00:01,000 --> 00:00:09,000\nA line.\n' > lines.srt
make() { # name, then its tracks: a|language|title, or s|language|title|default|lines' file
  local name=$1 input=1 sounds=0 subs=0 kind lang title mark lines
  local inputs=(-f lavfi -i "testsrc2=size=320x180:rate=24:duration=${LENGTH:-10}") maps=(-map 0:v); shift
  for track in "$@"; do
    IFS='|' read -r kind lang title mark lines <<< "$track"
    if [ "$kind" = a ]; then
      inputs+=(-f lavfi -i "sine=frequency=$((300 + 50 * input)):duration=${LENGTH:-10}")
      maps+=(-map "$input:a" "-metadata:s:a:$sounds" "language=$lang" "-metadata:s:a:$sounds" "title=$title" "-disposition:a:$sounds" "$([ $sounds = 0 ] && echo default || echo 0)")
      sounds=$((sounds + 1))
    else
      inputs+=(-i "${lines:-lines.srt}")
      maps+=(-map "$input:s" "-metadata:s:s:$subs" "language=$lang" "-metadata:s:s:$subs" "title=$title" "-disposition:s:$subs" "${mark:-0}")
      subs=$((subs + 1))
    fi
    input=$((input + 1))
  done
  "$FFMPEG" -nostdin -v error -y "${inputs[@]}" "${maps[@]}" -c:v libx264 -preset veryfast -pix_fmt yuv420p -c:a aac -c:s srt "$name.mkv"
}
make "Kitsune S01E01" "a|jpn|" "a|eng|" "s|eng|Signs & Songs|default" "s|eng|Dialogue" "s|fre|"
make "Kitsune S01E02" "a|eng|" "a|jpn|Commentary" "a|jpn|" "s|fre|" "s|eng|Dialogue" "s|eng|Signs & Songs|default"
make "Kitsune S01E03" "a|eng|" "a|jpn|" "s|fre|"
cp lines.srt "Kitsune S01E03.en.srt"
make "Kitsune S01E04" "a|eng|" "s|eng|SDH"
for film in "Two Tongues (2020)" "Another Film (2021)"; do make "$film" "a|eng|" "a|fre|" "a|eng|Director's Commentary" "s|eng|" "s|fre|"; done
# For "What did they say?": only the foreign line shows (at 27 s) until the viewer asks; the full subtitles say something every 3 s.
printf '1\n00:00:27,000 --> 00:00:29,000\nThe foreign line.\n' > foreign.srt
for i in $(seq 1 13); do printf '%d\n00:00:%02d,000 --> 00:00:%02d,000\nLine %d.\n\n' "$i" $((i * 3)) $((i * 3 + 2)) "$i"; done > full.srt
LENGTH=60 make "Foreign Lines (2022)" "a|eng|" "s|eng|Foreign lines|forced|foreign.srt" "s|eng||0|full.srt"
rm foreign.srt full.srt
# What tracks are for (D113): marked in the file, or only said in their names; and lines for another language alone.
make "Marked Tracks (2023) Director's Cut" "a|eng|" "a|eng|" "a|fre|" "a|eng|" "s|eng|" "s|eng||hearing_impaired" "s|fre||forced"
"$FFMPEG" -nostdin -v error -y -i "Marked Tracks (2023) Director's Cut.mkv" -map 0 -c copy -disposition:a:1 visual_impaired -disposition:a:3 comment marked.mkv
mv marked.mkv "Marked Tracks (2023) Director's Cut.mkv"
make "Named Tracks (2023)" "a|eng|" "a|eng|English Audio Description" "a|eng|Director's Commentary" "s|eng|English (SDH)" "s|eng|Commentary"
mkdir -p Downloads && mv lines.srt "Downloads/From Elsewhere.fr.srt"
echo "made $OUT: a show of four episodes and five films"
