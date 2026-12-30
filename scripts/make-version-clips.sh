#!/bin/bash
# Makes testdata/versions: a small library of made-up films there are several files of, and with extras (D125), for
# TUNNEL_PROBE=versions and for pictures. A film in 4K HDR, in 1080p and as a longer cut, with a trailer, a deleted scene
# and more in the folders people keep them in; one with a trailer beside it; and a show with an episode there twice. Needs
# the demo library's artwork (scripts/make-demo-library.sh). Half a minute, with the Mac's own ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}" art=testdata/demo/art to=testdata/versions
[ -e "$art/Northbound (2026)-fanart.jpg" ] || { echo "First: scripts/make-demo-library.sh"; exit 1; }
rm -rf "$to"; mkdir -p "$to/Films" "$to/Shows"
film() { # picture, filter for it, minutes, where to
  mkdir -p "$(dirname "$to/$4")"
  "$FFMPEG" -nostdin -hide_banner -loglevel error -y -loop 1 -framerate 1/20 -i "$art/$1-fanart.jpg" -f lavfi -i "anullsrc=r=48000:cl=stereo" -t $(($3 * 60)) \
    -vf "$2" -c:v libx264 -preset ultrafast -crf 26 -g 15 -c:a libopus -b:a 6k "$to/$4"
}
full="scale=1920:1080,format=yuv420p" n="Films/Northbound (2026)" p="Films/Paper Moons (2024)" c="Shows/The Cartographers"
part() { echo "crop=iw/2:ih/2:iw*$1:ih*$2,scale=1280:720,format=yuv420p"; }
film "Northbound (2026)" "scale=3840:2160,format=yuv420p10le,setparams=color_primaries=bt2020:color_trc=smpte2084:colorspace=bt2020nc" 126 "$n/Northbound (2026) - 2160p HDR.mkv" &
film "Northbound (2026)" "$full" 126 "$n/Northbound (2026) - 1080p.mkv" &
film "Northbound (2026)" "$full,hue=s=0.7" 141 "$n/Northbound (2026) - Extended Cut 1080p.mkv" &
film "Northbound (2026)" "$(part 0 0)" 2 "$n/Trailers/Northbound (2026) Official Trailer.mkv" &
film "Northbound (2026)" "$(part 0.5 0.1)" 24 "$n/Behind the Scenes/The Last Sleeper North.mkv" &
film "Northbound (2026)" "$(part 0.25 0.5)" 4 "$n/Deleted Scenes/The Violin Maker.mkv" &
film "Northbound (2026)" "$(part 0.4 0.3)" 11 "$n/Forty Years On-interview.mkv" &
film "Paper Moons (2024)" "$full" 101 "$p/Paper Moons (2024).mkv" &
film "Paper Moons (2024)" "$(part 0.2 0.2)" 2 "$p/Paper Moons (2024)-trailer.mkv" &
wait
film "The Cartographers" "$full" 50 "$c/Season 1/The Cartographers S01E01 1080p.mkv" &
film "The Cartographers" "scale=3840:2160,format=yuv420p" 50 "$c/Season 1/The Cartographers S01E01 2160p.mkv" &
film "The Cartographers" "$full" 50 "$c/Season 1/The Cartographers S01E02 1080p.mkv" &
film "The Cartographers" "$(part 0.3 0.1)" 6 "$c/Extras/Gag Reel.mkv" &
wait
for name in "Northbound (2026)" "Paper Moons (2024)"; do
  for piece in poster fanart; do cp "$art/$name-$piece.jpg" "$to/Films/$name/$piece.jpg"; done
  cp "$art/$name-clearlogo.png" "$to/Films/$name/clearlogo.png"
  for nfo in "testdata/demo/Films/$name/movie.nfo"; do cp "$nfo" "$to/Films/$name/movie.nfo"; done
done
for piece in poster.jpg fanart.jpg clearlogo.png; do cp "$art/The Cartographers-$piece" "$to/$c/$piece"; done
cp "testdata/demo/Shows/The Cartographers/tvshow.nfo" "$to/$c/"
echo "Made $to ($(du -sh "$to" | cut -f1 | tr -d ' '))"
