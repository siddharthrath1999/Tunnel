#!/bin/bash
# Makes testdata/previews, a small library of Blender Studio's open films (scripts/fetch-open-films.sh) for checking
# silent previews (TUNNEL_PROBE=previews): one rated R, one with a story, one without anything, and a show.
set -euo pipefail
cd "$(dirname "$0")/.."
from=testdata/open-films to=testdata/previews
[[ -d "$from" ]] || { echo "Fetch the films first: scripts/fetch-open-films.sh" >&2; exit 1; }
rm -rf "$to"
film() { # file, folder and name
  mkdir -p "$to/$2"
  ln "$from/$1" "$to/$2/$3" # (the same file twice, not a copy)
}
nfo() { # folder, title, year, rating, story
  printf '<movie><title>%s</title><year>%s</year><mpaa>%s</mpaa><plot>%s</plot></movie>\n' "$2" "$3" "$4" "$5" > "$to/$1/movie.nfo"
}
film "Tears of Steel (2012).mp4" "Films/Tears of Steel (2012)" "Tears of Steel (2012).mp4"
nfo "Films/Tears of Steel (2012)" "Tears of Steel" 2012 "US:R" "Warriors and scientists gather at Amsterdam's Oude Kerk to stop the robots."
film "Spring (2019).mp4" "Films/Spring (2019)" "Spring (2019).mp4"
nfo "Films/Spring (2019)" "Spring" 2019 "US:PG" "A shepherd girl and her dog face ancient spirits to bring the spring, high in the mountains where the winter has gone on for too long and nothing grows."
film "Caminandes S01E02 Gran Dillama.mp4" "Shows/Caminandes/Season 1" "Caminandes S01E02 Gran Dillama.mp4"
film "Caminandes S01E03 Llamigos.mp4" "Shows/Caminandes/Season 1" "Caminandes S01E03 Llamigos.mp4"
film "Sprite Fright (2021).mp4" "Films/Sprite Fright (2021)" "Sprite Fright (2021).mp4"
nfo "Films/Sprite Fright (2021)" "Sprite Fright" 2021 "US:PG-13" "Rowdy teenagers trek into an isolated forest, where they find peaceful mushroom creatures that turn out to be a force of nature."
echo "Made $to"
