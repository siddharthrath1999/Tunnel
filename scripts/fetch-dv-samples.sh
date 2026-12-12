#!/usr/bin/env bash
# Downloads free Dolby Vision sample files into testdata/samples/ (never committed)
# and checks each one against a pinned SHA-256. About 119 MB to download.
#
#   jellyfin/Test Jellyfin 1080p DV P5.mp4   profile 5, 1080p60, 30 s                50 MB
#       Jellyfin test videos by Gnattu, CC BY-SA 4.0: https://repo.jellyfin.org/test-videos/
#   ffmpeg-fate/dovi-p7.mp4                   profile 7, two tracks (BL, EL), 9 frames  9 KB
#   ffmpeg-fate/dovi-p7-hvce.mp4              profile 7.6, hvcE layout, one 4K frame   668 KB
#   ffmpeg-fate/dovi-p7-hvce.mkv              the same frame in Matroska               673 KB
#       FFmpeg's FATE test samples (no licence stated): https://fate-suite.ffmpeg.org/
#   djnice-fel12bit/P7_FEL_12bit_set2.zip     profile 7 FEL test patterns, 4K lossless  68 MB
#       djnice - https://github.com/djnice/fel12bit (test files CC BY 4.0). Three of its
#       videos (about 540 MB unpacked) plus README_set2.md and LICENSE are unpacked into
#       djnice-fel12bit/set2/: P7_FEL_12bit_gray2.mkv, P7_FEL_12bit_rgb.mkv and
#       P8_10bit_gray2.mkv (the same picture as profile 8.1, for comparison).
#
# Files already present with the right checksum are not downloaded again. The zip
# is unpacked with paths stripped, and nothing in it is run.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/samples"

fetch() { # $1 url, $2 path under $OUT, $3 expected sha256
  local url="$1" dest="$OUT/$2" want="$3" got
  if [[ -f "$dest" && "$(shasum -a 256 "$dest" | cut -d' ' -f1)" == "$want" ]]; then
    echo "ok (already here)  $2"
    return
  fi
  mkdir -p "$(dirname "$dest")"
  curl -fL --proto '=https' --retry 3 --silent --show-error -o "$dest.part" "$url"
  got="$(shasum -a 256 "$dest.part" | cut -d' ' -f1)"
  if [[ "$got" != "$want" ]]; then
    rm -f "$dest.part"
    echo "checksum mismatch for $2 (got $got); not kept" >&2
    exit 1
  fi
  mv "$dest.part" "$dest"
  echo "ok (downloaded)    $2"
}

fetch "https://repo.jellyfin.org/test-videos/HDR/Dolby%20Vision/Test%20Jellyfin%201080p%20DV%20P5.mp4" \
  "jellyfin/Test Jellyfin 1080p DV P5.mp4" c0dedeeef7d11c404955e126f9544318cdeb6eab62423528cfde9b567e8ca1a4
fetch https://fate-suite.ffmpeg.org/mov/dovi-p7.mp4 \
  ffmpeg-fate/dovi-p7.mp4 7e4b69c90f8b1ec8a284d2610ab465fded5751f34a50e56129bcf152d8943c79
fetch https://fate-suite.ffmpeg.org/mov/dovi-p7-hvce.mp4 \
  ffmpeg-fate/dovi-p7-hvce.mp4 67baddaf158bc96c0c7955ca8894e92632df5ccca85bc68733f92f5f9fa7caaa
fetch https://fate-suite.ffmpeg.org/mkv/dovi-p7-hvce.mkv \
  ffmpeg-fate/dovi-p7-hvce.mkv 3287bac8deade11e1c57bd65b9c7c8750a1e38e286666cbb4fa39eac264875df
fetch https://github.com/djnice/fel12bit/releases/download/set2/P7_FEL_12bit_set2.zip \
  djnice-fel12bit/P7_FEL_12bit_set2.zip e71d249516e2e3d3c28df3cd2e24bc37c49b0edf417c9f659d802b224eff3975

SET2="$OUT/djnice-fel12bit/set2"
missing=()
for m in P7_FEL_12bit_gray2.mkv P7_FEL_12bit_rgb.mkv P8_10bit_gray2.mkv README_set2.md LICENSE; do
  [[ -f "$SET2/$m" ]] || missing+=("P7_FEL_12bit_set2/$m")
done
if (( ${#missing[@]} > 0 )); then
  mkdir -p "$SET2"
  unzip -q -o -j "$OUT/djnice-fel12bit/P7_FEL_12bit_set2.zip" "${missing[@]}" -d "$SET2"
  echo "ok (unpacked)      djnice-fel12bit/set2/ (${#missing[@]} files)"
else
  echo "ok (already here)  djnice-fel12bit/set2/"
fi
