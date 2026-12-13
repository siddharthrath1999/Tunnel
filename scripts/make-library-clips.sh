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
# For the TMDB check (TUNNEL_PROBE=tmdb): two real titles TMDB knows (a free film and a
# public-domain one) and a made-up one it mustn't match. Our own short clips, under their names.
mkdir -p "$ROOT/testdata/tmdb"
film "$ROOT/testdata/tmdb/Big Buck Bunny (2008).mkv" 90 300
film "$ROOT/testdata/tmdb/Night of the Living Dead (1968).mkv" 0 280
film "$ROOT/testdata/tmdb/Qzxv Lumbering Teapot (2031).mkv" 300 260

# One film with the details and artwork people keep beside their files (an NFO
# file as Kodi and Jellyfin write it, a poster and a backdrop); the others have none.
cat > "$OUT/Films/The Quiet Orchard (2026).nfo" <<'NFO'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<movie>
  <title>The Quiet Orchard</title>
  <year>2026</year>
  <plot>Two sisters return to their late mother's orchard for one last harvest, and find the trees remember more than they do.</plot>
  <genre>Drama</genre>
  <genre>Mystery</genre>
  <mpaa>12A</mpaa>
</movie>
NFO
ff -f lavfi -i "gradients=s=600x900:c0=0x1b3a2a:c1=0xd9a55b:x0=0:y0=0:x1=600:y1=900:d=1" -frames:v 1 "$OUT/Films/The Quiet Orchard (2026)-poster.jpg"
ff -f lavfi -i "gradients=s=1280x720:c0=0x0e1f17:c1=0x8a6a3a:x0=0:y0=720:x1=1280:y1=0:d=1" -frames:v 1 "$OUT/Films/The Quiet Orchard (2026)-fanart.jpg"
ls -1 "$OUT/Films"
