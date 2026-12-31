#!/bin/bash
# Makes testdata/series: a small library of made-up films with a series in it (D126), for TUNNEL_PROBE=series and for
# pictures. Three films of "Night Crossings", one of a series whose first film isn't there, and two that are in none. The
# films are the demo library's own (scripts/make-demo-library.sh first), in other years. What TMDB would say of the two
# series, with the films that are missing, is in app/Sources/Tunnel/App/SeriesTest.swift. A few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
from=testdata/demo/Films to=testdata/series/Films
[ -e "$from/Northbound (2026)/movie.nfo" ] || { echo "First: scripts/make-demo-library.sh"; exit 1; }
rm -rf testdata/series; mkdir -p "$to"
film() { # its folder in the demo library, its year here, the series an NFO file names
  local title="${1% (*}" name="${1% (*} ($2)"
  cp -R "$from/$1" "$to/$name"
  mv "$to/$name/$1.mkv" "$to/$name/$name.mkv"
  # (Where the demo library's file already says which series it's in, that goes first.)
  sed -E -e '/<set>/d' -e "s|<year>[0-9]+</year>|<year>$2</year>|" "$from/$1/movie.nfo" > "$to/$name/movie.nfo"
  if [ -n "${3:-}" ]; then sed -i '' "s|</movie>|  <set><name>$3</name></set></movie>|" "$to/$name/movie.nfo"; fi
}
film "Midnight Ferry (2026)" 2019 "Night Crossings Collection"
film "Northbound (2026)" 2022 "Night Crossings Collection"
film "Signal Fires (2022)" 2025 "Night Crossings"
film "Golden Hour Diner (2023)" 2023 "Small Hours Collection"
film "Paper Moons (2024)" 2024
film "The Glass Garden (2024)" 2021
echo "Made testdata/series ($(du -sh testdata/series | cut -f1 | tr -d ' '))"
