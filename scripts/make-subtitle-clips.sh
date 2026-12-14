#!/bin/bash
# Makes testdata/subs for the subtitle checks (TUNNEL_PROBE=subtitles and =subtitles-make),
# from prototype 7's spoken film: a two-hour film with spoken lines, its true subtitles,
# one copy 2.4 s early and one timed for a 25 fps release. (Make those first with
#   swift run -c release --package-path prototypes/p7-features P7Features make-clips)
#   testdata/subs/Spoken Word.mkv       a link to the film
#   testdata/subs/Spoken Word.en.srt    the early copy, beside it, as people keep subtitles
#   testdata/subs/Short Talk.mkv        the film's first 75 seconds, for making subtitles quickly
# Made on the Mac with Homebrew's ffmpeg: no downloads.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
P7="$ROOT/testdata/p7"
OUT="$ROOT/testdata/subs"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
[ -f "$P7/p7-film.mkv" ] || { echo "Make prototype 7's clips first (see this script's header)." >&2; exit 1; }
mkdir -p "$OUT"
ln -sfn "../p7/p7-film.mkv" "$OUT/Spoken Word.mkv"
cp "$P7/p7-film-download-early.srt" "$OUT/Spoken Word.en.srt"
"$FFMPEG" -nostdin -hide_banner -loglevel error -y -i "$P7/p7-film.mkv" -t 75 -c copy "$OUT/Short Talk.mkv"
echo "made the subtitle test films in $OUT"
