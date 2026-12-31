# The demos themselves, for scripts/make-demos.sh: what each shows, where the camera goes and what the pointer does.
DEMOS="skip said pause credits next first chapters chapters_phone make library library_phone sound lips sync speed library_home library_lists library_mine library_series library_artwork fireside"
FAMOUS="famous_library famous_library_phone famous_shelf famous_colours famous_lists famous_mine famous_stills"
GUIDES="folder external_drive google_drive dropbox onedrive icloud_drive box proton_drive nas server web_link names shelf versions tv"

# ---------- The moments of an evening: small on the page, so the camera goes close ----------

# Skip Intro. The app's own click lands at 2.75 s of its pictures, which wait for the pointer here.
skip() {
  demo $HOMEPAGE/skip 1280 720 27 none 3.0 no '{ "size": 1.2, "frames": "@/skip", "fps": 30, "length": 6.6,
    "time": [[0, 1.25], [3.6, 2.74], [3.61, 2.76], [6.6, 4.7]],
    "camera": [[0.5, 900, 460, 1.55], [2.5, 1040, 560, 2.7], [3.7, 1040, 560, 2.7], [5.6, 900, 440, 1.5]],
    "focus": [[1.0, 3.9, 1020, 553, 142, 44, 22, 0.52]],
    "pointer": [[0.9, 760, 380], [2.9, 1096, 580], [4.3, 1096, 580], [5.2, 960, 500]], "clicks": [3.6] }'
}

# W: what did they say? The words come back as subtitles, and it steps back ten seconds.
said() {
  demo $HOMEPAGE/said 1280 720 29 none 4.6 no '{ "frames": "@/said", "fps": 24, "length": 8,
    "time": [[0, 2.4]],
    "camera": [[0.8, 590, 270, 1.37], [4.2, 640, 300, 1.52], [6.2, 640, 300, 1.52], [7.8, 590, 270, 1.37]],
    "keys": [[1.6, "W", 0.87, 0.76]] }'
}

# The space bar, and after a few seconds the pause screen with the story and the cast.
pause() {
  demo $HOMEPAGE/pause 1280 720 27 none 5.2 no '{ "fps": 30, "points": 1600, "width": 1600, "height": 900, "length": 7.4,
    "time": [[0, 0.41], [0.7, 0.42], [2.2, 1.9], [2.21, 6.4], [7.4, 10.6]],
    "camera": [[1.6, 800, 450, 1.0], [4.4, 440, 474, 1.6], [7.4, 440, 474, 1.66]],
    "keys": [[0.75, "space", 0.5, 0.64]] }' site/assets/library/pause.mp4
}

# Skip to Scene, in the credits of a film with one more scene to come.
credits() {
  demo $HOMEPAGE/credits 1280 720 29 none 3.4 no '{ "size": 1.2, "frames": "@/credits", "fps": 24, "length": 8,
    "time": [[0, 0.7]],
    "camera": [[0.4, 860, 270, 1.37], [2.6, 1010, 380, 2.4], [4.3, 1010, 380, 2.4], [5.6, 640, 267, 1.37]],
    "focus": [[0.9, 4.15, 926, 330, 244, 84, 24, 0.5]],
    "pointer": [[0.9, 790, 250], [3.0, 1108, 397], [4.4, 1108, 397], [5.2, 1010, 320]], "clicks": [3.85] }'
}

# Up Next: the next episode's button fills by itself, or a click starts it at once.
next() {
  [ -f "$FRAMES/next/frame-0400.jpg" ] || ff -ss 1.2 -t 4 -i "testdata/open-films/Caminandes S01E03 Llamigos.mp4" -an -vf scale=2560:-2:flags=lanczos -q:v 2 -start_number 312 "$FRAMES/next/frame-%04d.jpg"
  demo $HOMEPAGE/next 1280 720 27 none 3.0 no '{ "size": 1.2, "frames": "@/next", "fps": 24, "length": 8,
    "time": [[0, 2.5], [3.8, 6.3], [3.81, 13.01], [8, 17]],
    "camera": [[0.4, 860, 440, 1.4], [2.6, 1000, 560, 2.4], [3.75, 1000, 560, 2.4], [3.8, 640, 360, 1.08], [8, 640, 360, 1.0]],
    "focus": [[0.8, 4.0, 968, 522, 200, 82, 24, 0.5]],
    "pointer": [[0.9, 780, 400], [2.9, 1076, 578], [3.9, 1076, 578]], "clicks": [3.7], "dip": [[3.8, 0.7]] }'
}

# ---------- The big ones ----------

# The player as it is: the pointer comes in, the controls come up, and both go again.
first() {
  demo $HOMEPAGE/first 1600 670 26 0 2 yes '{ "size": 0.72, "frames": "@/first", "fps": 24, "length": 12,
    "camera": [[0, 640, 268, 1.0], [0.8, 640, 268, 1.0], [4.5, 640, 300, 1.05], [7, 640, 300, 1.05], [11, 640, 268, 1.0]],
    "pointer": [[0.6, 900, 250], [1.9, 742, 330], [6.2, 742, 330], [8.4, 700, 372], [9.6, 700, 372]] }'
}

# Chapters: the pointer goes along the timeline (as the app had it: from 14 to 66 hundredths of a line from 379.5 to 800.5, at 475).
CHAPTERS='"size": 0.72, "frames": "@/chapters", "fps": 24, "length": 12,
    "focus": [[1.6, 9.0, 300, 250, 640, 270, 40, 0.34]],
    "pointer": [[1.0, 700, 241], [1.9, 438.4, 475, 0.9, 1], [2.1, 438.4, 475], [8.4, 657.4, 475, 6.3, 1], [8.5, 657.4, 475], [9.4, 747.4, 325, 0.9, 1]]'
chapters() {
  demo $HOMEPAGE/chapters 1600 670 27 0 5 yes "{ $CHAPTERS,
    \"camera\": [[0.9, 640, 268, 1.0], [3.0, 610, 400, 1.42], [8.6, 640, 400, 1.42], [10.8, 640, 268, 1.0]] }"
}
chapters_phone() {
  demo $HOMEPAGE/chapters-phone 840 620 28 0 5 yes "{ $CHAPTERS,
    \"camera\": [[0.9, 560, 268, 1.8], [3.0, 560, 380, 2.0], [8.6, 620, 380, 2.0], [10.8, 560, 268, 1.8]] }"
}

# Make Subtitles in English: the panel, the row, and the film in the viewer's language.
make() {
  demo $HOMEPAGE/make 1600 900 26 0 7 yes '{ "size": 0.78, "frames": "@/make", "fps": 30, "length": 10.2,
    "camera": [[0.7, 640, 360, 1.0], [2.6, 930, 470, 1.62], [4.9, 930, 470, 1.62], [6.6, 640, 400, 1.2], [8.4, 640, 400, 1.2], [9.8, 640, 360, 1.0]],
    "focus": [[1.9, 5.9, 704, 278, 566, 340, 22, 0.36]],
    "pointer": [[0.9, 830, 450], [1.85, 1017, 659], [2.2, 1017, 659], [2.8, 1124, 503], [5.3, 1124, 503], [6.2, 944, 490]], "clicks": [1.97, 2.97] }'
}

# The library: posters open under the pointer, and one opens its page. (Its own window, recorded by
# scripts/make-library-pictures.sh stories, like the three for What's New below; places are points of it, 1180 wide.)
LIBRARY='"fps": 30, "points": 1180, "width": 2360, "height": 1520, "size": 0.75, "length": 13,
    "focus": [[0.9, 2.8, 764, 82, 403, 362, 14, 0.42], [3.4, 7.1, 764, 385, 403, 362, 14, 0.42], [7.8, 9.0, 612, 82, 403, 362, 14, 0.42]],
    "pointer": [[0.2, 760, 470], [0.7, 1044, 300], [2.4, 1044, 300], [3.1, 1044, 580], [6.8, 1044, 580], [7.5, 850, 290], [8.1, 850, 290], [8.85, 977, 408], [9.9, 977, 408], [11.3, 236, 27], [11.7, 236, 27]],
    "clicks": [9.0, 11.42]'
library() {
  demo $HOMEPAGE/library 1600 988 27 0 2.2 yes "{ $LIBRARY,
    \"camera\": [[0.2, 590, 366, 1.0], [1.4, 850, 300, 1.3], [2.5, 850, 300, 1.3], [3.7, 850, 510, 1.3], [6.8, 850, 510, 1.3], [8.0, 800, 300, 1.3], [8.9, 800, 300, 1.3], [9.9, 590, 366, 1.0]] }" build/demos/window/story-posters.mp4
}
library_phone() {
  demo $HOMEPAGE/library-phone 1010 900 27 0 2.2 yes "{ $LIBRARY,
    \"camera\": [[0.2, 808, 391, 1.5], [1.4, 960, 265, 1.95], [2.5, 960, 265, 1.95], [3.7, 960, 560, 1.95], [6.8, 960, 560, 1.95], [8.0, 814, 265, 1.95], [8.9, 814, 265, 1.95], [9.9, 472, 380, 1.42], [12.4, 808, 391, 1.5]] }" build/demos/window/story-posters.mp4
}

# ---------- For What's New alone ----------

STORY='"fps": 30, "points": 1180, "width": 2360, "height": 1520, "size": 0.8'

# 1.9: Home in its films' colours, a card that opens; filters and orders; and My List with Genres.
library_home() {
  demo site/assets/player/library-home 1600 1030 27 0 6.4 yes "{ $STORY, \"length\": 14.6,
    \"camera\": [[7.4, 590, 380, 1.0], [9.2, 640, 520, 1.32], [11.7, 640, 520, 1.32], [13.2, 590, 380, 1.0]],
    \"focus\": [[9.2, 12.0, 454, 359, 450, 388, 14, 0.4]],
    \"pointer\": [[0.6, 640, 500], [2.2, 905, 400], [3.9, 905, 400], [4.9, 974, 397], [7.2, 974, 397], [8.8, 678, 640], [11.9, 678, 640], [13.2, 640, 500]], \"clicks\": [2.7, 5.5] }" build/demos/window/story-home.mp4
}
library_lists() {
  demo site/assets/player/library-lists 1600 1030 27 0 3.4 yes "{ $STORY, \"length\": 11.6,
    \"camera\": [[0.4, 590, 380, 1.0], [1.7, 560, 240, 1.4], [4.7, 560, 240, 1.4], [5.9, 800, 240, 1.4], [7.9, 800, 240, 1.4], [9.2, 590, 380, 1.0]],
    \"focus\": [[1.7, 4.7, 323, 54, 404, 220, 14, 0.4], [6.0, 7.9, 883, 54, 268, 248, 14, 0.4]],
    \"pointer\": [[0.5, 640, 480], [1.5, 366, 72], [2.1, 366, 72], [2.8, 392, 119], [3.2, 392, 119], [3.75, 392, 153], [4.05, 392, 153], [4.7, 800, 400], [4.9, 800, 400], [5.75, 1110, 72], [6.2, 1110, 72], [6.95, 945, 184], [7.25, 945, 184], [7.85, 800, 400], [8.3, 800, 400], [10.2, 640, 480]],
    \"clicks\": [1.57, 2.92, 3.84, 4.75, 5.81, 7.02, 7.93] }" build/demos/window/story-lists.mp4
}
library_mine() {
  demo site/assets/player/library-mine 1600 1030 27 0 2.6 yes "{ $STORY, \"length\": 12,
    \"camera\": [[0.2, 590, 380, 1.0], [1.4, 560, 390, 1.4], [2.4, 560, 390, 1.4], [3.5, 590, 380, 1.0]],
    \"pointer\": [[0.3, 820, 560], [1.6, 612, 422], [2.4, 612, 422], [3.25, 80, 243], [4.0, 80, 243], [5.2, 385, 184], [6.4, 385, 184], [7.55, 80, 210], [8.5, 80, 210], [10.4, 820, 560]], \"clicks\": [1.69, 3.31, 5.32, 7.66] }" build/demos/window/story-mine.mp4
}

# 1.11: a series in order; and another poster and wide picture. (The guide "Versions, extras and series" shows a picture of each.)
library_series() {
  demo site/assets/player/library-series 1600 1030 27 0 7.6 yes "{ $STORY, \"length\": 11,
    \"camera\": [[0.2, 590, 380, 1.0], [1.5, 800, 500, 1.4], [2.45, 800, 500, 1.4], [3.7, 590, 380, 1.0]],
    \"pointer\": [[0.3, 640, 430], [1.7, 913, 562], [2.6, 913, 562], [4.2, 760, 430], [9.4, 760, 430], [10.4, 640, 430]], \"clicks\": [2.42] }" build/demos/window/story-series.mp4
  ff -ss 7.6 -i site/assets/player/library-series.mp4 -frames:v 1 -vf scale=1200:-2:flags=lanczos:in_color_matrix=bt709:in_range=tv:out_color_matrix=bt601:out_range=pc,format=yuvj420p -q:v 3 $GUIDE/series-1.jpg
}
library_artwork() {
  demo site/assets/player/library-artwork 1600 1030 27 0 10.6 yes "{ $STORY, \"length\": 12.6,
    \"camera\": [[0.2, 590, 380, 1.0], [1.4, 590, 400, 1.3], [8.9, 590, 400, 1.3], [10.2, 590, 380, 1.0]],
    \"pointer\": [[0.3, 760, 330], [1.6, 590, 534], [2.7, 590, 534], [3.9, 869, 144], [4.8, 869, 144], [6.0, 590, 439], [7.4, 590, 439], [8.7, 892, 630], [9.5, 892, 630], [11.2, 760, 330]], \"clicks\": [2.0, 4.45, 6.68, 9.12] }" build/demos/window/story-artwork.mp4
  ff -ss 2.5 -i site/assets/player/library-artwork.mp4 -frames:v 1 -vf scale=1200:-2:flags=lanczos:in_color_matrix=bt709:in_range=tv:out_color_matrix=bt601:out_range=pc,format=yuvj420p -q:v 3 $GUIDE/artwork-1.jpg
}

# 1.10: Dialogue Boost, Medium and then High, and Night Mode; and the sound a little later with Lip Sync.
sound() {
  demo site/assets/player/sound 1600 900 26 0 6.7 yes '{ "size": 0.78, "frames": "@/sound", "fps": 30, "length": 10.2,
    "camera": [[0.7, 640, 360, 1.0], [2.6, 930, 450, 1.66], [7.1, 930, 450, 1.66], [8.8, 640, 360, 1.0]],
    "focus": [[1.9, 7.6, 704, 278, 566, 340, 22, 0.36]],
    "pointer": [[0.9, 830, 450], [1.85, 1017, 659], [2.2, 1017, 659], [3.2, 862, 438], [3.7, 862, 438], [4.4, 926, 438], [4.9, 926, 438], [5.7, 942, 482], [6.9, 942, 482], [7.9, 800, 400]], "clicks": [1.97, 3.47, 4.67, 5.97] }'
}
lips() {
  demo site/assets/player/lips 1600 900 26 0 5.8 yes '{ "size": 0.78, "frames": "@/lips", "fps": 30, "length": 10.2,
    "camera": [[0.7, 640, 360, 1.0], [2.6, 930, 450, 1.66], [7.1, 930, 450, 1.66], [8.8, 640, 360, 1.0]],
    "focus": [[1.9, 7.6, 704, 278, 566, 340, 22, 0.36]],
    "pointer": [[0.9, 830, 450], [1.85, 1017, 659], [2.2, 1017, 659], [3.2, 937, 550], [6.6, 937, 550], [7.7, 800, 420]], "clicks": [1.97, 3.47, 4.07, 4.67] }'
}

# Sync to the Speech: subtitles that come too early, back in step.
sync() {
  demo site/assets/player/sync 1600 900 26 0 7 yes '{ "size": 0.78, "frames": "@/sync", "fps": 30, "length": 10.2,
    "camera": [[0.7, 640, 360, 1.0], [2.6, 930, 470, 1.62], [4.6, 930, 470, 1.62], [6.3, 640, 400, 1.2], [8.4, 640, 400, 1.2], [9.8, 640, 360, 1.0]],
    "focus": [[1.9, 5.5, 704, 278, 566, 340, 22, 0.36]],
    "pointer": [[0.9, 830, 450], [1.85, 1017, 659], [2.2, 1017, 659], [2.8, 1112, 473], [4.8, 1112, 473], [5.7, 944, 460]], "clicks": [1.97, 2.97] }'
}

# The row of speeds: one and a half, and the film runs faster.
speed() {
  demo site/assets/player/speed 1440 810 31 0 3.2 yes '{ "size": 0.78, "frames": "@/speed", "fps": 24, "length": 11,
    "camera": [[0.6, 640, 360, 1.0], [2.4, 950, 560, 1.8], [4.0, 950, 560, 1.8], [6.0, 640, 360, 1.0]],
    "focus": [[1.9, 4.1, 772, 544, 394, 150, 20, 0.36]],
    "pointer": [[0.9, 830, 420], [1.9, 969, 659], [2.5, 969, 659], [3.3, 1062, 588], [4.0, 1062, 588], [5.0, 960, 470]], "clicks": [2.02, 3.47] }'
}

# ---------- For the guides: the app's own window, recorded by scripts/make-library-pictures.sh guides ----------

# Every one begins with the button at the foot of the sidebar and a card on the page Add Films and Shows. Places are points of
# the window, which is 1180 wide; a recording's own moments (when the page came, and what came next) are the numbers beside it.
WINDOW='"fps": 30, "points": 1180, "width": 2360, "height": 1520, "size": 0.8'
WHOLE='590, 380, 1.0' BUTTON='300, 560, 1.6'
GUIDE=site/assets/guides
adding() { # adding <name> <length> <still> <card x> <card y> <the page came> <what's next came> <the rest of time> <of the camera> <of focus> <of the pointer> <of the clicks>
  local cx=$(($4 + 143)) cy=$(($5 + 41))
  demo "$GUIDE/$1" 1600 1030 27 0 "$3" yes "{ $WINDOW, \"length\": $2,
    \"time\": [[0, 0.1], [2.0, $(echo "$6 - 0.1" | bc)], [5.0, $(echo "$7 - 0.1" | bc)]$8],
    \"camera\": [[0.7, $WHOLE], [1.75, $BUTTON], [2.4, $BUTTON], [4.1, $cx, $cy, 1.5], [5.1, $cx, $cy, 1.5]$9],
    \"focus\": [[1.0, 2.1, 8, 718, 196, 28, 8, 0.45], [3.3, 5.0, $4, $5, 286, 81, 18, 0.45]${10}],
    \"pointer\": [[0.6, 560, 430], [1.75, 112, 734], [2.4, 112, 734], [3.9, $((cx + 40)), $((cy + 8))], [5.2, $((cx + 40)), $((cy + 8))]${11}],
    \"clicks\": [1.95, 4.95${12}] }" "build/demos/window/guide-$RECORDING.mp4"
}

# A service: its steps tick themselves off as its app and its folder arrive, and then there's a folder to choose.
service() { # service <name> <card x> <card y> <the page came> <its steps came> <its app came, or none> <its folder came> <Choose a Folder's y>
  local middle=", [7.0, $(echo "$5 + 2.2" | bc)]"; [ "$6" = none ] || middle=", [7.0, $(echo "$6 - 0.1" | bc)]"
  RECORDING="$1" adding "$1" 13.4 10.1 "$2" "$3" "$4" "$5" "$middle, [8.8, $(echo "$7 - 0.1" | bc)], [13.4, $(echo "e = $7 + 4.1; if (e > 13.9) e = 13.9; e" | bc)]" \
    ", [6.4, 590, 380, 1.45], [11.3, 590, 380, 1.45], [12.8, $WHOLE]" ", [9.5, 11.1, 688, $(($8 - 14)), 136, 28, 14, 0.15]" \
    ", [6.4, 895, 520], [9.3, 895, 520], [10.2, 806, $(($8 + 7))], [11.4, 806, $(($8 + 7))], [12.6, 560, 430]" ", 10.75"
  steps "$1" 4.2 10.0
}
google_drive() { service google-drive 252 313 1.53 4.57 7.90 9.90 413; }
onedrive() { service onedrive 553 313 1.47 4.57 7.75 9.80 413; }
dropbox() { service dropbox 854 313 1.53 4.50 7.75 9.80 413; }
icloud_drive() { service icloud-drive 252 409 1.50 4.60 none 9.67 378; }
box() { service box 553 409 1.50 4.63 7.75 9.83 413; }
proton_drive() { service proton-drive 854 409 1.45 4.50 none 11.90 405; }

# A folder, or a drive by its name: and there are the films.
films_from() { # films_from <name> <card x> <card y>
  RECORDING=folder adding "$1" 11 7.5 "$2" "$3" 1.5 5.90 ", [11, 11.9]" ", [6.6, $WHOLE]" "" ", [6.6, 640, 560], [9.4, 640, 560], [10.4, 560, 430]" ""
  steps "$1" 1.3 4.2
}
folder() { films_from folder 252 177; }
external_drive() { films_from external-drive 553 177; mv $GUIDE/external-drive-2.jpg $GUIDE/external-drive-1.jpg; }

# A NAS, found on the network by itself.
nas() {
  RECORDING=nas adding nas 11.4 7.6 252 545 1.53 4.63 ", [8.0, 7.55], [11.4, 10.9]" ", [6.4, 590, 380, 1.45], [9.8, 590, 380, 1.45], [10.8, $WHOLE]" \
    ", [6.9, 8.3, 738, 338, 86, 31, 15, 0.15]" ", [6.2, 700, 430], [6.6, 700, 430], [7.5, 806, 364], [9.2, 806, 364], [10.7, 560, 430]" ", 8.0"
  steps nas 4.2 7.3
}

# A server: its address, a name and a password, and the folder with the films.
server() {
  RECORDING=server adding server 17.4 13.6 553 545 1.53 4.60 ", [9.05, 8.6], [11.5, 10.85], [13.65, 12.85], [17.4, 17.03]" ", [6.4, 590, 380, 1.45], [13.7, 590, 380, 1.45], [15.0, $WHOLE]" \
    ", [6.2, 9.0, 346, 342, 488, 76, 12, 0.18], [12.9, 13.75, 704, 546, 122, 28, 14, 0.15]" \
    ", [6.4, 895, 520], [7.8, 895, 520], [8.6, 796, 499], [9.4, 796, 499], [10.9, 470, 313], [11.8, 470, 313], [13.1, 776, 568], [14.2, 776, 568], [15.8, 1010, 230]" ", 9.05, 11.5, 13.65"
  steps server 4.2 8.3 13.0
}

# The film from a link: the window that asks for it.
web_link() {
  demo $GUIDE/web-link 1280 824 26 0 5.6 yes "{ $WINDOW, \"length\": 9,
    \"time\": [[0, 0.3], [1.2, 1.05], [5.2, 5.05], [9, 7.9]],
    \"camera\": [[0.8, $WHOLE], [2.4, 833, 317, 1.75], [6.9, 833, 317, 1.75], [8.4, $WHOLE]],
    \"focus\": [[2.0, 6.6, 590, 190, 500, 236, 16, 0.45]],
    \"pointer\": [[1.0, 914, 472], [4.2, 914, 472], [5.3, 1040, 391], [6.7, 1040, 391], [8.0, 914, 472]], \"clicks\": [6.0] }" build/demos/window/guide-link.mp4
  steps web-link 5.0
}

# Names Tunnel couldn't place: its guess, and a yes.
names() {
  demo $GUIDE/names 1600 1030 27 0 3.6 yes "{ $WINDOW, \"length\": 13,
    \"camera\": [[1.4, $WHOLE], [2.9, 690, 290, 1.3], [4.7, 690, 290, 1.3], [5.9, 690, 560, 1.3], [7.5, 690, 560, 1.3], [8.7, $WHOLE]],
    \"focus\": [[2.6, 4.7, 252, 144, 888, 180, 14, 0.4], [5.1, 7.3, 252, 536, 888, 180, 14, 0.4]],
    \"pointer\": [[0.2, 470, 457], [1.1, 125, 278], [1.7, 125, 278], [3.2, 480, 297], [4.7, 480, 297], [5.6, 480, 689], [6.7, 480, 689], [8.4, 103, 150], [9.2, 103, 150], [10.6, 590, 457]], \"clicks\": [1.25, 4.3, 6.05, 8.8] }" build/demos/window/guide-names.mp4
  steps names 3.4
}

# A film that lives in the cloud, on the shelf with the rest: the mark on its poster, and its name when the poster opens. (One picture.)
shelf() {
  demo $GUIDE/shelf 1600 1030 24 none 2.6 no "{ $WINDOW, \"length\": 3.4, \"time\": [[0, 7.0]], \"camera\": [[0, 860, 270, 1.7]],
    \"focus\": [[0, 9, 763, 82, 404, 362, 14, 0.35]], \"pointer\": [[0, 1000, 220]] }" build/demos/window/guide-cloud.mp4
  steps shelf 2.6; mv $GUIDE/shelf-1.jpg $GUIDE/google-drive-3.jpg; rm $GUIDE/shelf.mp4 $GUIDE/shelf-still.jpg
}

# One film in three files: the menu beside Play, and further down what came with it. What's New shows it too.
versions() {
  demo $GUIDE/versions 1600 1030 27 0 3.2 yes "{ $WINDOW, \"length\": 11.6,
    \"camera\": [[0.2, $WHOLE], [1.5, 640, 470, 1.45], [4.4, 640, 470, 1.45], [5.6, $WHOLE]],
    \"focus\": [[1.9, 4.3, 536, 450, 402, 166, 14, 0.35]],
    \"pointer\": [[0.3, 760, 330], [1.45, 580, 422], [2.0, 580, 422], [2.7, 692, 580], [3.1, 692, 580], [3.8, 692, 482], [4.7, 692, 482], [6.0, 800, 420], [9.6, 800, 420], [10.8, 760, 330]], \"clicks\": [1.72, 4.38] }" build/demos/window/story-versions.mp4
  steps versions 3.2
}

# The TV button, and the Mac as the remote control. (The TV is a pretend one: what's on this window is what a real one gives.) What's New shows it too.
# A film goes to the TV and comes back: with Spring for Help and What's New, with Charge's fireside for the home page.
fireside() { to_tv $HOMEPAGE/tv story-fireside; }
tv() { to_tv $GUIDE/tv story-tv; steps tv 1.5 5.2; }
to_tv() {
  demo "$1" 1600 670 26 0 5.2 yes '{ "fps": 30, "points": 1280, "width": 2560, "height": 1072, "size": 0.8, "length": 12.4,
    "camera": [[0.6, 640, 268, 1.0], [1.8, 860, 370, 1.5], [2.5, 860, 370, 1.5], [3.6, 480, 220, 1.35], [6.4, 480, 220, 1.35], [7.6, 640, 268, 1.0]],
    "pointer": [[0.5, 760, 300], [1.75, 1017, 474], [2.6, 1017, 474], [4.6, 420, 330], [6.9, 420, 330], [7.9, 175, 297], [8.8, 175, 297], [10.4, 760, 300]], "clicks": [2.33, 8.4] }' "build/demos/window/$2.mp4"
}

# ---------- With real films' posters: for tunnellabs.online alone, never for GitHub (D134) ----------

# Out of the recordings scripts/make-library-pictures.sh famous makes. Each takes the place of a made-up one with the same name when
# the website is published (scripts/publish-site.sh), so both must show the same thing in the same order of size.
REAL=site-films/assets
POSTERS='"fps": 30, "points": 1180, "width": 2360, "height": 1520, "size": 0.75, "length": 13.2,
    "focus": [[0.9, 3.2, 764, 82, 403, 362, 14, 0.42], [3.95, 6.75, 378, 385, 403, 362, 14, 0.42]],
    "pointer": [[0.2, 760, 470], [0.7, 1044, 300], [3.1, 1044, 300], [3.65, 579, 590], [5.4, 579, 590], [6.3, 743, 709], [7.6, 743, 709], [9.7, 236, 27], [10.5, 236, 27], [12.4, 760, 470]],
    "clicks": [6.82, 10.2]'
famous_library() {
  demo $REAL/home/library 1600 988 28 0 2.6 yes "{ $POSTERS,
    \"camera\": [[0.2, 590, 366, 1.0], [1.4, 850, 300, 1.3], [3.0, 850, 300, 1.3], [4.3, 590, 510, 1.3], [6.8, 590, 510, 1.3], [8.0, 590, 366, 1.0]] }" build/demos/window/famous-posters.mp4
}
famous_library_phone() {
  demo $REAL/home/library-phone 1010 900 28 0 2.6 yes "{ $POSTERS,
    \"camera\": [[0.2, 808, 391, 1.5], [1.4, 960, 265, 1.95], [3.0, 960, 265, 1.95], [4.3, 579, 566, 1.95], [6.8, 579, 566, 1.95], [8.0, 520, 330, 1.42], [11.0, 520, 330, 1.42], [12.6, 808, 391, 1.5]] }" build/demos/window/famous-posters.mp4
}

# Home, a film's page, and its series.
famous_shelf() {
  demo $REAL/home/shelf 1600 1030 28 0 0.6 yes "{ $STORY, \"length\": 17.4,
    \"time\": [[0, 0.1], [4.0, 4.1], [4.01, 5.2], [12.6, 13.8], [12.61, 15.2], [17.4, 20.0]],
    \"camera\": [[6.2, 590, 380, 1.0]],
    \"pointer\": [[0.4, 800, 560], [1.6, 1087, 400], [2.6, 1087, 400], [4.4, 700, 470], [5.4, 380, 508], [7.2, 380, 508], [8.4, 905, 543], [10.9, 905, 543], [12.4, 760, 430], [16.6, 800, 560]], \"clicks\": [1.76, 6.8, 10.1] }" build/demos/window/famous-home.mp4
}

# For What's New and Help: Home in its films' colours, filters and orders, My List and Genres.
famous_colours() {
  demo $REAL/player/library-home 1600 1030 28 0 6.4 yes "{ $STORY, \"length\": 14.6,
    \"camera\": [[7.6, 590, 380, 1.0], [9.4, 640, 440, 1.32], [11.8, 640, 440, 1.32], [13.2, 590, 380, 1.0]],
    \"focus\": [[9.4, 12.1, 454, 243, 450, 402, 14, 0.4]],
    \"pointer\": [[0.5, 640, 500], [1.5, 927, 403], [3.4, 927, 403], [4.3, 1075, 397], [7.2, 1075, 397], [8.9, 678, 445], [12.0, 678, 445], [13.3, 640, 500]], \"clicks\": [1.78, 4.75] }" build/demos/window/famous-colours.mp4
}
famous_lists() {
  demo $REAL/player/library-lists 1600 1030 28 0 3.4 yes "{ $STORY, \"length\": 11.6,
    \"camera\": [[0.4, 590, 380, 1.0], [1.7, 560, 250, 1.4], [4.7, 560, 250, 1.4], [5.9, 800, 250, 1.4], [8.0, 800, 250, 1.4], [9.3, 590, 380, 1.0]],
    \"focus\": [[1.7, 4.8, 323, 54, 404, 322, 14, 0.4], [6.05, 8.0, 883, 54, 268, 248, 14, 0.4]],
    \"pointer\": [[0.5, 640, 480], [1.4, 366, 72], [2.0, 366, 72], [2.75, 392, 119], [3.15, 392, 119], [3.72, 392, 284], [4.1, 392, 284], [4.7, 800, 430], [4.9, 800, 430], [5.7, 1110, 72], [6.2, 1110, 72], [6.95, 945, 184], [7.35, 945, 184], [7.95, 800, 430], [8.4, 800, 430], [10.2, 640, 480]],
    \"clicks\": [1.5, 2.88, 3.82, 4.78, 5.8, 7.06, 8.02] }" build/demos/window/famous-lists.mp4
}
famous_mine() {
  demo $REAL/player/library-mine 1600 1030 28 0 2.6 yes "{ $STORY, \"length\": 12,
    \"camera\": [[0.2, 590, 380, 1.0], [1.4, 560, 390, 1.4], [2.4, 560, 390, 1.4], [3.5, 590, 380, 1.0]],
    \"pointer\": [[0.3, 820, 560], [1.55, 612, 422], [2.4, 612, 422], [3.2, 80, 243], [4.0, 80, 243], [5.2, 385, 184], [6.4, 385, 184], [7.5, 80, 210], [8.5, 80, 210], [10.4, 820, 560]], \"clicks\": [1.66, 3.32, 5.4, 7.68] }" build/demos/window/famous-mine.mp4
}
# The pictures search engines are shown: Home, the Films page and a film's own.
famous_stills() {
  local shot
  for shot in library-home:2 library-films:4.6 film-page:7; do
    ff -ss "${shot#*:}" -i build/demos/window/famous-pages.mp4 -frames:v 1 -vf scale=1770:-2:flags=lanczos:in_color_matrix=bt709:in_range=tv:out_color_matrix=bt601:out_range=pc,format=yuvj420p -q:v 3 "$REAL/shots/${shot%:*}.jpg"
  done
}
