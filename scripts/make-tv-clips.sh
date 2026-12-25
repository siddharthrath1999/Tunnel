#!/usr/bin/env bash
# Makes testdata/tv, for checking how TV recordings and DVDs look once their two half-pictures
# (fields) are made whole: a scene from an open film panned at 50 pictures a second, with a still
# caption and a running ticker, then stored the ways broadcasts and discs store it. The original
# stays beside them to compare with (scripts/check-tv.sh). Made on the Mac with Homebrew's ffmpeg
# from testdata/open-films (scripts/fetch-open-films.sh).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/tv"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
FILM="$ROOT/testdata/open-films/Sprite Fright (2021).mp4"
WORK="$(mktemp -d "$ROOT/testdata/.tv-clips.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"

# The last word is the file to make. (Busy external drives now and then leave an empty one: then again.)
ff() {
  local out="${*: -1}" try
  for try in 1 2 3; do
    "$FFMPEG" -hide_banner -loglevel error -nostdin -y "$@"
    if [ "$(stat -f %z "$out")" -gt 1000 ]; then return 0; fi
    sleep 1
  done
  echo "couldn't make $out" >&2; return 1
}
h264=(-c:v libx264 -preset veryfast -crf 12 -pix_fmt yuv420p)
sound=(-f lavfi -i "sine=frequency=440:sample_rate=48000:duration=6")

jobs=()
done_all() { for job in "${jobs[@]}"; do wait "$job"; done; jobs=(); }

# One frame of the film, bigger than the picture, so there's room to pan over it.
ff -ss 100 -i "$FILM" -frames:v 1 -vf "scale=-2:1200" "$WORK/scene.png"
swift "$ROOT/scripts/tv-text.swift" "$WORK/ticker.png" "$WORK/badge.png"

# `original RATE WIDTH HEIGHT OUT`: the scene at that many pictures a second.
original() {
  ff -loop 1 -framerate "$1" -t 6 -i "$WORK/scene.png" -loop 1 -framerate "$1" -t 6 -i "$WORK/ticker.png" -i "$WORK/badge.png" \
     -filter_complex "[0]crop=1920:1080:x='(iw-ow)*(0.5+0.5*sin(t*1.3))':y=0[a];[a][1]overlay=x='200-t*420':y=970[b];\
[b][2]overlay=x=90:y=80,scale=$2:$3:flags=lanczos,setsar=1,format=yuv420p" -t 6 -c:v libx264 -preset veryfast -crf 4 "$4"
}
original 50 1920 1080 "$WORK/50p.mkv" & jobs+=($!)
original 50 720 576 "$WORK/sd50p.mkv" & jobs+=($!)
original 24000/1001 720 480 "$WORK/24p.mkv" & jobs+=($!)
original 25 1920 1080 "$WORK/25p.mkv" & jobs+=($!)
done_all
cp "$WORK/50p.mkv" "$OUT/original 50p.mkv"; cp "$WORK/sd50p.mkv" "$OUT/original 50p DVD.mkv"
cp "$WORK/24p.mkv" "$OUT/original film.mkv"; cp "$WORK/25p.mkv" "$OUT/original film 25p.mkv"

# As TV sends it (1080i), upper field first; and lower first, as old camcorders have it.
ff -i "$WORK/50p.mkv" "${sound[@]}" -vf "tinterlace=interleave_top,setfield=tff" "${h264[@]}" \
   -flags +ilme+ildct -x264-params tff=1 -g 25 -c:a ac3 "$OUT/TV 1080i.ts" & jobs+=($!)
ff -i "$WORK/50p.mkv" "${sound[@]}" -vf "tinterlace=interleave_bottom,setfield=bff" "${h264[@]}" \
   -flags +ilme+ildct -x264-params bff=1 -g 25 -c:a ac3 "$OUT/TV 1080i lower first.mkv" & jobs+=($!)
# A DVD's 576i, in MPEG-2.
ff -i "$WORK/sd50p.mkv" "${sound[@]}" -vf "tinterlace=interleave_top,setfield=tff,setsar=64/45" -c:v mpeg2video -q:v 2 \
   -flags +ilme+ildct -g 12 -c:a ac3 -f vob "$OUT/DVD 576i.vob" & jobs+=($!)
# A film as American DVDs carry it: 24 pictures a second spread over 60 fields (telecine).
ff -i "$WORK/24p.mkv" "${sound[@]}" -vf "telecine=pattern=23:first_field=top,setfield=tff" -c:v mpeg2video -q:v 2 \
   -flags +ilme+ildct -g 12 -c:a ac3 -f vob "$OUT/DVD film 480i.vob" & jobs+=($!)
# A film as European channels send it: whole pictures, marked as if they were two halves.
ff -i "$WORK/25p.mkv" "${sound[@]}" -vf "setfield=tff" "${h264[@]}" \
   -flags +ilme+ildct -x264-params tff=1 -g 25 -c:a ac3 "$OUT/TV film 1080i.ts" & jobs+=($!)
done_all
ls -la "$OUT"
