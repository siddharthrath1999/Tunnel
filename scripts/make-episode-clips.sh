#!/usr/bin/env bash
# Makes three short episodes of a made-up show for checking Skip Intro and Up
# Next (TUNNEL_PROBE=episodes): two minutes each, with chapter markers named as
# real releases name them (a cold open, "Intro", the episode, "Credits"); the
# third has no chapters. Made on the Mac with Homebrew's ffmpeg: no downloads.
# Output: testdata/episodes/Harbour Lights S01E0{1,2,3}.mkv, and links to prototype 7's season
# as testdata/season/Lighthouse S01E0{1..6}.mkv when it's there.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/episodes"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
WORK="$(mktemp -d "$ROOT/testdata/.episode-clips.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"

ff() { "$FFMPEG" -hide_banner -loglevel error -y "$@"; }

cat > "$WORK/chapters.txt" <<'META'
;FFMETADATA1
[CHAPTER]
TIMEBASE=1/1000
START=0
END=8000
title=Cold open
[CHAPTER]
TIMEBASE=1/1000
START=8000
END=23000
title=Intro
[CHAPTER]
TIMEBASE=1/1000
START=23000
END=95000
title=Part 1
[CHAPTER]
TIMEBASE=1/1000
START=95000
END=120000
title=Credits
META

for n in 1 2 3; do
  # A test picture tinted differently in each episode, and a tone that changes too.
  ff -f lavfi -i "testsrc2=size=1280x720:rate=24:duration=120" \
     -f lavfi -i "sine=frequency=$((300 + 100 * n)):sample_rate=48000:duration=120" \
     -vf "hue=h=$((n * 100))" \
     -c:v libx264 -preset veryfast -pix_fmt yuv420p -c:a aac -b:a 128k "$WORK/e$n.mkv"
  if [ "$n" -lt 3 ]; then
    ff -i "$WORK/e$n.mkv" -i "$WORK/chapters.txt" -map 0 -map_chapters 1 -c copy "$OUT/Harbour Lights S01E0$n.mkv"
  else
    ff -i "$WORK/e$n.mkv" -map 0 -map_chapters -1 -c copy "$OUT/Harbour Lights S01E0$n.mkv"
  fi
done
# The show's own details and poster, and one episode's, as Kodi and Jellyfin keep them.
cat > "$OUT/tvshow.nfo" <<'NFO'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<tvshow>
  <title>Harbour Lights</title>
  <uniqueid type="imdb" default="true">tt9999901</uniqueid>
  <year>2025</year>
  <plot>A lighthouse keeper's family keeps the light burning on a stretch of coast the charts forgot.</plot>
  <genre>Drama</genre>
</tvshow>
NFO
cat > "$OUT/Harbour Lights S01E01.nfo" <<'NFO'
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<episodedetails>
  <title>Low Tide</title>
  <plot>The keeper finds something the sea gave back.</plot>
</episodedetails>
NFO
ff -f lavfi -i "gradients=s=600x900:c0=0x0b1d3a:c1=0xe0a050:x0=300:y0=900:x1=300:y1=0:d=1" -frames:v 1 "$OUT/poster.jpg"
ls -1 "$OUT"

# Prototype 7's six-episode season (made by `P7Features make-clips`), linked under episode names in
# testdata/season, for checking audio matching (TUNNEL_PROBE=matching).
if ls "$ROOT"/testdata/p7/p7-episode-0[1-6].mkv >/dev/null 2>&1; then
  mkdir -p "$ROOT/testdata/season"
  for n in 1 2 3 4 5 6; do ln -sf "../p7/p7-episode-0$n.mkv" "$ROOT/testdata/season/Lighthouse S01E0$n.mkv"; done
  ls -1 "$ROOT/testdata/season"
fi
