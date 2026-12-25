#!/usr/bin/env bash
# Makes testdata/disc-subs: 24-second films with subtitles kept as pictures, the way Blu-ray, DVD,
# TV and DivX store them, inside the film and beside it, and as text in an MP4 and as WebVTT, for the engine's tests and
# TUNNEL_PROBE=disc-subtitles. The lines are drawn by scripts/disc-subtitles.swift, which says what
# shows when. Made on the Mac with Homebrew's ffmpeg: no downloads.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/disc-subs
mkdir -p "$OUT"
WORK="$(mktemp -d testdata/.disc-subs.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
ff() { ffmpeg -v error -nostdin -y "$@"; }

swiftc -O scripts/disc-subtitles.swift -o "$WORK/draw"
"$WORK/draw" "$WORK/bd.sup" 1920 1080 256 en
"$WORK/draw" "$WORK/bd-fr.sup" 1920 1080 256 fr
"$WORK/draw" "$WORK/dvd.sup" 720 480 4 en
"$WORK/draw" "$WORK/dvd-fr.sup" 720 480 4 fr
"$WORK/draw" "$WORK/tv.sup" 720 576 4 en
"$WORK/draw" "$WORK/divx.sup" 640 360 4 en

# A full picture only every six seconds, so a jump lands well after some lines began.
picture() { # size, then the shape on screen
  echo "gradients=s=160x90:r=24:d=24:c0=0x24506e:c1=0x6a3a2a:c2=0x2c5a42:n=3:speed=0.02,scale=${1/x/:},setdar=$2,format=yuv420p"
}
quiet=(-f lavfi -i "sine=frequency=330:sample_rate=48000:duration=24")
h264=(-c:v libx264 -preset veryfast -crf 24 -g 144 -keyint_min 144 -sc_threshold 0)
mpeg2=(-c:v mpeg2video -b:v 3M -g 15)

(ff -f lavfi -i "$(picture 1920x1080 16/9)" "${quiet[@]}" "${h264[@]}" -c:a aac -b:a 96k -t 24 "$WORK/hd.mkv"
 ff -i "$WORK/hd.mkv" -i "$WORK/bd.sup" -i "$WORK/bd-fr.sup" -map 0 -map 1 -map 2 -c copy \
    -metadata:s:s:0 language=eng -metadata:s:s:1 language=fre "$OUT/Blu-ray.mkv"
 ff -i "$WORK/hd.mkv" -i "$WORK/bd.sup" -map 0:v -map 0:a -map 1 -c:v copy -c:a ac3 -c:s copy \
    -mpegts_m2ts_mode 1 -f mpegts "$OUT/Blu-ray.m2ts"
 printf '1\n00:00:02,000 --> 00:00:05,000\nThe first line\n\n2\n00:00:05,000 --> 00:00:08,000\nAnother, straight after\n\n3\n00:00:16,000 --> 00:00:20,000\nSalt &amp; pepper\n' > "$WORK/text.srt"
 ff -i "$WORK/hd.mkv" -i "$WORK/text.srt" -map 0 -map 1 -c copy -c:s mov_text -metadata:s:s:0 language=eng "$OUT/Text.mp4"
 ff -i "$WORK/hd.mkv" -i "$WORK/text.srt" -map 0 -map 1 -c copy -c:s webvtt -metadata:s:s:0 language=eng "$OUT/WebVTT.mkv"
 cp "$WORK/hd.mkv" "$OUT/Beside.mkv"
 cp "$WORK/bd.sup" "$OUT/Beside.en.sup"
 cp "$WORK/text.srt" "$OUT/Beside.en.srt") &
(ff -f lavfi -i "$(picture 1920x800 12/5)" "${quiet[@]}" "${h264[@]}" -c:a aac -b:a 96k -t 24 "$WORK/cut.mkv"
 ff -i "$WORK/cut.mkv" -i "$WORK/bd.sup" -map 0 -map 1 -c copy -metadata:s:s:0 language=eng "$OUT/Blu-ray without its bars.mkv") &
(ff -f lavfi -i "$(picture 720x480 16/9)" "${quiet[@]}" "${mpeg2[@]}" -c:a ac3 -t 24 "$WORK/dvd.mkv"
 ff -i "$WORK/dvd.mkv" -fix_sub_duration -i "$WORK/dvd.sup" -fix_sub_duration -i "$WORK/dvd-fr.sup" -map 0 -map 1 -map 2 -c copy -c:s dvdsub \
    -metadata:s:s:0 language=eng -metadata:s:s:1 language=fre "$OUT/DVD.mkv"
 ff -i "$OUT/DVD.mkv" -map 0:v -map 0:a -map 0:s:0 -c copy -f vob "$OUT/DVD.vob"
 # The pair a DVD's subtitles are often kept in beside a film: an index, and the pictures.
 ff -i "$OUT/DVD.mkv" -map 0:s -c copy -f vob "$WORK/pair.sub"
 python3 -I scripts/vobsub-index.py "$WORK/pair.sub" 720x480 en fr > "$OUT/Beside.idx"
 cp "$WORK/pair.sub" "$OUT/Beside.sub") &
(ff -f lavfi -i "$(picture 720x576 16/9)" "${quiet[@]}" "${mpeg2[@]}" -c:a mp2 -t 24 "$WORK/tv.mkv"
 ff -i "$WORK/tv.mkv" -fix_sub_duration -i "$WORK/tv.sup" -map 0 -map 1 -c copy -c:s dvbsub -metadata:s:s:0 language=eng "$OUT/TV.ts") &
(ff -f lavfi -i "$(picture 640x360 16/9)" "${quiet[@]}" -c:v mpeg4 -vtag DX50 -q:v 4 -g 144 -c:a mp3 -t 24 "$WORK/divx.avi"
 ff -i "$WORK/divx.avi" -fix_sub_duration -i "$WORK/divx.sup" -map 0 -map 1 -c copy -c:s xsub "$OUT/DivX.avi") &
failed=0
for job in $(jobs -p); do wait "$job" || failed=1; done
ls -1 "$OUT"
exit $failed
