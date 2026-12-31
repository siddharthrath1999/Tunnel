#!/bin/bash
# Makes testdata/famous: a library of famous films and shows for the website's pictures of the library (D134).
# There's nothing of those films in it: every file is black and silent, as long as the film, with the film's name, so
# Tunnel asks TMDB about it as it would for a real one and shows its poster and story. Takes about a minute, once.
#
#   scripts/make-famous-library.sh && scripts/make-library-pictures.sh famous
#
# What's shown is listed, with who made it, on the website's page Sources and Credits (site/credits): keep the two in
# step (scripts/make-help.py stops when one is missing there). Nothing by Disney, Marvel or Star Wars. Homebrew's ffmpeg is used as a tool.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/famous
ff() { "${FFMPEG:-/opt/homebrew/bin/ffmpeg}" -nostdin -hide_banner -loglevel error -y "$@"; }
mkdir -p "$OUT/base" "$OUT/Films" "$OUT/Shows"
base() { # base <name> <size>: four hours of black, a picture every ten seconds; each film is a piece of it
  [ -s "$OUT/base/$1.mkv" ] || { ff -f lavfi -i "color=black:s=$2:r=1/10" -f lavfi -i "anullsrc=r=48000:cl=stereo" -t 14400 -pix_fmt yuv420p \
    -c:v libx264 -preset ultrafast -crf 40 -g 1 -c:a libopus -b:a 6k "$OUT/base/$1-making.mkv" && mv "$OUT/base/$1-making.mkv" "$OUT/base/$1.mkv"; }
}
base 2160p 3840x2160 & base 1080p 1920x1080 & wait
piece() { [ -s "$3" ] || { mkdir -p "$(dirname "$3")" && ff -i "$OUT/base/$1.mkv" -t $(($2 * 60)) -c copy "$3"; }; }
film() { piece "$1" "$2" "$OUT/Films/$3/$3.mkv"; }
season() { # season <quality> <minutes> <show> <season> <episodes>
  local n; for n in $(seq 1 "$5"); do piece "$1" "$2" "$OUT/Shows/$3/Season $4/$3 S0$4E$(printf %02d "$n").mkv"; done
}
film 2160p 155 "Dune (2021)"
film 2160p 166 "Dune Part Two (2024)"
film 2160p 169 "Interstellar (2014)"
film 2160p 181 "Oppenheimer (2023)"
film 2160p 164 "Blade Runner 2049 (2017)"
film 2160p 121 "Mad Max Fury Road (2015)"
film 2160p 133 "Parasite (2019)"
film 2160p 187 "RRR (2022)"
film 1080p 125 "Spirited Away (2001)"
film 1080p 107 "Your Name (2016)"
film 1080p 128 "La La Land (2016)"
film 2160p 116 "Arrival (2016)"
film 2160p 148 "Inception (2010)"
film 1080p 139 "Everything Everywhere All at Once (2022)"
film 1080p 107 "Whiplash (2014)"
film 2160p 175 "The Godfather (1972)"
film 1080p 224 "Lagaan (2001)"
film 1080p 170 "3 Idiots (2009)"
film 1080p 104 "Tumbbad (2018)"
film 1080p 122 "Amelie (2001)"
film 1080p 98 "In the Mood for Love (2000)"
film 1080p 106 "Past Lives (2023)"
season 1080p 47 "Breaking Bad" 1 7
season 2160p 50 "Severance" 1 9
season 2160p 65 "Chernobyl" 1 5
season 2160p 50 "Planet Earth II" 1 6
season 1080p 50 "Dark" 1 10
season 1080p 52 "Scam 1992 The Harshad Mehta Story" 1 10
du -sh "$OUT" | cut -f1
