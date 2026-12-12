#!/usr/bin/env bash
# Makes surround test clips for prototype 4 in testdata/ (never committed).
#
#   p4-<codec>-<layout>-voice.mkv   each speaker says its own name in turn
#                                   (macOS's built-in voice; the subwoofer
#                                   plays a 60 Hz tone), for checking by ear
#   p4-<codec>-<layout>-tones.mkv   every channel plays its own frequency at
#                                   once, for checking channel order in tests
#
# Frequencies: front left 300 Hz, front right 400, centre 500, LFE 60,
# back left 700, back right 800, side left 900, side right 1000.
#
# Formats: PCM, FLAC, Opus and AAC in 7.1; TrueHD, DTS, E-AC-3 and AC-3 in
# 5.1 (side), the most FFmpeg's encoders for those can make. Tunnel decodes
# PCM, FLAC, Opus, TrueHD and DTS itself; Apple decodes AAC, E-AC-3 and AC-3.
# Needs an ffmpeg command-line tool (only used to make test media).
set -euo pipefail

FFMPEG="${FFMPEG:-ffmpeg}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata"
WORK="$OUT/.work-audio"
quiet=(-hide_banner -loglevel error -y)
mkdir -p "$WORK"

# name|FFmpeg channel|spoken label|tone Hz
CHANNELS_71=(
  "FL|FL|Front left|300" "FR|FR|Front right|400" "FC|FC|Centre|500" "LFE|LFE||60"
  "BL|BL|Back left|700" "BR|BR|Back right|800" "SL|SL|Side left|900" "SR|SR|Side right|1000"
)
CHANNELS_51=(
  "FL|FL|Front left|300" "FR|FR|Front right|400" "FC|FC|Centre|500" "LFE|LFE||60"
  "SL|SL|Surround left|900" "SR|SR|Surround right|1000"
)

for entry in "${CHANNELS_71[@]}" "${CHANNELS_51[@]}"; do
  IFS='|' read -r name _ label _ <<<"$entry"
  if [[ -n "$label" && ! -f "$WORK/$name-$label.aiff" ]]; then
    say -o "$WORK/$name-$label.aiff" "$label"
  fi
done

# $1 layout (7.1 | 5.1(side)), $2 kind (voice | tones), $3 output WAV
make_wav() {
  local layout="$1" kind="$2" wav="$3" inputs=() graph="" map="" i=0 slot=2
  local -a channels
  if [[ "$layout" == "7.1" ]]; then channels=("${CHANNELS_71[@]}"); else channels=("${CHANNELS_51[@]}"); fi
  local length=5
  if [[ "$kind" == "voice" ]]; then length=$(( ${#channels[@]} * slot + 1 )); fi
  for entry in "${channels[@]}"; do
    IFS='|' read -r name channel label hz <<<"$entry"
    if [[ "$kind" == "tones" ]]; then
      inputs+=(-f lavfi -i "sine=frequency=$hz:duration=$length:sample_rate=48000")
      graph+="[$i:a]volume=0.5[c$i];"
    elif [[ -n "$label" ]]; then
      inputs+=(-i "$WORK/$name-$label.aiff")
      graph+="[$i:a]aresample=48000,aformat=channel_layouts=mono,adelay=delays=$(( i * slot * 1000 + 500 )):all=1,apad=whole_dur=$length[c$i];"
    else
      inputs+=(-f lavfi -i "sine=frequency=$hz:duration=1.5:sample_rate=48000")
      graph+="[$i:a]volume=0.5,adelay=delays=$(( i * slot * 1000 + 500 )):all=1,apad=whole_dur=$length[c$i];"
    fi
    map+="${map:+|}$i.0-$channel"
    i=$((i + 1))
  done
  for ((n = 0; n < i; n++)); do graph+="[c$n]"; done
  graph+="join=inputs=$i:channel_layout=$layout:map=$map[out]"
  "$FFMPEG" "${quiet[@]}" "${inputs[@]}" -filter_complex "$graph" -map "[out]" -c:a pcm_s24le -t "$length" "$wav"
}

encode() { # $1 wav, $2 output, then codec arguments
  local wav="$1" out="$2"
  shift 2
  "$FFMPEG" "${quiet[@]}" -i "$wav" "$@" "$OUT/$out"
  echo "made $out"
}

for kind in voice tones; do
  make_wav 7.1 "$kind" "$WORK/71-$kind.wav"
  make_wav "5.1(side)" "$kind" "$WORK/51-$kind.wav"
  encode "$WORK/71-$kind.wav" "p4-pcm-71-$kind.mkv" -c:a pcm_s24le
  encode "$WORK/71-$kind.wav" "p4-flac-71-$kind.mkv" -c:a flac
  encode "$WORK/71-$kind.wav" "p4-opus-71-$kind.mkv" -c:a libopus -b:a 448k -mapping_family 1
  encode "$WORK/71-$kind.wav" "p4-aac-71-$kind.mkv" -c:a aac -b:a 512k
  encode "$WORK/51-$kind.wav" "p4-truehd-51-$kind.mkv" -c:a truehd -strict experimental
  encode "$WORK/51-$kind.wav" "p4-dts-51-$kind.mkv" -c:a dca -strict experimental -b:a 1509k
  encode "$WORK/51-$kind.wav" "p4-eac3-51-$kind.mkv" -c:a eac3 -b:a 640k
  encode "$WORK/51-$kind.wav" "p4-ac3-51-$kind.mkv" -c:a ac3 -b:a 640k
done
