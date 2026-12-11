#!/usr/bin/env bash
# Generates synthetic test clips into testdata/ (never committed).
# Every clip has a sync marker every 2 seconds: one white flash frame and a
# 40 ms, 1 kHz beep at the same instant, for checking sound/picture sync.
#
# Needs an ffmpeg command-line tool with the hevc_videotoolbox, h264_videotoolbox,
# eac3 and aac encoders (Homebrew's works). It only makes test media; it is
# never linked into or shipped with Tunnel.
set -euo pipefail

FFMPEG="${FFMPEG:-ffmpeg}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata"
SECONDS_LONG="${SECONDS_LONG:-60}"
mkdir -p "$OUT"

flash="drawbox=x=0:y=0:w=iw:h=ih:color=white:t=fill:enable='lt(mod(t\,2)\,0.04)'"
beep="if(lt(mod(t\,2)\,0.04)\,0.5*sin(2*PI*1000*t)\,0)"

# 1. 4K HDR10 (PQ, BT.2020) 10-bit HEVC with 5.1 E-AC-3, in MKV.
"$FFMPEG" -hide_banner -loglevel error -y \
  -f lavfi -i "testsrc2=size=3840x2160:rate=24000/1001,$flash,setparams=color_primaries=bt2020:color_trc=smpte2084:colorspace=bt2020nc:range=tv,format=p010le" \
  -f lavfi -i "aevalsrc=exprs=$beep|$beep|$beep|$beep|$beep|$beep:s=48000:c=5.1" \
  -t "$SECONDS_LONG" \
  -c:v hevc_videotoolbox -profile:v main10 -b:v 16M \
  -color_primaries bt2020 -color_trc smpte2084 -colorspace bt2020nc -color_range tv \
  -c:a eac3 -b:a 640k \
  "$OUT/p1-hdr10-hevc-eac3-2160p24.mkv"

# 2. 1080p SDR H.264 with stereo AAC, in MP4 (baseline).
"$FFMPEG" -hide_banner -loglevel error -y \
  -f lavfi -i "testsrc2=size=1920x1080:rate=24000/1001,$flash,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709:range=tv,format=yuv420p" \
  -f lavfi -i "aevalsrc=exprs=$beep|$beep:s=48000:c=stereo" \
  -t "$SECONDS_LONG" \
  -c:v h264_videotoolbox -b:v 8M \
  -color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv \
  -c:a aac -b:a 192k \
  "$OUT/p1-sdr-h264-aac-1080p24.mp4"

ls -lh "$OUT"
