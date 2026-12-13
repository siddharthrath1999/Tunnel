#!/usr/bin/env bash
# Makes a small library for checking the library window (TUNNEL_SELFTEST=library):
# three short films in testdata/library/Films. The shows come from
# scripts/make-episode-clips.sh, and the drive that's plugged in and pulled out is
# prototype 6's disk image (testdata/p6/drive-a.dmg, attached read-only).
# Made on the Mac with Homebrew's ffmpeg: no downloads.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/library"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
mkdir -p "$OUT/Films"

ff() { "$FFMPEG" -hide_banner -loglevel error -y "$@"; }
film() { # film <file> <tint> <tone>
  ff -f lavfi -i "testsrc2=size=1280x720:rate=24:duration=20" \
     -f lavfi -i "sine=frequency=$3:sample_rate=48000:duration=20" \
     -vf "hue=h=$2" -c:v libx264 -preset veryfast -pix_fmt yuv420p -c:a aac -b:a 96k "$1"
}

film "$OUT/Films/The Quiet Orchard (2026).mkv" 30 330
film "$OUT/Films/Saltwater (2019).mkv" 150 370
film "$OUT/Films/Long Way Home (2024).mp4" 260 410
ls -1 "$OUT/Films"
