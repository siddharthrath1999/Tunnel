#!/usr/bin/env bash
# Generates synthetic Dolby Vision test clips into testdata/ (never committed):
#   p2-hdr10-1080p24.mkv   HDR10 reference (no Dolby Vision)
#   p2-dv81-1080p24.mkv    Dolby Vision 8.1 (HDR10 base layer)
#   p2-dv81-1080p24.mp4    the same in MP4
#   p2-dv84-1080p24.mkv    Dolby Vision 8.4 (HLG base layer)
#
# The Dolby Vision metadata deliberately claims a dim picture (L1 max_pq 2081,
# about 100 nits) while the pattern itself is far brighter. If a player really
# applies Dolby Vision display mapping, the Dolby Vision clips look brighter and
# harder-clipped than the HDR10 reference; if it ignores the metadata, they look
# identical.
#
# Needs: an ffmpeg command-line tool with hevc_videotoolbox and libx265
# (Homebrew's works) and dovi_tool in third_party/tools/bin, built with:
#   cargo install --root third_party/tools --git https://github.com/quietvoid/dovi_tool --tag 2.3.4 dovi_tool
# Both are only used to make test media; neither ships with Tunnel.
set -euo pipefail

FFMPEG="${FFMPEG:-ffmpeg}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DOVI="${DOVI_TOOL:-$ROOT/third_party/tools/bin/dovi_tool}"
OUT="$ROOT/testdata"
WORK="$OUT/.work-dv"
FRAMES=480 # 20 s at 23.976 fps
mkdir -p "$WORK"

flash="drawbox=x=0:y=0:w=iw:h=ih:color=white:t=fill:enable='lt(mod(t\,2)\,0.04)'"
quiet=(-hide_banner -loglevel error -y)
x265_common="log-level=error:repeat-headers=1:vbv-maxrate=20000:vbv-bufsize=20000:colorprim=bt2020:colormatrix=bt2020nc"
mastering="master-display=G(13250,34500)B(7500,3000)R(34000,16000)WP(15635,16450)L(10000000,1):max-cll=1000,400"

base() { # $1 transfer (smpte2084|arib-std-b67), $2 output
  "$FFMPEG" "${quiet[@]}" \
    -f lavfi -i "testsrc2=size=1920x1080:rate=24000/1001,$flash,setparams=color_primaries=bt2020:color_trc=$1:colorspace=bt2020nc:range=tv,format=p010le" \
    -frames:v "$FRAMES" -c:v hevc_videotoolbox -profile:v main10 -b:v 12M \
    -color_primaries bt2020 -color_trc "$1" -colorspace bt2020nc -color_range tv \
    -f hevc "$2"
}

rpu() { # $1 profile (8.1|8.4), $2 output
  cat > "$WORK/gen.json" <<EOF
{ "cm_version": "V40", "profile": "$1", "length": $FRAMES,
  "level6": { "max_display_mastering_luminance": 1000, "min_display_mastering_luminance": 1,
              "max_content_light_level": 1000, "max_frame_average_light_level": 400 },
  "default_metadata_blocks": [ { "Level1": { "min_pq": 0, "max_pq": 2081, "avg_pq": 1500 } } ] }
EOF
  "$DOVI" generate -j "$WORK/gen.json" -o "$2" >/dev/null
}

encode() { # $1 input .hevc, $2 transfer, $3 extra x265 params, $4 dolbyvision 0|1, $5 output
  "$FFMPEG" "${quiet[@]}" -r 24000/1001 -i "$1" \
    -c:v libx265 -dolbyvision "$4" -preset ultrafast -b:v 12M -pix_fmt yuv420p10le \
    -x265-params "$x265_common:transfer=$2$3" \
    -color_primaries bt2020 -color_trc "$2" -colorspace bt2020nc -color_range tv \
    "$5"
}

# HDR10 (PQ) base: the reference, and Dolby Vision 8.1 on top of it.
base smpte2084 "$WORK/base-pq.hevc"
encode "$WORK/base-pq.hevc" smpte2084 ":hdr10=1:$mastering" 0 "$OUT/p2-hdr10-1080p24.mkv"
rpu 8.1 "$WORK/dv81.rpu"
"$DOVI" inject-rpu -i "$WORK/base-pq.hevc" --rpu-in "$WORK/dv81.rpu" -o "$WORK/dv81.hevc" >/dev/null
encode "$WORK/dv81.hevc" smpte2084 ":hdr10=1:$mastering" 1 "$OUT/p2-dv81-1080p24.mkv"
"$FFMPEG" "${quiet[@]}" -i "$OUT/p2-dv81-1080p24.mkv" -c copy -tag:v hvc1 -strict unofficial "$OUT/p2-dv81-1080p24.mp4"

# HLG base with Dolby Vision 8.4.
base arib-std-b67 "$WORK/base-hlg.hevc"
rpu 8.4 "$WORK/dv84.rpu"
"$DOVI" inject-rpu -i "$WORK/base-hlg.hevc" --rpu-in "$WORK/dv84.rpu" -o "$WORK/dv84.hevc" >/dev/null
encode "$WORK/dv84.hevc" arib-std-b67 "" 1 "$OUT/p2-dv84-1080p24.mkv"

rm -rf "$WORK"
for f in "$OUT"/p2-*; do
  printf '%-28s ' "$(basename "$f")"
  ffprobe -v error -select_streams v:0 -show_entries stream=color_transfer:stream_side_data=dv_profile,dv_bl_signal_compatibility_id \
    -of compact=p=0:nk=0 "$f" | tr '\n' ' '
  echo
done
