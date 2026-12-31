#!/bin/bash
# Makes the website's pictures of the library, from the real app's own window: stills in
# site/assets/shots (Home, Films, a film's page, a show's page) and What's New's moving ones in
# site/assets/library, over the demo library of made-up films, and for some Blender Studio's open films
# (scripts/fetch-open-films.sh). Names: shots (stills of Home, a film's page and a show's), keys (with
# Films), away (a drive that's been unplugged), titles, updates, posters, previews, opening, pause, clouds
# (films in a pretend Google Drive), nas (connecting to a made-up one), link (Open Web Link), server (adding a
# folder on a pretend one), unprotected (an FTP server that can't protect its connections), sources (the page with
# every place films can come from) and look (titles that wait for a look). And for Help's pages about places (help/), as big as
# the window really is, in build/demos/window: guide-<service> for the six cloud services, guide-folder, guide-cloud, guide-nas and guide-server;
# and for What's New and the home page, story-posters, story-home, story-lists, story-mine, story-series, story-versions, story-artwork, story-tv and story-fireside;
# scripts/make-demos.sh adds the pointer and the camera. Those work behind other windows: TUNNEL_BEHIND=1 TUNNEL_SLOT=0.
# famous-posters, -home, -pages, -colours, -lists, -mine and -names (or famous, for them all; one after another) are of testdata/famous, the library of
# famous films (scripts/make-famous-library.sh, D134), which has TMDB's real posters: those pictures never go into git.
#
#   scripts/build-app.sh && scripts/make-demo-library.sh && scripts/make-library-pictures.sh [name...]
#
# Works on copies of the app and the demo library on the Mac's own disk, muted, under a test
# identity: never the installed Tunnel or its library. Needs an unlocked screen, macOS's leave to
# see it, to run outside a sandbox, and the Mac left alone for the minute it takes (the window has
# to stay in front for its buttons to have their colours). Homebrew's ffmpeg is used as a tool.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
WORK="${TUNNEL_WORK:-${TMPDIR:-/tmp}/tunnel-library-pictures}"
FILMED="$ROOT/build/library-pictures/$$" # the recordings, which are big, and go once the pictures are made
SHOTS="$ROOT/site/assets/shots" CLIPS="$ROOT/site/assets/library"
ff() { "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@"; }
ONLY=" $* "
want() { [ "$ONLY" = "  " ] || [[ "$ONLY" == *" $1 "* ]]; }
[ "$ONLY" != " guides " ] || ONLY=" guide-folder guide-google-drive guide-onedrive guide-dropbox guide-icloud-drive guide-box guide-proton-drive guide-cloud guide-nas guide-server guide-link guide-names "
[ "$ONLY" != " stories " ] || ONLY=" story-posters story-home story-lists story-mine story-series story-versions story-artwork story-tv story-fireside "
[ "$ONLY" != " famous " ] || ONLY=" famous-posters famous-home famous-pages famous-colours famous-lists famous-mine famous-names "
[ -d testdata/demo/Films ] || { echo "Run scripts/make-demo-library.sh first." >&2; exit 1; }
mkdir -p "$WORK" "$FILMED" "$SHOTS" "$CLIPS"
WORK="$(cd "$WORK" && pwd -P)" # (written the one way: the pretend cloud is known by its path)

rm -rf "$WORK/Tunnel.app"
ditto "${TUNNEL_APP:-build/Tunnel.app}" "$WORK/Tunnel.app"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.tunnel.Tunnel.picture" "$WORK/Tunnel.app/Contents/Info.plist"
codesign --force --deep --options runtime --entitlements app/Tunnel.entitlements --sign - "$WORK/Tunnel.app" 2>/dev/null
rsync -a --delete testdata/demo/Films testdata/demo/Shows "$WORK/Demo/"
[ "$WORK/record-window" -nt scripts/record-window.swift ] || xcrun swiftc -O -suppress-warnings scripts/record-window.swift -o "$WORK/record-window"

trap '[ -z "${APP:-}" ] || kill "$APP" 2>/dev/null || true; [ -z "${FTP:-}" ] || kill "$FTP" 2>/dev/null || true' EXIT

JOBS=()
film() { # film <name> <seconds> <page> <tour>: the window, from the tour's start, in $FILMED/<name>.mov
  for _ in 1 2 3; do
    take "$@"
    [[ " nas link server unprotected sources " != *" $1 "* && "$1" != guide-* && "$1" != story-* && "$1" != famous-* ]] || return 0
    [ -z "${TUNNEL_BEHIND:-}" ] || return 0 # (a rehearsal, behind the other windows)
    grep -q "took the keyboard" "$WORK/$1.log" || return 0
    echo "$1: another window came in front, so it's filmed again" >&2
  done
  echo "$1: leave the Mac alone for a minute, then try again" >&2; exit 1
}

take() {
  local name="$1" seconds="$2" log="$WORK/$1.log"
  env TUNNEL_SELFTEST=library-demo TUNNEL_TEST_VOLUME0=1 TUNNEL_TEST_SPACE="$name" TUNNEL_DEMO="${DEMO:-$WORK/Demo}" TUNNEL_WINDOW="{1180, 760}" \
    TUNNEL_DEMO_PAGE="$3" TUNNEL_DEMO_KEYS="$4" "$WORK/Tunnel.app/Contents/MacOS/Tunnel" > "$log" 2>&1 & APP=$!
  for _ in $(seq 1200); do grep -q "tour: ready" "$log" && break; perl -e 'select(undef, undef, undef, 0.1)'; done
  "$WORK/record-window" "$APP" "$((seconds + 5))" "$FILMED/$name-all.mov" > "$WORK/$name-first.txt"
  kill "$APP"; wait "$APP" 2>/dev/null || true; APP=""
  local from first
  from=$(awk '/^tour: from/ {print $3}' "$log"); first=$(awk '/^first/ {print $2}' "$WORK/$name-first.txt")
  [ -n "$from" ] && [ -n "$first" ] || { echo "$name: nothing was recorded (see $log)" >&2; exit 1; }
  from=$(awk -v from="$from" -v first="$first" 'BEGIN { printf "%.3f", (from > first ? from - first : 0) }')
  ff -ss "$from" -t "$seconds" -i "$FILMED/$name-all.mov" -c copy "$FILMED/$name.mov"
}

still() { # still <name> <recording> <when>: a moment of a recording, for site/assets/shots
  ff -ss "$3" -i "$FILMED/$2.mov" -frames:v 1 -vf "scale=1770:-2:flags=lanczos" -q:v 3 "$SHOTS/$1.jpg"
}

clip() { # clip <name> <seconds> <page> <when its still is> <tour> [crop]: a loop that fades at its ends
  want "$1" || return 0
  local name="$1" seconds="$2" crop="${6:+crop=$6,}"
  film "$name" "$seconds" "$3" "$5"
  { # the pictures are put together while the next one is filmed
  # (macOS sends no more pictures once nothing moves: the last one is held to the end)
  ff -i "$FILMED/$name.mov" -vf "fps=30,tpad=stop_mode=clone:stop_duration=$seconds,trim=duration=$seconds,${crop}scale=1600:-2:flags=lanczos,fade=t=in:d=0.35:color=0x0a0a0c,fade=t=out:st=$((seconds - 1)).65:d=0.35:color=0x0a0a0c,format=yuv420p" \
     -c:v libx264 -preset slow -crf 21 -movflags +faststart -an "$CLIPS/$name.mp4"
  ff -ss 0.6 -i "$CLIPS/$name.mp4" -frames:v 1 -q:v 3 "$CLIPS/$name.jpg"
  ff -ss "$4" -i "$CLIPS/$name.mp4" -frames:v 1 -q:v 3 "$CLIPS/$name-still.jpg"
  } & JOBS+=($!)
}

guide() { # guide <name> <seconds> <tour> [page]: a recording for a guide's film, from Home, at 30 pictures a second
  want "$1" || return 0
  local name="$1" seconds="$2"
  film "$name" "$seconds" "${4:-home}" "$3"
  mkdir -p "$ROOT/build/demos/window"
  ff -i "$FILMED/$name.mov" -vf "fps=30,tpad=stop_mode=clone:stop_duration=$seconds,trim=duration=$seconds,scale=out_color_matrix=bt709,format=yuv420p" \
     -c:v libx264 -preset fast -crf 12 -colorspace bt709 -an "$ROOT/build/demos/window/$name.mp4" & JOBS+=($!)
}

# Home, a film's own page, down to who's in it, and back.
clip titles 11 home 4.5 "wait:2.3 film:Northbound wait:2.4 scroll:330 wait:3.4 scroll:0 wait:1.6 back wait:2"
want shots && film shots 9 home "wait:2.4 film:Northbound wait:2.6 back wait:0.6 show:The_Cartographers wait:3" &&
  still library-home shots 1 && still film-page shots 4.6 && still show-page shots 8.4
# The arrow keys go from poster to poster, Return opens one, Escape goes back.
clip keys 9 movies 2.4 "wait:0.9 right wait:0.3 right wait:0.25 right wait:0.25 down wait:0.5 left wait:0.6 enter wait:1.2 escape wait:0.8 left wait:2"
want keys && still library-films keys 0.5
# Two of the films are on a drive (a disk image, of 2 TB but nearly empty) that's pulled out like a cable: the
# app plugs it in, unplugs it and asks for one of them (TUNNEL_DEMO_AWAY), which takes it a while.
if want away; then
  if [ ! -f "$WORK/Archive.sparseimage" ]; then
    hdiutil create -quiet -size 1863g -type SPARSE -fs APFS -volname "Film Archive" "$WORK/Archive.sparseimage"
    drive=$(hdiutil attach -nobrowse "$WORK/Archive.sparseimage" | awk -F'\t' '/Volumes/ {print $NF}')
    mkdir "$drive/Films" && cp -R "$WORK/Demo/Films/Northbound (2026)" "$WORK/Demo/Films/Paper Moons (2024)" "$drive/Films/"
    hdiutil detach -quiet "$drive"
  fi
  rsync -a --delete --exclude "Northbound (2026)" --exclude "Paper Moons (2024)" "$WORK/Demo/" "$WORK/DemoAway/"
  export TUNNEL_DEMO_AWAY="$WORK/Archive.sparseimage" TUNNEL_DEMO_AWAY_FILM="Northbound" DEMO="$WORK/DemoAway"
  take away 16 home "wait:16" # (its page is a sheet, which has the keyboard)
  unset TUNNEL_DEMO_AWAY TUNNEL_DEMO_AWAY_FILM DEMO
  still drive-away away 15.5
fi
# The line in the sidebar when a new version has arrived, seen from close by.
clip updates 6 home 4 "wait:1.8 news wait:5" "960:618:0:902"

# Blender Studio's films join the made-up ones, or stand alone; their ratings and genres are made up for the picture.
if want posters || want story-posters || want previews || want opening || want story-tv || want story-fireside; then
  [ -d testdata/open-films ] || { echo "Run scripts/fetch-open-films.sh first." >&2; exit 1; }
  open() { # open <library> <file> <title> <year> <rating> <genres> <story>
    local to="$WORK/$1/Films/$3 ($4)"
    mkdir -p "$to"; cp -c "testdata/open-films/$2" "$to/$2" 2>/dev/null || cp "testdata/open-films/$2" "$to/$2"
    { echo "<movie><title>$3</title><year>$4</year><mpaa>$5</mpaa><plot>$7</plot>"
      IFS=, ; for genre in $6; do echo "<genre>$genre</genre>"; done; echo "</movie>"; } > "$to/movie.nfo"
  }
  rm -rf "${WORK:?}/DemoOpen" "${WORK:?}/DemoFilms"
  rsync -a "$WORK/Demo/" "$WORK/DemoOpen/"
  for library in DemoOpen DemoFilms; do
    (open $library "Spring (2019).mp4" "Spring" 2019 PG "Animation,Fantasy" "A shepherd girl and her dog face ancient spirits to bring the spring, high in the mountains where winter has gone on for too long.")
    (open $library "Sprite Fright (2021).mp4" "Sprite Fright" 2021 PG "Animation,Comedy" "Rowdy teenagers trek into an isolated forest, and find peaceful mushroom creatures that turn out to be a force of nature.")
  done
  (open DemoFilms "Charge (2022).mp4" "Charge" 2022 PG "Animation,Science Fiction" "Power has run out for most. An old man breaks into a guarded battery factory, for someone who waits for him by the fire.")
fi
# A poster opens up, then one with a preview, then a third, whose own page opens and is left again.
DEMO="$WORK/DemoOpen" clip posters 13 movies 5.6 "preview:Sprite_Fright | wait:0.7 open:Paper_Moons wait:2 leave wait:0.35 open:Sprite_Fright wait:4 leave wait:0.35 open:Northbound wait:1.4 info wait:2.4 back wait:3"
DEMO="$WORK/DemoOpen" guide story-posters 14 "preview:Sprite_Fright | wait:0.7 open:Paper_Moons wait:2 leave wait:0.35 open:Sprite_Fright wait:4 leave wait:0.35 open:Northbound wait:1.4 info wait:2.4 back wait:3" movies
# 1.9's library: Home's banner changes its film and lights the page, and a card opens; Films narrowed down; and a film
# kept for later, with a genre's page.
TUNNEL_DEMO_SEEN="The Last Lighthouse|Salt and Copper" guide story-home 15 "wait:1.8 banner:Golden_Hour_Diner wait:1.8 banner:The_Glass_Garden wait:1.9 scroll:400 wait:1.5 open:Northbound wait:3 leave wait:0.8 scroll:0 wait:4"
guide story-lists 14 "wait:1.5 menu:genre wait:1.3 pick:Drama wait:0.9 pick:Thriller wait:0.9 shut wait:1 menu:order wait:1.2 sort:year wait:0.9 shut wait:4" movies
guide story-mine 13 "list:The_Glass_Garden list:Golden_Hour_Diner list:Signal_Fires | wait:1.6 list:Northbound wait:1.6 section:genres wait:2 genre:Drama wait:2.2 section:mine wait:5" film:Northbound
# 1.11: a series' page, from one of its films; a film's versions, and its extras; another poster; and a film on a pretend TV.
# (The small libraries come from scripts/make-series-clips.sh and make-version-clips.sh.)
small() { rsync -a --delete "testdata/$1/" "$WORK/Demo-$1/"; }
if want story-series; then small series; TUNNEL_DEMO_SERIES=1 TUNNEL_DEMO_SEEN="Midnight Ferry" DEMO="$WORK/Demo-series" guide story-series 11 "previews:off | wait:1.6 click:Night_Crossings wait:4 scroll:300 wait:2.4 scroll:0 wait:3" "film:Midnight Ferry"; fi
if want story-versions; then
  small versions
  # (As big as such films are: the made-up ones are tiny. The rest of each file is empty and takes no room.)
  films="$WORK/Demo-versions/Films/Northbound (2026)/Northbound (2026)"
  dd if=/dev/null of="$films - 2160p HDR.mkv" bs=1000000 seek=41300 2>/dev/null; dd if=/dev/null of="$films - 1080p.mkv" bs=1000000 seek=9800 2>/dev/null; dd if=/dev/null of="$films - Extended Cut 1080p.mkv" bs=1000000 seek=11200 2>/dev/null
  DEMO="$WORK/Demo-versions" guide story-versions 12 "previews:off | wait:1.6 menu:version wait:2.6 shut wait:0.6 scroll:270 wait:3 scroll:0 wait:4" film:Northbound
fi
if want story-artwork; then mkdir -p "$WORK/Demo/art" && cp -R testdata/demo/art/ "$WORK/Demo/art/"; TUNNEL_DEMO_ART=1 guide story-artwork 13 "previews:off | wait:1.4 click:Poster_3_from_TMDB wait:1.6 click:Wide_Picture wait:1.6 click:Wide_picture_2_from_TMDB wait:1.6 click:Done wait:4" "artwork:Northbound"; fi
DEMO="$WORK/DemoFilms" guide story-tv 13 "play:Spring seek:58 wait:4 touch | wait:0.4 touch wait:1.8 tv wait:6 here wait:6"
DEMO="$WORK/DemoFilms" guide story-fireside 13 "play:Charge seek:160 wait:4 touch | wait:0.4 touch wait:1.8 tv wait:6 here wait:6" # (the same for the home page, with another film)
# Home's banner starts to move.
DEMO="$WORK/DemoFilms" clip previews 11 home 3.4 "preview:Sprite_Fright section:movies | section:home wait:12"
# A film starts, with its card.
DEMO="$WORK/DemoFilms" clip opening 9 home 4.2 "play:Spring seek:58 wait:1 | card wait:10"
# Paused, and left alone for six seconds.
clip pause 11 home 9 "play:Paper_Moons seek:1800 wait:8 | wait:0.8 pause wait:12"
# Some of the films are in a pretend Google Drive: its icon on their posters, its name inside one, and its own page.
if want clouds || want guide-cloud; then
  cloud="$WORK/cloud/GoogleDrive-anna@example.com/My Drive"
  rm -rf "${WORK:?}/cloud" && mkdir -p "$cloud/Films"
  cp -R "$WORK/Demo/Films/Midnight Ferry (2026)" "$WORK/Demo/Films/Paper Moons (2024)" "$WORK/Demo/Films/Signal Fires (2022)" "$cloud/Films/"
  rsync -a --delete --exclude "Midnight Ferry (2026)" --exclude "Paper Moons (2024)" --exclude "Signal Fires (2022)" "$WORK/Demo/" "$WORK/DemoCloud/"
  export TUNNEL_CLOUD="$WORK/cloud" TUNNEL_DEMO_MORE="$cloud/Films"
  DEMO="$WORK/DemoCloud" clip clouds 11 movies 3.8 "wait:1.4 open:Paper_Moons wait:3 leave wait:0.8 drive:Google_Drive wait:6"
  DEMO="$WORK/DemoCloud" guide guide-cloud 16 "wait:1.4 section:add wait:3.6 section:movies wait:1.6 open:Paper_Moons wait:3.4 leave wait:0.8 drive:Google_Drive wait:6"
  unset TUNNEL_CLOUD TUNNEL_DEMO_MORE
fi
# (These two open a window over the library's, which has the keyboard then.)
clip nas 9 home 5 "wait:1 nas wait:3 connect:Living_Room_NAS wait:6"
clip link 8 home 5 "wait:1 link:https://media.example.com/films/Northbound.mkv wait:7"
guide guide-link 8 "wait:1 link:https://media.example.com/films/Northbound.mkv wait:7"
guide guide-nas 13 "wait:1.4 section:add wait:3 nas wait:3 connect:Living_Room_NAS wait:7"
# A server with some of the films, all on this Mac: over SFTP it's macOS's own sftp-server, reading only, started in
# the place of ssh; over FTP the one scripts/check-servers.sh uses. (Passwords typed here go nowhere, and aren't kept.)
if want server || want unprotected || want guide-server; then
  media="$WORK/nas/Media"
  rm -rf "${WORK:?}/nas" && mkdir -p "$media/Films" "$media/Music" "$media/Photos"
  cp -R "$WORK/Demo/Films/Midnight Ferry (2026)" "$WORK/Demo/Films/Paper Moons (2024)" "$WORK/Demo/Films/Signal Fires (2022)" "$media/Films/"
  rsync -a --delete --exclude "Midnight Ferry (2026)" --exclude "Paper Moons (2024)" --exclude "Signal Fires (2022)" "$WORK/Demo/" "$WORK/DemoServer/"
  printf '#!/bin/bash\nexec /usr/libexec/sftp-server -R -d "%s"\n' "$media" > "$WORK/pretend-ssh" && chmod +x "$WORK/pretend-ssh"
  printf harbourlights > "$WORK/ftp-word"
  python3 scripts/pretend-ftp.py "$media" 2419 "$WORK/ftp.log" --user anna --word-file "$WORK/ftp-word" & FTP=$!
  export TUNNEL_SSH="$WORK/pretend-ssh" TUNNEL_FTP_PLACE=127.0.0.1:2419
  DEMO="$WORK/DemoServer" clip server 14 home 11.6 "wait:0.8 server wait:0.9 address:nas.local wait:0.2 name:anna wait:0.2 word:harbourlights wait:0.5 connect wait:1.6 into:Films wait:1.5 add wait:0.7 section:movies wait:1.8 open:Paper_Moons wait:6"
  DEMO="$WORK/DemoServer" guide guide-server 19 "wait:1.4 section:add wait:3 server wait:1.4 address:nas.local wait:0.3 name:anna wait:0.3 word:harbourlights wait:1.1 connect wait:2 into:Films wait:2 add wait:0.7 section:movies wait:1.6 open:Paper_Moons wait:6"
  DEMO="$WORK/DemoServer" clip unprotected 10 home 5 "server wait:1 address:ftp://nas.local name:anna word:harbourlights | wait:1 connect wait:5 connect wait:5" "1640:1056:360:232"
  unset TUNNEL_SSH TUNNEL_FTP_PLACE
fi
# Every place films can come from, on a Mac with a pretend Google Drive and iCloud Drive and no other service.
if want sources; then
  rm -rf "${WORK:?}/services" && mkdir -p "$WORK/services/GoogleDrive-anna@example.com/My Drive" "$WORK/services/iCloud"
  touch "$WORK/services/GoogleDrive-anna@example.com/My Drive/Holiday.txt" "$WORK/services/iCloud/Notes.txt"
  TUNNEL_CLOUD="$WORK/services" clip sources 12 home 3.6 "app:Google_Drive | wait:1.2 section:add wait:3.6 service:OneDrive wait:4 close wait:4"
fi
# How each service is added: its app comes, somebody signs in, and the steps tick themselves. The others are here already.
present() { # present <all but this one>: their folders, in a place of its own
  rm -rf "${WORK:?}/present-$1"; local folder
  for folder in "Google Drive:GoogleDrive-anna@example.com" "OneDrive:OneDrive-anna@example.com" "Dropbox:Dropbox-anna@example.com" "iCloud Drive:iCloud" "Box:Box-anna@example.com"; do
    [ "${folder%%:*}" = "$1" ] || { mkdir -p "$WORK/present-$1/${folder#*:}"; echo Holiday > "$WORK/present-$1/${folder#*:}/Holiday.txt"; }
  done
}
# (Box's app needn't be on this Mac: a folder with Box's picture, from the website's marks, stands in for it.)
export TUNNEL_DEMO_APPS="$WORK/apps"
if [ ! -e "$TUNNEL_DEMO_APPS/Box.app/Contents/MacOS/Box" ]; then
  mkdir -p "$TUNNEL_DEMO_APPS/Box.app/Contents/Resources" "$TUNNEL_DEMO_APPS/Box.app/Contents/MacOS"
  sips -s format icns -z 128 128 site/assets/marks/box.png --out "$TUNNEL_DEMO_APPS/Box.app/Contents/Resources/Box.icns" > /dev/null
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string Box" -c "Add :CFBundleIdentifier string app.tunnel.pretend.box" -c "Add :CFBundlePackageType string APPL" -c "Add :CFBundleExecutable string Box" \
    "$TUNNEL_DEMO_APPS/Box.app/Contents/Info.plist" > /dev/null
  echo 'int main(void) { return 0; }' | clang -x c -o "$TUNNEL_DEMO_APPS/Box.app/Contents/MacOS/Box" - # (without it, macOS draws "can't be opened" over the picture)
fi
for service in "Google Drive" "OneDrive" "Dropbox" "iCloud Drive" "Box" "Proton Drive"; do
  name="guide-$(tr 'A-Z ' 'a-z-' <<< "$service")"; want "$name" || continue
  present "$service"
  one="$(tr ' ' _ <<< "$service")"; others="$(tr ' ' '\n' <<< "Google_Drive OneDrive Dropbox Box" | grep -vx "$one" | paste -sd , -)"
  TUNNEL_CLOUD="$WORK/present-$service" guide "$name" 14 "app:$others | wait:1.4 section:add wait:3 service:$one wait:2.6 app:Google_Drive,OneDrive,Dropbox,Box wait:2.4 arrives:$one wait:7"
done
if want guide-folder; then present none; TUNNEL_CLOUD="$WORK/present-none" guide guide-folder 12 "app:Google_Drive,OneDrive,Dropbox,Box | wait:1.4 section:add wait:4.4 section:movies wait:7"; fi
# Three titles with hopeless names wait for a look, and get their posters.
if want look || want guide-names; then
  rm -rf "${WORK:?}/DemoLook"
  rsync -a --exclude "Northbound (2026)" --exclude "The Glass Garden (2024)" --exclude "The Cartographers" "$WORK/Demo/" "$WORK/DemoLook/"
  cp "$WORK/Demo/Films/Northbound (2026)/Northbound (2026).mkv" "$WORK/DemoLook/Films/nrthbd_fnl_cut.mkv"
  cp "$WORK/Demo/Films/The Glass Garden (2024)/The Glass Garden (2024).mkv" "$WORK/DemoLook/Films/garden.made.of.glass.mkv"
  mkdir -p "$WORK/DemoLook/Shows/cartogrphr sisters"
  for n in 1 2 3 4; do cp "$WORK/Demo/Shows/The Cartographers/Season 1/The Cartographers S01E0$n.mkv" "$WORK/DemoLook/Shows/cartogrphr sisters/cartogrphr sisters S01E0$n.mkv"; done
  TUNNEL_DEMO_ART="$ROOT/testdata/demo/art" DEMO="$WORK/DemoLook" clip look 13 home 4.6 "guesses | wait:1.2 section:look wait:3 yes:cartogrphr_sisters wait:1.7 yes:nrthbd_fnl_cut wait:2.6 section:movies wait:5"
  TUNNEL_DEMO_ART="$ROOT/testdata/demo/art" DEMO="$WORK/DemoLook" guide guide-names 13 "guesses | wait:1.2 section:look wait:3 yes:cartogrphr_sisters wait:1.7 yes:nrthbd_fnl_cut wait:2.6 section:movies wait:5"
fi
# The library of famous films, with their real posters and stories: TMDB is asked, by title.
if [[ "$ONLY" == *" famous-"* ]]; then
  [ -d testdata/famous/Films ] || { echo "Run scripts/make-famous-library.sh first." >&2; exit 1; }
  rsync -a --delete testdata/famous/Films testdata/famous/Shows "$WORK/Famous/"
  export TUNNEL_DEMO_ONLINE=1 TUNNEL_DEMO_PARTLY="${FAMOUS_PARTLY:-Interstellar|Severance|RRR|Planet Earth II}" DEMO="$WORK/Famous"
  guide famous-posters 14 "previews:off | wait:0.7 open:Blade_Runner_2049 wait:2.4 leave wait:0.35 open:Dune:_Part_Two wait:3 info wait:3.2 back wait:4" movies
  guide famous-home 19 "previews:off | wait:1.8 banner:Breaking_Bad wait:2.4 scroll:560 wait:2.6 film:Dune:_Part_Two wait:3 click:Dune wait:3.4 scroll:260 wait:2 scroll:0 wait:4"
  guide famous-pages 13 "previews:off | wait:2.4 section:movies wait:2.6 film:Interstellar wait:2.6 show:Severance wait:3.4"
  guide famous-colours 15 "previews:off | wait:1.8 banner:Chernobyl wait:1.8 banner:Breaking_Bad wait:1.9 scroll:400 wait:1.5 open:Planet_Earth_II wait:3 leave wait:0.8 scroll:0 wait:4"
  guide famous-lists 14 "previews:off | wait:1.5 menu:genre wait:1.3 pick:Drama wait:0.9 pick:Thriller wait:0.9 shut wait:1 menu:order wait:1.2 sort:year wait:0.9 shut wait:4" movies
  guide famous-mine 13 "previews:off list:Parasite list:Oppenheimer list:Spirited_Away | wait:1.6 list:Dune:_Part_Two wait:1.6 section:genres wait:2 genre:Drama wait:2.2 section:mine wait:5" "film:Dune: Part Two"
  if want famous-names; then # six untidy names, as the home page lists them: does Tunnel find every one?
    rm -rf "${WORK:?}/FamousNames"; mkdir -p "$WORK/FamousNames/Films"
    while IFS= read -r name; do cp "$WORK/Famous/Films/Arrival (2016)/Arrival (2016).mkv" "$WORK/FamousNames/Films/$name"; done < <(sed -n '/<ul class="names"/,/<\/ul>/s/.*<li>\(.*\)<\/li>.*/\1/p' site/index.html)
    DEMO="$WORK/FamousNames" guide famous-names 5 "previews:off | wait:5" movies
  fi
  unset TUNNEL_DEMO_ONLINE TUNNEL_DEMO_PARTLY DEMO
fi
for job in ${JOBS[@]+"${JOBS[@]}"}; do wait "$job"; done
rm -f "${FILMED:?}"/*.mov; rmdir "$FILMED"

ls -l "$SHOTS" "$CLIPS" | awk 'NF > 8 {print $5, $NF}'
