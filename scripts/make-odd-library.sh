#!/bin/bash
# Makes testdata/odd: a small library of films no other test library has, to see that no page comes apart (TUNNEL_PROBE=layout):
# very wide, old square and upright pictures, without artwork or with artwork of the wrong shape, names and stories far too
# long, a film nothing is known about, a series with a name as long, and a show with many seasons. A few seconds, with the Mac's own ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}" to=testdata/odd
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
rm -rf "$to"; mkdir -p "$to/Films" "$to/Shows"
film() { # name, size, minutes: a still picture, one every two seconds
  mkdir -p "$to/Films/$1"
  ff -f lavfi -i "testsrc2=s=$2" -frames:v 1 "$to/$1.png"
  ff -loop 1 -framerate 1/2 -i "$to/$1.png" -f lavfi -i "anullsrc=r=48000:cl=stereo" -t $(($3 * 60)) -vf format=yuv420p \
     -c:v libx264 -preset veryfast -crf 26 -g 150 -c:a libopus -b:a 6k "$to/Films/$1/$1.mkv"
  rm "$to/$1.png"
}
picture() { ff -f lavfi -i "gradients=s=$2:c0=$3:c1=$4:x0=0:y0=0:x1=${2%x*}:y1=${2#*x}:d=1" -frames:v 1 "$to/$1"; } # file, size, colours
lettering() { ff -f lavfi -i "color=white:s=$2,format=rgba,geq=r=255:g=255:b=255:a='255*lt(mod(X,40),24)'" -frames:v 1 "$to/$1"; } # file, size: white bars
long="An Extraordinarily Long and Winding Title about the Lighthouse Keeper's Second Cousin and What They Found beneath the Harbour"
story="Nobody in the village can say when the first letter came, only that it was written in a hand none of them knew and that it asked, very politely, for the return of a small brass key. "
nfo() { # folder, title, year, rating, how often the story is told, genres and people
  local plot=""; for ((n = 0; n < $5; n++)); do plot+="$story"; done
  printf '<movie><title>%s</title><year>%s</year><mpaa>%s</mpaa><plot>%s</plot>%s</movie>\n' "$2" "$3" "$4" "$plot" "$6" > "$to/Films/$1/movie.nfo"
}
people=""; for n in 1 2 3 4 5 6 7 8 9 10 11 12; do people+="<actor><name>Maximiliana Featherstonehaugh-Cholmondeley $n</name><role>The Assistant Deputy Harbourmaster of Lower Saltmarsh</role></actor>"; done
film "Wide Horizon (2016)" 1920x804 110 &
film "Wider Still (1959)" 2560x926 200 &
film "Square Peg (1954)" 960x720 84 &
film "Upright (2021)" 720x1280 12 &
film "X" 640x360 1 &
film "Long Title (2019)" 1920x1080 245 &
film "Wrong Shapes (2018)" 1920x1080 99 &
film "Tall Letters (2017)" 1920x804 99 &
wait
nfo "Long Title (2019)" "$long" 2019 "US:PG-13" 6 "<genre>Science Fiction</genre><genre>Historical Romance</genre><genre>Documentary</genre><genre>Adventure</genre><director>Bartholomew Worthington-Smythe the Younger</director><director>Wilhelmina Abernathy-Fortescue</director><director>Ada Quill</director>$people"
series="<set><name>The Extraordinarily Long and Winding Adventures of the Lighthouse Keeper's Second Cousin</name></set>"
nfo "Wrong Shapes (2018)" "Wrong Shapes" 2018 "US:R" 4 "<genre>Drama</genre>$series"
nfo "Tall Letters (2017)" "Tall Letters" 2017 "US:R" 4 "<genre>Drama</genre>$series"
picture "Films/Wrong Shapes (2018)/poster.jpg" 1600x600 0x802040 0x204080
picture "Films/Wrong Shapes (2018)/fanart.jpg" 700x1400 0x208040 0x802080
lettering "Films/Wrong Shapes (2018)/clearlogo.png" 2400x120
picture "Films/Tall Letters (2017)/poster.jpg" 500x2000 0x806020 0x104060
picture "Films/Tall Letters (2017)/fanart.jpg" 3000x700 0x603080 0x208060
lettering "Films/Tall Letters (2017)/clearlogo.png" 500x480
show="$to/Shows/The Long Goodbye to the Little Railway"
episode() { mkdir -p "$show/Season $1"; ln "$to/Films/$2" "$show/Season $1/The Long Goodbye to the Little Railway S$(printf %02d "$1")E$(printf %02d "$3").mkv"; }
for n in $(seq 1 16); do episode "$n" "Wide Horizon (2016)/Wide Horizon (2016).mkv" 1; done
episode 1 "Square Peg (1954)/Square Peg (1954).mkv" 2; episode 1 "Upright (2021)/Upright (2021).mkv" 3
printf '<tvshow><title>The Long Goodbye to the Little Railway</title><year>2001</year><plot>%s%s</plot><mpaa>TV-MA</mpaa>%s</tvshow>\n' "$story" "$story" "$people" > "$show/tvshow.nfo"
echo "Made $to ($(du -sh "$to" | cut -f1 | tr -d ' '))"
