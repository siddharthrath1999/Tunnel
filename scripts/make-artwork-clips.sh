#!/bin/bash
# Makes testdata/artwork: a small library of made-up films for "Change Artwork…" (D127), for TUNNEL_PROBE=artwork and for
# pictures: a film with more pictures in its folder than it needs, and a second file of it without any; one with none at
# all; two that share a folder; and a show. Beside the library, "Mine" has a picture of the viewer's own and a file that
# only says it's one. All from the demo library (scripts/make-demo-library.sh first). What TMDB would say is in
# app/Sources/Tunnel/App/ArtworkTest.swift. A few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
from=testdata/demo to=testdata/artwork art=testdata/demo/art
[ -e "$from/Films/Northbound (2026)/movie.nfo" ] || { echo "First: scripts/make-demo-library.sh"; exit 1; }
rm -rf "$to"; mkdir -p "$to/Films/More" "$to/Films/Both" "$to/Films/Paper Moons (2024)" "$to/Shows" "$to/Mine"
cp -R "$from/Films/Northbound (2026)" "$to/Films/"
own="$to/Films/Northbound (2026)"
cp "$art/Signal Fires (2022)-poster.jpg" "$own/Northbound (2026) second poster.jpg"
sips -s format png -Z 1200 "$art/The Last Lighthouse (2025)-fanart.jpg" --out "$own/still 4.png" >/dev/null
sips -c 120 1200 "$art/Signal Fires (2022)-fanart.jpg" --out "$own/banner.jpg" >/dev/null
echo "not a picture" > "$own/unfinished.jpg"
cp "$from/Films/Northbound (2026)/Northbound (2026).mkv" "$to/Films/More/Northbound.2026.720p.mkv"
cp "$from/Films/Paper Moons (2024)/Paper Moons (2024).mkv" "$to/Films/Paper Moons (2024)/"
for film in "Golden Hour Diner (2023)" "Signal Fires (2022)"; do cp "$from/Films/$film/$film.mkv" "$to/Films/Both/"; done
cp "$art/Golden Hour Diner (2023)-poster.jpg" "$to/Films/Both/Golden Hour Diner (2023) other.jpg"
cp "$art/The Glass Garden (2024)-poster.jpg" "$to/Films/Both/holiday.jpg"
cp -R "$from/Shows/The Cartographers" "$to/Shows/"
sips -s format png "$art/The Glass Garden (2024)-poster.jpg" --out "$to/Mine/My poster.png" >/dev/null
echo "not a picture" > "$to/Mine/Broken.jpg"
echo "Made testdata/artwork ($(du -sh "$to" | cut -f1 | tr -d ' '))"
