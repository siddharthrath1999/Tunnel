#!/bin/bash
# Makes testdata/formats: the same twelve seconds stored every way a film might come, for
# TUNNEL_PROBE=picture (scripts/check-formats.sh runs them all). The name says what to expect:
# "plays" films must show the right picture at the right time, start to end; "sound only" ones
# have a picture Tunnel can't show yet, and must say so; "either" ones do one or the other,
# as this Mac's own decoders allow. Needs Homebrew's ffmpeg to make them (Tunnel doesn't).
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/formats
mkdir -p "$OUT"
ff() { ffmpeg -v error -nostdin -y "$@"; }
# A moving picture, and a tone each second. Ten blocks along the top say which picture it is, in
# twos (white is 1, the first block the smallest), so the self-test can check that the right
# picture is on screen at the right time.
PICTURE="testsrc2=size=640x360:rate=24:duration=12,format=yuv420p"
PICTURE="$PICTURE,geq=lum='if(lt(Y,40),if(bitand(floor(N/pow(2,floor(X/64))),1),235,16),p(X,Y))':cb='if(lt(Y,20),128,p(X,Y))':cr='if(lt(Y,20),128,p(X,Y))'"
SOUND="sine=frequency=440:beep_factor=4:sample_rate=48000:duration=12"
source_film="$OUT/.source.mkv"
ff -f lavfi -i "$PICTURE" -f lavfi -i "$SOUND" -c:v ffv1 -pix_fmt yuv420p -c:a pcm_s16le -ac 2 "$source_film"
from() { ff -i "$source_film" "$@"; }
h264=(-c:v libx264 -preset veryfast -crf 20 -g 48 -bf 3)
hevc=(-c:v libx265 -preset veryfast -crf 24 -x265-params "log-level=error:keyint=48")
aac=(-c:a aac -b:a 128k)
ac3=(-c:a ac3 -b:a 192k)

jobs_=()
go() { "$@" & jobs_+=($!); }
settle() { for j in "${jobs_[@]}"; do wait "$j"; done; jobs_=(); }

# Films Tunnel plays: H.264 and HEVC, however they're stored.
go from "${h264[@]}" "${aac[@]}" "$OUT/plays - H.264 in MKV.mkv"
go from "${hevc[@]}" -tag:v hvc1 "${aac[@]}" "$OUT/plays - HEVC in MP4.mp4"
go from "${h264[@]}" "${aac[@]}" "$OUT/plays - H.264 in TS, AAC.ts"
go from "${h264[@]}" "${ac3[@]}" -output_ts_offset 700 -mpegts_m2ts_mode 1 "$OUT/plays - Blu-ray M2TS.m2ts"
go from "${hevc[@]}" -pix_fmt yuv420p10le "${ac3[@]}" "$OUT/plays - HEVC in TS.ts"
go from "${h264[@]}" -c:a libmp3lame "$OUT/plays - H.264 in AVI.avi"
settle
# Pictures that lean on ones after the next full picture (open groups), and a clock that wraps
# round after five seconds, as a long recording's does.
go from "${h264[@]}" -x264-params open-gop=1 "${aac[@]}" -output_ts_offset 95438.7 "$OUT/plays - TS with a clock that wraps.ts"
# Interlaced, both ways: lines mixed within a picture, and a picture in two halves.
go from -vf "tinterlace=interleave_top,fps=12" -c:v libx264 -preset veryfast -flags +ilme+ildct -x264-params tff=1 -g 24 "${ac3[@]}" "$OUT/plays - interlaced TS.ts"
go python3 scripts/field-stream.py "$OUT/plays - TS in two fields.ts" 8
# A recording started mid-scene, and one whose picture changes size and shape partway.
go from "${h264[@]}" -g 60 "${aac[@]}" "$OUT/.whole.ts"
go from -t 6 "${h264[@]}" "${aac[@]}" "$OUT/.first.ts"
go from -ss 6 -vf scale=480:360 "${h264[@]}" -profile:v main "${aac[@]}" -output_ts_offset 6 "$OUT/.second.ts"
settle
size=$(stat -f %z "$OUT/.whole.ts")
tail -c +$((size / 5 / 188 * 188 + 1)) "$OUT/.whole.ts" > "$OUT/plays - TS cut mid-scene.ts"
cat "$OUT/.first.ts" "$OUT/.second.ts" > "$OUT/plays - TS that changes size.ts"

# Films whose picture Tunnel can't show yet.
go from -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -b:v 1M -c:a libopus "$OUT/sound only - VP9 WebM.webm"
go from -c:v libvpx -deadline realtime -cpu-used 8 -b:v 1M -c:a libopus "$OUT/sound only - VP8 WebM.webm"
go from -c:v mpeg4 -vtag XVID -b:v 1500k -c:a libmp3lame "$OUT/sound only - Xvid AVI.avi"
go from -c:v mpeg2video -b:v 4M "${ac3[@]}" "$OUT/sound only - MPEG-2 TS.ts"
# Kinds of H.264 and HEVC that Apple's decoder may not know: a moving picture, or the message.
go from "${h264[@]}" -pix_fmt yuv420p10le "${aac[@]}" "$OUT/either - H.264 in 10 bits.mkv"
go from "${h264[@]}" -pix_fmt yuv444p "${aac[@]}" "$OUT/either - H.264 in 4-4-4.mkv"
go from "${hevc[@]}" -pix_fmt yuv422p10le "${aac[@]}" "$OUT/either - HEVC in 4-2-2.mkv"
settle
go from -c:v prores_ks -profile:v 0 -c:a pcm_s16le "$OUT/sound only - ProRes.mov"
go from -c:v libsvtav1 -preset 12 -crf 40 -svtav1-params lp=2 -c:a libopus "$OUT/either - AV1.mkv"
settle
# Words to show, for checking captions drawn into the picture (as picture in picture does).
printf '1\n00:00:00,500 --> 00:00:11,500\nThe picture changes size at six seconds\n' > "$OUT/plays - TS that changes size.srt"
rm -f "$source_film" "$OUT/.whole.ts" "$OUT/.first.ts" "$OUT/.second.ts"
ls "$OUT" | sed "s/^/  /"
