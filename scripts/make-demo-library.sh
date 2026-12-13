#!/bin/bash
# Makes a demo library of made-up films and a show, for pictures of Tunnel (the website,
# the README): testdata/demo/Films and testdata/demo/Shows. The posters and backdrops are
# drawn by scripts/demo-art.swift; each film is its backdrop as a still, at full length
# (a few megabytes); the show's episodes have chapter markers, so Skip Intro shows.
# Made on the Mac with Homebrew's ffmpeg: no downloads.
#
#   scripts/make-demo-library.sh
#   TUNNEL_SELFTEST=library-demo TUNNEL_DEMO="$PWD/testdata/demo" open build/Tunnel.app
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/demo"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }

rm -rf "$OUT"
mkdir -p "$OUT/art" "$OUT/Films" "$OUT/Shows"
swift "$ROOT/scripts/demo-art.swift" "$OUT/art"

clip() { # clip <picture> <seconds> <out> [chapters file]
  # A still picture, one frame every two seconds, and quiet Opus sound: a full-length film
  # in a few megabytes, so the library shows real running times.
  local chapters=(-map_chapters -1)
  local inputs=()
  if [ $# -ge 4 ]; then inputs=(-i "$4"); chapters=(-map_chapters 2); fi
  ff -loop 1 -framerate 1/2 -i "$1" -f lavfi -i "anullsrc=r=48000:cl=stereo" ${inputs[@]+"${inputs[@]}"} \
     -map 0:v -map 1:a "${chapters[@]}" -t "$2" -vf "format=yuv420p" \
     -c:v libx264 -preset veryfast -crf 24 -g 150 -c:a libopus -b:a 6k "$3"
}

film() { # film <folder name> <minutes> <title> <year> <certificate> <plot> <genre>...
  local name="$1" minutes="$2" title="$3" year="$4" rating="$5" plot="$6"; shift 6
  local dir="$OUT/Films/$name"
  mkdir -p "$dir"
  cp "$OUT/art/$name-poster.jpg" "$dir/poster.jpg"
  cp "$OUT/art/$name-fanart.jpg" "$dir/fanart.jpg"
  clip "$dir/fanart.jpg" $((minutes * 60)) "$dir/$name.mkv"
  {
    echo '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    echo "<movie>"
    echo "  <title>$title</title>"
    echo "  <year>$year</year>"
    echo "  <plot>$plot</plot>"
    for genre in "$@"; do echo "  <genre>$genre</genre>"; done
    echo "  <mpaa>$rating</mpaa>"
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
cat > "$SHOW/tvshow.nfo" <<'NFO'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<tvshow>
  <title>The Cartographers</title>
  <year>2025</year>
  <plot>Four mapmakers set out to chart the last blank corner of the world, and find it is still being drawn.</plot>
  <genre>Adventure</genre>
  <genre>Drama</genre>
  <mpaa>12</mpaa>
</tvshow>
NFO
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
for name in "Blank Edges" "True North" "The Drowned Road" "Here Be Dragons"; do
  file="$SHOW/Season 1/The Cartographers S01E0$n"
  clip "$SHOW/fanart.jpg" 3000 "$file.mkv" "$OUT/chapters.txt"
  printf '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<episodedetails>\n  <title>%s</title>\n  <season>1</season>\n  <episode>%d</episode>\n</episodedetails>\n' "$name" "$n" > "$file.nfo"
  n=$((n + 1))
done
rm -f "$OUT/chapters.txt"
echo "made the demo library in $OUT"
