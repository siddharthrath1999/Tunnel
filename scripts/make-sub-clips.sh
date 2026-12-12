#!/usr/bin/env bash
# Makes styled-subtitle test clips for prototype 3 in testdata/ (never committed):
#   p3-subs.ass, p3-subs.srt   the subtitles themselves (written here)
#   p3-hdr10-ass.mkv           HDR10 video with the ASS track
#   p3-dv81-ass.mkv            Dolby Vision 8.1 video with the ASS track
#   p3-sdr-ass.mkv             SDR H.264 + AAC (60 s) with the ASS track
#   p3-sdr-srt.mkv             the same with the SRT track
#
# The ASS track keeps something on screen the whole time (the worst case for
# power), including a pure white reference line, an opaque-box note, a rotated
# and blurred sign, a karaoke line that changes several times a second, and
# Japanese and Arabic lines for text shaping. Fonts are macOS system fonts.
#
# Needs the clips from make-test-clips.sh and make-dv-clips.sh, and an ffmpeg
# command-line tool (only used to put the files together; never shipped).
set -euo pipefail

FFMPEG="${FFMPEG:-ffmpeg}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata"
quiet=(-hide_banner -loglevel error -y)

for clip in p2-hdr10-1080p24.mkv p2-dv81-1080p24.mkv p1-sdr-h264-aac-1080p24.mp4; do
  [[ -f "$OUT/$clip" ]] || { echo "missing $clip: run make-test-clips.sh and make-dv-clips.sh first" >&2; exit 1; }
done

t() { # seconds -> ASS time h:mm:ss.cc
  awk -v s="$1" 'BEGIN { printf "%d:%02d:%05.2f", s / 3600, (s % 3600) / 60, s - int(s / 60) * 60 }'
}

{
  cat <<'EOF'
[Script Info]
Title: Tunnel prototype 3 subtitle test
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080
ScaledBorderAndShadow: yes
WrapStyle: 0

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Dialogue,Helvetica Neue,64,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,3,1.5,2,96,96,64,1
Style: Note,Menlo,36,&H00FFFFFF,&H000000FF,&H00000000,&H99000000,0,0,0,0,100,100,0,0,3,10,0,8,40,40,36,1
Style: Sign,Avenir Next,76,&H0000C8FF,&H000000FF,&H00301000,&H00000000,1,0,0,0,100,100,2,0,1,4,0,7,120,120,120,1
Style: Karaoke,Hiragino Sans,60,&H00FFFFFF,&H00FF9030,&H00000000,&H80000000,1,0,0,0,100,100,0,0,1,3,1,2,96,96,170,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
EOF
  # Three 20-second rounds, so the 60-second SDR clip has subtitles throughout.
  for round in 0 20 40; do
    a=$round
    echo "Dialogue: 0,$(t $a),$(t $((a + 20))),Note,,0,0,0,,Tunnel prototype 3 · styled subtitles above the video"
    echo "Dialogue: 0,$(t $a),$(t $((a + 4))),Dialogue,,0,0,0,,Reference white: this line should look like paper,\\Nnot like a light bulb, even over HDR video."
    echo "Dialogue: 0,$(t $((a + 4))),$(t $((a + 8))),Dialogue,,0,0,0,,{\\fad(300,300)}Drawn by libass, then shown in its own layer\\Nso HDR and Dolby Vision frames stay untouched."
    echo "Dialogue: 1,$(t $((a + 2))),$(t $((a + 18))),Sign,,0,0,0,,{\\frz-6\\blur1.5\\pos(160,260)}{\\c&H0000C8FF&\\3c&H00301000&}EXIT {\\c&H00FFFFFF&}出口"
    echo "Dialogue: 0,$(t $((a + 8))),$(t $((a + 12))),Dialogue,,0,0,0,,{\\i1}Italic{\\i0}, {\\b1}bold{\\b0} and {\\c&H0080FF&}colour{\\c} in one line."
    echo "Dialogue: 0,$(t $((a + 8))),$(t $((a + 14))),Karaoke,,0,0,0,,{\\k40}Ka{\\k40}ra{\\k40}o{\\k40}ke {\\k50}fills {\\k50}word {\\k50}by {\\k60}word"
    echo "Dialogue: 0,$(t $((a + 12))),$(t $((a + 16))),Dialogue,,0,0,0,,こんにちは、世界 · Japanese shaped by HarfBuzz"
    echo "Dialogue: 0,$(t $((a + 16))),$(t $((a + 20))),Dialogue,,0,0,0,,مرحبا بالعالم · Arabic, right to left"
  done
} >"$OUT/p3-subs.ass"

srt_time() { awk -v s="$1" 'BEGIN { printf "%02d:%02d:%02d,000", s / 3600, (s % 3600) / 60, s % 60 }'; }
{
  n=0
  for round in 0 20 40; do
    for line in \
      "0|5|Plain SRT line, Tunnel's default style." \
      "5|10|<i>Italic</i>, <b>bold</b> and <u>underlined</u>." \
      "10|15|<font color=\"#ff8000\">An orange line</font>\nwith a second line." \
      "15|20|Last cue of the round."; do
      IFS='|' read -r s e text <<<"$line"
      n=$((n + 1))
      printf '%d\n%s --> %s\n%b\n\n' "$n" "$(srt_time $((round + s)))" "$(srt_time $((round + e)))" "$text"
    done
  done
} >"$OUT/p3-subs.srt"

mux() { # video, subtitles, output
  # -max_interleave_delta 0 makes ffmpeg wait for every stream, so subtitles sit
  # next to the video they belong with; by default they can land ~10 s late.
  "$FFMPEG" "${quiet[@]}" -i "$OUT/$1" -i "$OUT/$2" -map 0 -map 1 -c copy -max_interleave_delta 0 \
    -metadata:s:s:0 language=eng -disposition:s:0 default "$OUT/$3"
  echo "made $3"
}
mux p2-hdr10-1080p24.mkv p3-subs.ass p3-hdr10-ass.mkv
mux p2-dv81-1080p24.mkv p3-subs.ass p3-dv81-ass.mkv
mux p1-sdr-h264-aac-1080p24.mp4 p3-subs.ass p3-sdr-ass.mkv
mux p1-sdr-h264-aac-1080p24.mp4 p3-subs.srt p3-sdr-srt.mkv
