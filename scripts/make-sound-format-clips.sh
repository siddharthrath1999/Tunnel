#!/usr/bin/env bash
# Makes short test films for the sound formats the app checks for seamless
# sound (TUNNEL_SELFTEST=sound): MP3 in MKV and AVI, MP2, Apple Lossless,
# high-efficiency AAC (v1 and v2), AAC at 44.1 kHz, Windows Media sound,
# uncompressed Blu-ray and DVD sound, and WavPack, which Tunnel can't play (to
# check the message). Made on the Mac with Homebrew's ffmpeg and Apple's
# afconvert: no downloads. Output: testdata/sound-*.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
WORK="$(mktemp -d "$OUT/.sound-clips.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"

ff() { "$FFMPEG" -hide_banner -loglevel error -y "$@"; }

# 30 s of picture, and a tone that rises a little each second (so a gap or a
# repeat would be easy to hear, if anyone listens).
ff -f lavfi -i "testsrc2=size=1280x720:rate=24:duration=30" -c:v libx264 -pix_fmt yuv420p "$WORK/video.mp4"
ff -f lavfi -i "aevalsrc='0.3*sin(2*PI*(440+20*floor(t))*t)|0.3*sin(2*PI*(660+20*floor(t))*t)':s=48000:d=30" "$WORK/tone48.wav"
ff -i "$WORK/tone48.wav" -ar 44100 "$WORK/tone44.wav"

mux() { # mux <audio input> <output> <audio codec options...>
  local audio="$1" out="$2"; shift 2
  ff -i "$WORK/video.mp4" -i "$audio" -map 0:v -map 1:a -c:v copy "$@" -shortest "$OUT/$out"
}

mux "$WORK/tone48.wav" sound-mp3.mkv -c:a libmp3lame -b:a 192k
mux "$WORK/tone44.wav" sound-mp3-44k.avi -c:a libmp3lame -b:a 128k
mux "$WORK/tone48.wav" sound-mp2.mkv -c:a mp2 -b:a 224k
mux "$WORK/tone48.wav" sound-alac.mkv -c:a alac
mux "$WORK/tone44.wav" sound-aac-44k.mkv -c:a aac -b:a 160k

afconvert -f m4af -d aach -b 64000 "$WORK/tone48.wav" "$WORK/he.m4a"
afconvert -f m4af -d aacp -b 32000 "$WORK/tone48.wav" "$WORK/he2.m4a"
mux "$WORK/he.m4a" sound-he-aac.mkv -c:a copy
mux "$WORK/he.m4a" sound-he-aac.mp4 -c:a copy
mux "$WORK/he2.m4a" sound-he-aac-v2.mkv -c:a copy

mux "$WORK/tone48.wav" sound-wma.mkv -c:a wmav2 -b:a 128k

# Uncompressed sound as Blu-rays (six channels, 24 bits) and DVDs keep it.
mux "$WORK/tone48.wav" sound-lpcm-bluray.m2ts -af "pan=5.1|FL=c0|FR=c1|FC=0.5*c0+0.5*c1|LFE=0.1*c0|BL=c0|BR=c1" \
  -c:a pcm_bluray -sample_fmt s32 -mpegts_m2ts_mode 1
ff -i "$WORK/video.mp4" -i "$WORK/tone48.wav" -map 0:v -map 1:a -c:v mpeg2video -b:v 2M -bf 2 -c:a pcm_dvd -shortest \
  -f vob "$OUT/sound-lpcm-dvd.vob"

# Tunnel can't play this one: the viewer has to be told.
mux "$WORK/tone48.wav" sound-wavpack.mkv -c:a wavpack

ls -1 "$OUT"/sound-*
