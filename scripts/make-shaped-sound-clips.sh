#!/usr/bin/env bash
# Makes testdata/shaped: a few seconds of sound in each kind Dialogue Boost and Night Mode have to
# decode and hand on (D120), with one short burst in every speaker, half a second apart. The app's
# check (TUNNEL_SELFTEST=shaped) then sees that each comes out of the right speaker, at the right
# time and as loud as it was. Made on the Mac with Homebrew's ffmpeg and Apple's encoders.
set -euo pipefail
cd "$(dirname "$0")/.."
out=testdata/shaped ffmpeg="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
mkdir -p "$out"
work=$(mktemp -d "$out/.work.XXXXXX")
trap 'rm -rf "$work"' EXIT
python3 - "$work" <<'P'
import struct, sys, wave
from math import cos, exp, pi, sin
def write(name, rate, channels, bass=None):
    n = int(rate * 6)
    data = [0.0] * (n * channels)
    for c in range(channels):
        at, pitch, width = 1 + 0.5 * c, (70 if c == bass else 1000), (0.012 if c == bass else 0.002)
        for i in range(int((at - 6 * width) * rate), int((at + 6 * width) * rate)):
            t = i / rate - at
            data[i * channels + c] = 0.5 * exp(-(t / width) ** 2 / 2) * sin(2 * pi * pitch * t + pi / 2)
    with wave.open(f"{sys.argv[1]}/{name}.wav", "wb") as f:
        f.setnchannels(channels); f.setsampwidth(2); f.setframerate(rate)
        f.writeframes(b"".join(struct.pack("<h", round(v * 32767)) for v in data))
def ticking(name, rate, channels):
    n = int(rate * 40)
    data = [0.0] * (n * channels)
    for i in range(n): data[i * channels] = 0.1 * sin(2 * pi * 331 * i / rate)
    for at in range(1, 40):
        for i in range(int((at - 0.012) * rate), int((at + 0.012) * rate)):
            t = i / rate - at
            data[i * channels] += 0.5 * exp(-(t / 0.002) ** 2 / 2) * cos(2 * pi * 1000 * t)
    with wave.open(f"{sys.argv[1]}/{name}.wav", "wb") as f:
        f.setnchannels(channels); f.setsampwidth(2); f.setframerate(rate)
        f.writeframes(b"".join(struct.pack("<h", round(v * 32767)) for v in data))
ticking("ticking", 48000, 2); ticking("ticking44", 44100, 2); ticking("ticking51", 48000, 6)
write("mono", 48000, 1); write("stereo", 48000, 2); write("stereo44", 44100, 2)
write("50", 48000, 5); write("51", 48000, 6, 3); write("71", 48000, 8, 3); write("stereo96", 96000, 2)
P
make() { # name, sound, layout, how
  "$ffmpeg" -hide_banner -loglevel error -y -channel_layout "$3" -i "$work/$2.wav" "${@:4}" "$out/$1.mka"
}
make aac-stereo stereo stereo -c:a aac -b:a 192k &
make aac-44k stereo44 stereo -c:a aac -b:a 192k &
make aac-51 51 5.1 -c:a aac -b:a 448k &
make aac-71 71 7.1 -c:a aac -b:a 640k &
make aac-71-listed 71 "7.1(wide)" -c:a aac -b:a 640k &
make ac3-50 50 "5.0(side)" -c:a ac3 -b:a 640k &
make he-aac stereo stereo -c:a aac_at -profile:a 4 -b:a 64k &
make ac3-51 51 5.1 -c:a ac3 -b:a 640k &
make ac3-51-side 51 "5.1(side)" -c:a ac3 -b:a 640k &
make ac3-stereo stereo stereo -c:a ac3 -b:a 192k &
make eac3-51 51 5.1 -c:a eac3 -b:a 640k &
make mp3 stereo stereo -c:a libmp3lame -b:a 192k &
make mp2 stereo stereo -c:a mp2 -b:a 224k &
make mono mono mono -c:a aac -b:a 96k &
make flac-71 71 7.1 -c:a flac &
make flac-96k stereo96 stereo -c:a flac &
make dts-51 51 "5.1(side)" -c:a dca -strict -2 -b:a 1509k &
make opus stereo stereo -c:a libopus -b:a 160k &
# A tick every second over a steady tone, for Lip Sync (D121). (Dolby's encoder starts 256 samples early.)
mkdir -p "$out/ticking"
make ticking/aac ticking44 stereo -c:a aac -b:a 256k &
make ticking/flac ticking stereo -c:a flac &
make ticking/eac3 ticking51 5.1 -c:a eac3 -b:a 640k &
make ticking/dts ticking51 "5.1(side)" -c:a dca -strict -2 -b:a 1509k &
wait
# The older 7.1, which says its extra pair is in front and means ordinary 7.1: the same sound under that number (7 for 12).
python3 - "$out" <<'P'
import sys
data = open(f"{sys.argv[1]}/aac-71.mka", "rb").read()
said = bytes.fromhex("11e056e500")
assert data.count(said) == 1
open(f"{sys.argv[1]}/aac-71-older.mka", "wb").write(data.replace(said, bytes.fromhex("11b856e500")))
P
# Where the first burst really is, by ffmpeg's own decoders: a second in, unless an encoder put silence
# in front without the file saying so (DTS).
python3 - "$out" <<'P'
import array, glob, json, os, subprocess, sys
with open(f"{sys.argv[1]}/places.txt", "w") as places:
    for f in sorted(glob.glob(f"{sys.argv[1]}/*.mka")):
        about = json.loads(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=channels,sample_rate", "-of", "json", f], capture_output=True).stdout)["streams"][0]
        x = array.array("f", subprocess.run(["ffmpeg", "-v", "error", "-i", f, "-f", "f32le", "-"], capture_output=True).stdout)
        first = x[0::about["channels"]]
        top = max(range(len(first)), key=lambda i: abs(first[i]))
        print(os.path.basename(f)[:-4], about["channels"], f"{top / int(about['sample_rate']):.4f}", file=places)
P
cat "$out/places.txt"
