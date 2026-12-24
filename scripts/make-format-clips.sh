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
rm -f "$OUT"/{plays,either,"sound only"}" - "*   # made again below, some under other names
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

# Films whose picture Apple can't take, so the engine decodes it.
go from -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -b:v 1M -c:a libopus "$OUT/plays - VP9 WebM.webm"
go from -c:v libvpx-vp9 -pix_fmt yuv420p10le -profile:v 2 -deadline realtime -cpu-used 8 -b:v 1M -c:a libopus "$OUT/plays - VP9 in 10 bits.webm"
go from -c:v libvpx -deadline realtime -cpu-used 8 -b:v 1M -c:a vorbis -strict experimental "$OUT/plays - VP8 WebM.webm"
go from -c:v mpeg4 -vtag XVID -bf 2 -g 48 -b:v 1500k -c:a libmp3lame "$OUT/plays - Xvid AVI.avi"
go from -c:v msmpeg4 -vtag DIV3 -g 48 -b:v 1500k -c:a libmp3lame "$OUT/plays - DivX 3 AVI.avi"
go from -c:v mjpeg -q:v 4 -c:a pcm_u8 "$OUT/plays - Motion JPEG AVI.avi"
settle
go from -c:v mpeg2video -bf 2 -b:v 4M "${ac3[@]}" "$OUT/plays - MPEG-2 TS.ts"
go from -c:v mpeg2video -bf 2 -b:v 4M -vf scale=720:480 -aspect 16:9 "${ac3[@]}" -f vob "$OUT/plays - DVD VOB.vob"
go from -c:v mpeg1video -bf 2 -b:v 2M -c:a mp2 "$OUT/plays - MPEG-1 MPG.mpg"
go from -c:v wmv2 -g 48 -b:v 1500k -c:a wmav2 "$OUT/plays - Windows Media 8.wmv"
go from -c:v wmv1 -g 48 -b:v 1500k -c:a wmav1 "$OUT/plays - Windows Media 7.wmv"
go from -c:v flv -g 48 -b:v 1500k -c:a libmp3lame -ar 44100 "$OUT/plays - Flash FLV.flv"
go from "${h264[@]}" "${aac[@]}" "$OUT/plays - H.264 in FLV.flv"
go from "${h264[@]}" -c:a pcm_bluray -output_ts_offset 700 -mpegts_m2ts_mode 1 "$OUT/plays - Blu-ray LPCM.m2ts"
settle
go from -c:v prores_ks -profile:v 0 -c:a pcm_s16le "$OUT/plays - ProRes.mov"
go from -c:v prores_ks -profile:v 4444 -pix_fmt yuva444p10le -c:a pcm_s24le "$OUT/plays - ProRes 4444.mov"
go from -c:v libsvtav1 -preset 10 -crf 28 -g 48 -svtav1-params lp=2 -c:a libopus "$OUT/plays - AV1.mkv"
go from -c:v libsvtav1 -pix_fmt yuv420p10le -preset 10 -crf 28 -g 48 -svtav1-params lp=2 "${aac[@]}" "$OUT/plays - AV1 in 10 bits.mp4"
settle

# A picture Tunnel can't show: archives keep films this way.
cp "$source_film" "$OUT/sound only - FFV1.mkv"
# Kinds of H.264 and HEVC that Apple's decoder may not know: a moving picture, or the message.
go from "${h264[@]}" -pix_fmt yuv420p10le "${aac[@]}" "$OUT/either - H.264 in 10 bits.mkv"
go from "${h264[@]}" -pix_fmt yuv444p "${aac[@]}" "$OUT/either - H.264 in 4-4-4.mkv"
go from "${hevc[@]}" -pix_fmt yuv422p10le "${aac[@]}" "$OUT/either - HEVC in 4-2-2.mkv"
settle
# Words to show, for checking captions drawn into the picture (as picture in picture does).
for film in "TS that changes size" "VP9 in 10 bits" "ProRes 4444" "Xvid AVI"; do
  printf '1\n00:00:00,500 --> 00:00:11,500\nThese words are drawn into the picture\n' > "$OUT/plays - $film.srt"
done
rm -f "$source_film" "$OUT/.whole.ts" "$OUT/.first.ts" "$OUT/.second.ts"
ls "$OUT" | sed "s/^/  /"
