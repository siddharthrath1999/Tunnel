#!/bin/bash
# Makes a demo library of made-up films and a show, for pictures of Tunnel (the website,
# the README): testdata/demo/Films and testdata/demo/Shows. The posters and backdrops are
# drawn by scripts/demo-art.swift; each film is its backdrop as a still, at full length
# (a few megabytes); the show's episodes have chapter markers, so Skip Intro shows. NFO files give
# them a story, a score, directors and a cast (drawn faces), and title artwork. Films already made stay:
# delete testdata/demo to make them afresh.
# Made on the Mac with Homebrew's ffmpeg: no downloads.
#
#   scripts/make-demo-library.sh
#   TUNNEL_SELFTEST=library-demo TUNNEL_DEMO="$PWD/testdata/demo" open build/Tunnel.app
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/demo"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }

mkdir -p "$OUT/art" "$OUT/Films" "$OUT/Shows"
swift "$ROOT/scripts/demo-art.swift" "$OUT/art"

clip() { # clip <picture> <seconds> <out> [chapters file]
  # A still picture, one frame every two seconds, and quiet Opus sound: a full-length film
  # in a few megabytes, so the library shows real running times.
  [ ! -s "$3" ] || return 0
  local chapters=(-map_chapters -1)
  local inputs=()
  if [ $# -ge 4 ]; then inputs=(-i "$4"); chapters=(-map_chapters 2); fi
  ff -loop 1 -framerate 1/2 -i "$1" -f lavfi -i "anullsrc=r=48000:cl=stereo" ${inputs[@]+"${inputs[@]}"} \
     -map 0:v -map 1:a "${chapters[@]}" -t "$2" -vf "format=yuv420p" \
     -c:v libx264 -preset veryfast -crf 24 -g 150 -c:a libopus -b:a 6k "$3"
}

# The people in each, as an NFO file names them: directors, then "Name:Role" of the cast; their portraits go
# where Kodi keeps them (.actors beside the film or show).
credits() { # credits <folder> <score> <directors, separated by /> <Name:Role>...
  local dir="$1" score="$2" directors="$3" person name; shift 3
  mkdir -p "$dir/.actors"
  echo "  <ratings><rating name=\"themoviedb\" max=\"10\" default=\"true\"><value>$score</value><votes>1200</votes></rating></ratings>"
  while IFS= read -r -d / name; do echo "  <director>$name</director>"; portrait "$dir" "$name"; done <<< "$directors/"
  for person in "$@"; do
    name="${person%%:*}"
    echo "  <actor><name>$name</name><role>${person#*:}</role></actor>"
    portrait "$dir" "$name"
  done
}
portrait() { if [ -e "$OUT/art/people/${2// /_}.jpg" ]; then cp "$OUT/art/people/${2// /_}.jpg" "$1/.actors/"; fi; }
credits_of() { # credits_of <folder name> <folder>
  case "$1" in
    "The Last Lighthouse"*) credits "$2" 8.4 "Elspeth Moor" "Ada Quill:Marguerite Fell" "Joss Hartigan:Old Corrin" "Linnea Voss:Isolde" "Tomas Verrane:The Harbour Master" "Mei-Lin Sorensen:Dr Hana Lund" "Henrik Dale:The Postman" "Otis Penhallow:Captain Brue" ;;
    "Paper Moons"*) credits "$2" 7.6 "Rafi Zaman" "Wren Castellane:Pip" "Caspian Rowe:Laurence" "Imani Okoro-Hale:Auntie Dee" "Henrik Dale:The Ice Cream Man" "Nadia Bellweather:Fern" ;;
    "Northbound"*) echo "  <set><name>Night Crossings</name></set>"; credits "$2" 8.1 "Nadia Bellweather" "Joss Hartigan:Arthur Pell" "Sunniva Achterberg:Klara" "Ada Quill:Inspector Hayes" "Rafi Zaman:The Steward" "Elspeth Moor:Madame Orlova" "Caspian Rowe:Young Arthur" ;;
    "Salt and Copper"*) credits "$2" 7.9 "Tomas Verrane" "Imani Okoro-Hale:Dr Sable Finch" "Otis Penhallow:Bellfounder Grey" "Linnea Voss:Runa" "Henrik Dale:The Mayor" ;;
    "Signal Fires"*) credits "$2" 8.2 "Mei-Lin Sorensen" "Linnea Voss:Eir" "Rafi Zaman:Kasimir" "Ada Quill:The Voice" "Tomas Verrane:Commander Holt" ;;
    "The Glass Garden"*) credits "$2" 7.8 "Sunniva Achterberg" "Mei-Lin Sorensen:The Glazier" "Wren Castellane:Tilly" "Elspeth Moor:Grandmother" "Otis Penhallow:The Gardener" ;;
    "Midnight Ferry"*) echo "  <set><name>Night Crossings</name></set>"; credits "$2" 8.3 "Nadia Bellweather" "Otis Penhallow:Judge Amory" "Imani Okoro-Hale:Vesper" "Caspian Rowe:The Thief" "Sunniva Achterberg:The Purser" "Joss Hartigan:Captain Lowe" "Mei-Lin Sorensen:Mrs Ito" ;;
    "Golden Hour Diner"*) credits "$2" 7.4 "Wren Castellane" "Nadia Bellweather:Dot" "Henrik Dale:Earl" "Imani Okoro-Hale:Josephine" "Rafi Zaman:The Critic" ;;
    "The Cartographers"*) credits "$2" 8.6 "Elspeth Moor/Tomas Verrane" "Ada Quill:Ines Marrow" "Rafi Zaman:Dov" "Linnea Voss:Sigrid" "Otis Penhallow:Professor Blackwood" "Wren Castellane:Juniper" "Caspian Rowe:Lieutenant Ashby" ;;
  esac
}

film() { # film <folder name> <minutes> <title> <year> <certificate> <plot> <genre>...
  local name="$1" minutes="$2" title="$3" year="$4" rating="$5" plot="$6"; shift 6
  local dir="$OUT/Films/$name"
  mkdir -p "$dir"
  cp "$OUT/art/$name-poster.jpg" "$dir/poster.jpg"
  cp "$OUT/art/$name-fanart.jpg" "$dir/fanart.jpg"
  cp "$OUT/art/$name-clearlogo.png" "$dir/clearlogo.png"
  clip "$dir/fanart.jpg" $((minutes * 60)) "$dir/$name.mkv"
  {
    echo '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    echo "<movie>"
    echo "  <title>$title</title>"
    echo "  <year>$year</year>"
    echo "  <plot>$plot</plot>"
    for genre in "$@"; do echo "  <genre>$genre</genre>"; done
    echo "  <mpaa>$rating</mpaa>"
    credits_of "$name" "$dir"
    echo "</movie>"
  } > "$dir/movie.nfo"
}

film "The Last Lighthouse (2025)" 112 "The Last Lighthouse" 2025 12A \
  "On a storm-cut island, the last lighthouse keeper finds letters from the woman who kept the light before her, and a promise that was never kept." Drama Mystery
film "Paper Moons (2024)" 101 "Paper Moons" 2024 PG \
  "Two rival kite makers share one windy beach for a summer, and neither will give up the best spot." Romance Comedy
film "Northbound (2026)" 126 "Northbound" 2026 12A \
  "A retired train driver takes the last sleeper north to return a violin he stole forty years ago." Adventure Drama
film "Salt and Copper (2023)" 108 "Salt &amp; Copper" 2023 15 \
  "When the harbour's old bells fall silent, a metallurgist starts asking who melted them down, and why." Thriller
film "Signal Fires (2022)" 118 "Signal Fires" 2022 12A \
  "Snowed in at a relay station, a radio operator hears her own voice calling from tomorrow." "Science Fiction" Thriller
film "The Glass Garden (2024)" 97 "The Glass Garden" 2024 U \
  "A girl who mends glass houses finds a garden growing inside every pane." Fantasy Family
film "Midnight Ferry (2026)" 115 "Midnight Ferry" 2026 15 \
  "The last crossing of the night carries a judge, a thief and a suitcase nobody will claim." Crime Drama
film "Golden Hour Diner (2023)" 94 "Golden Hour Diner" 2023 12A \
  "A roadside diner has one evening to win back the town, armed only with pie and a broken jukebox." Comedy

# A show: four 50-minute episodes, with chapter markers for Skip Intro and Up Next.
SHOW="$OUT/Shows/The Cartographers"
mkdir -p "$SHOW/Season 1"
cp "$OUT/art/The Cartographers-poster.jpg" "$SHOW/poster.jpg"
cp "$OUT/art/The Cartographers-fanart.jpg" "$SHOW/fanart.jpg"
cp "$OUT/art/The Cartographers-clearlogo.png" "$SHOW/clearlogo.png"
cat > "$SHOW/tvshow.nfo" <<'NFO'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<tvshow>
  <title>The Cartographers</title>
  <year>2025</year>
  <plot>Four mapmakers set out to chart the last blank corner of the world, and find it is still being drawn.</plot>
  <genre>Adventure</genre>
  <genre>Drama</genre>
  <mpaa>12</mpaa>
NFO
{ credits_of "The Cartographers" "$SHOW"; echo "</tvshow>"; } >> "$SHOW/tvshow.nfo"
cat > "$OUT/chapters.txt" <<'META'
;FFMETADATA1
[CHAPTER]
TIMEBASE=1/1000
START=0
END=150000
title=Cold open
[CHAPTER]
TIMEBASE=1/1000
START=150000
END=210000
title=Intro
[CHAPTER]
TIMEBASE=1/1000
START=210000
END=2850000
title=Part 1
[CHAPTER]
TIMEBASE=1/1000
START=2850000
END=3000000
title=Credits
META
n=1
stories=("Four strangers answer the same advertisement: wanted, people who don’t mind being lost."
  "The compass disagrees with the stars, and Ines has to decide which of them is lying."
  "A road on every old chart runs straight into the sea. Dov wants to know who still uses it."
  "At the last blank corner of the map, someone has already begun to draw.")
for name in "Blank Edges" "True North" "The Drowned Road" "Here Be Dragons"; do
  file="$SHOW/Season 1/The Cartographers S01E0$n"
  clip "$SHOW/fanart.jpg" 3000 "$file.mkv" "$OUT/chapters.txt"
  printf '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<episodedetails>\n  <title>%s</title>\n  <season>1</season>\n  <episode>%d</episode>\n  <plot>%s</plot>\n</episodedetails>\n' "$name" "$n" "${stories[$((n - 1))]}" > "$file.nfo"
  n=$((n + 1))
done
rm -f "$OUT/chapters.txt"
echo "made the demo library in $OUT"
