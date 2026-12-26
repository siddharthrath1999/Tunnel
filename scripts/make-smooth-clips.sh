#!/bin/bash
# Makes testdata/smooth: twenty seconds of one of Blender Studio's open films, seventeen ways, with
# each picture's number written across it, for scripts/check-smooth.sh. They're made the way real
# films are: pictures that lean on later ones, and up to ten seconds from one full picture to the
# next. Takes about seven minutes, once. Needs scripts/fetch-open-films.sh first and Homebrew's
# ffmpeg. The Dolby Vision ones borrow their notes from prototype 2's clips, and are left out
# without them.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/smooth FILM="testdata/open-films/Charge (2022).mp4"
[[ -f "$FILM" ]] || { echo "Run scripts/fetch-open-films.sh first."; exit 1; }
mkdir -p "$OUT"
rm -f "$OUT"/*" - "*
# A white block, a black one, then the number in 14 bits, the smallest first.
bits() { # width, height
  local c=$(($1 / 16)) y=$(($2 / 4)) h=$(($2 / 10)) k f
  f="drawbox=x=0:y=$y:w=iw:h=$h:color=0x141414:t=fill,drawbox=x=0:y=$y:w=$c:h=$h:color=0xE8E8E8:t=fill"
  for k in {0..13}; do
    f="$f,drawbox=x=$(((k + 2) * c)):y=$y:w=$c:h=$h:color=0xE8E8E8:t=fill:enable='gte(mod(n\,$((2 << k)))\,$((1 << k)))'"
  done
  echo "$f"
}
clip() { # name, width, height, how to write it
  local name=$1 w=$2 h=$3; shift 3
  ffmpeg -v error -nostdin -y -ss 60 -i "$FILM" -t 20 -map 0:v:0 -map 0:a:0 -ac 2 \
    -vf "fps=24,scale=$w:$h,setsar=1,$(bits "$w" "$h")${LOOK:+,$LOOK}" "$@" "$OUT/$name"
}
jobs_=()
go() { "$@" & jobs_+=($!); }
settle() { local j; for j in ${jobs_[@]+"${jobs_[@]}"}; do wait "$j"; done; jobs_=(); }

h264=(-c:v libx264 -preset veryfast -crf 20 -bf 5 -x264-params keyint=240:b-pyramid=normal -pix_fmt yuv420p)
x265="log-level=error:bframes=5:b-pyramid=1:keyint=240:repeat-headers=1"
hevc=(-c:v libx265 -preset veryfast -crf 20)
aac=(-c:a aac -b:a 160k)
hdr="setparams=color_primaries=bt2020:colorspace=bt2020nc:color_trc"
wide="colorprim=bt2020:colormatrix=bt2020nc:transfer"
light="hdr10=1:master-display=G(13250,34500)B(7500,3000)R(34000,16000)WP(15635,16450)L(10000000,1):max-cll=1000,400"

go clip "H.264 - MKV.mkv" 1920 1080 "${h264[@]}" "${aac[@]}"
go clip "H.264 - TV recording.ts" 1920 1080 "${h264[@]}" -x264-params keyint=48:open-gop=1 -c:a ac3
go clip "HEVC - MP4.mp4" 1920 1080 "${hevc[@]}" -x265-params "$x265" -pix_fmt yuv420p -tag:v hvc1 "${aac[@]}"
settle
LOOK="$hdr=smpte2084" go clip "HEVC - HDR10.mkv" 1920 1080 "${hevc[@]}" -x265-params "$x265:$wide=smpte2084:$light" -pix_fmt yuv420p10le "${aac[@]}"
LOOK="$hdr=arib-std-b67" go clip "HEVC - HLG.mkv" 1920 1080 "${hevc[@]}" -x265-params "$x265:$wide=arib-std-b67" -pix_fmt yuv420p10le "${aac[@]}"
settle
LOOK="$hdr=smpte2084" go clip "HEVC - 4K HDR10.mkv" 3840 2160 -c:v libx265 -preset superfast -b:v 30M -x265-params "$x265:$wide=smpte2084:$light" -pix_fmt yuv420p10le "${aac[@]}"
settle
SVT_LOG=1 go clip "AV1 - MKV.mkv" 1920 1080 -c:v libsvtav1 -preset 10 -crf 30 -g 120 -pix_fmt yuv420p10le -c:a libopus
go clip "VP9 - WebM.webm" 1920 1080 -c:v libvpx-vp9 -deadline realtime -cpu-used 8 -row-mt 1 -b:v 6M -g 120 -pix_fmt yuv420p -c:a libopus
go clip "ProRes - MOV.mov" 1920 1080 -c:v prores_ks -profile:v 0 -c:a pcm_s16le
settle
go clip "VP8 - WebM.webm" 1280 720 -c:v libvpx -deadline realtime -cpu-used 8 -b:v 4M -g 120 -pix_fmt yuv420p -c:a libopus
go clip "MPEG-2 - TV recording.ts" 1920 1080 -c:v mpeg2video -bf 2 -g 12 -b:v 15M -maxrate 20M -bufsize 8M -pix_fmt yuv420p -c:a ac3
go clip "MPEG-1 - MPG.mpg" 1280 720 -c:v mpeg1video -bf 2 -g 12 -b:v 6M -pix_fmt yuv420p -c:a mp2
go clip "Xvid - AVI.avi" 1280 720 -c:v mpeg4 -vtag XVID -bf 2 -g 240 -b:v 5M -pix_fmt yuv420p -c:a libmp3lame
go clip "Windows Media 8 - WMV.wmv" 1280 720 -c:v wmv2 -g 120 -b:v 5M -pix_fmt yuv420p -c:a wmav2
go clip "Motion JPEG - AVI.avi" 1280 720 -c:v mjpeg -q:v 4 -pix_fmt yuvj420p -c:a pcm_s16le
settle
dolby() { # name, the clip with Dolby's notes, how its light is coded
  [[ -f "testdata/$2" ]] || { echo "(no $1: testdata/$2 isn't there)"; return 0; }
  ffmpeg -v error -nostdin -y -i "testdata/$2" -ss 60 -i "$FILM" -t 20 -filter_complex \
    "[1:v]fps=24,scale=1920:1080,format=yuv420p10le,setsar=1[p];[0:v]setsar=1[m];[m][p]overlay=format=yuv420p10,$(bits 1920 1080)" \
    -map 1:a:0 -ac 2 "${aac[@]}" -c:v libx265 -dolbyvision 1 -preset veryfast -b:v 9M -pix_fmt yuv420p10le \
    -x265-params "$x265:vbv-maxrate=20000:vbv-bufsize=20000:$wide=$3" "$OUT/$1"
}
go dolby "Dolby Vision - 8.1.mkv" p2-dv81-1080p24.mkv smpte2084
go dolby "Dolby Vision - 8.4.mkv" p2-dv84-1080p24.mkv arib-std-b67
settle
ls -lh "$OUT" | awk 'NR > 1 {print $5, substr($0, index($0, $9))}'
