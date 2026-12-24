#!/usr/bin/env bash
# Makes testdata/credits: a four-minute film whose chapters say nothing, for checking Skip Credits
# (TUNNEL_PROBE=credits): the film to 2:40, credits rolling over black to 3:15, one more scene to
# 3:35, and credits to the end. Made on the Mac with Homebrew's ffmpeg: no downloads.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/credits
mkdir -p "$OUT"
WORK="$(mktemp -d testdata/.credits-clips.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
ff() { ffmpeg -v error -nostdin -y "$@"; }
swift scripts/credits-text.swift "$WORK/credits.png" 1280 4000
# Slow colours for the film (the usual test pattern's clock would pass for writing), drawn small to be quick.
# The page of credits is read once and repeated: reading it again for every frame took minutes.
ff -f lavfi -i "gradients=s=160x90:r=24:d=240:c0=0x24506e:c1=0xd08a4a:c2=0x3c7a52:n=3:speed=0.02" \
   -i "$WORK/credits.png" \
   -f lavfi -i "sine=frequency=330:sample_rate=48000:duration=240" \
   -filter_complex "[1:v]format=yuv420p,loop=-1:1:0,setpts=N/24/TB,trim=duration=240,crop=1280:720:0:'min(3280,if(lt(t,200),t-160,t-180)*44)'[text];
     [0:v]scale=1280:720:flags=bilinear,format=yuv420p[scene];[scene][text]overlay=enable='between(t,160,195)+gte(t,215)'[v]" \
   -map "[v]" -map 2:a -c:v libx264 -preset veryfast -crf 22 -g 72 -c:a aac -b:a 96k -t 240 "$OUT/The Night Ferry (2024).mkv"
ls -1 "$OUT"
