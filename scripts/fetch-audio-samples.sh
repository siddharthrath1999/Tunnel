#!/usr/bin/env bash
# Downloads FFmpeg's free surround and Atmos test files (FATE samples, no
# licence stated) into testdata/samples/ffmpeg-fate-audio/ (never committed),
# checks pinned SHA-256s, and copies each into Matroska (and the Dolby Digital
# Plus one into MP4 too), since Tunnel's FFmpeg reads containers, not bare
# streams. About 7.4 MB to download.
#
#   atmos.thd                       Dolby TrueHD with Dolby Atmos, 7.1 bed   59 KB
#   master_audio_7.1_24bit.dts      DTS-HD Master Audio, 7.1 (wide)         6.6 MB
#   dtsx_7.1.4_24bit.dts            DTS-HD Master Audio with DTS:X           18 KB
#   x96_xxch_71_24_96_3840.dtshd    DTS-HD High Resolution, 7.1, 96 kHz      36 KB
#   the_great_wall_7.1.eac3         Dolby Digital Plus with Dolby Atmos     723 KB
#
# The copies need an ffmpeg command-line tool (only used to make test media).
set -euo pipefail

FFMPEG="${FFMPEG:-ffmpeg}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/samples/ffmpeg-fate-audio"
mkdir -p "$OUT"

fetch() { # $1 path on fate-suite.ffmpeg.org, $2 expected sha256
  local dest="$OUT/$(basename "$1")" got
  if [[ -f "$dest" && "$(shasum -a 256 "$dest" | cut -d' ' -f1)" == "$2" ]]; then
    echo "ok (already here)  $(basename "$1")"
    return
  fi
  curl -fL --proto '=https' --retry 3 --silent --show-error -o "$dest.part" "https://fate-suite.ffmpeg.org/$1"
  got="$(shasum -a 256 "$dest.part" | cut -d' ' -f1)"
  if [[ "$got" != "$2" ]]; then
    rm -f "$dest.part"
    echo "checksum mismatch for $(basename "$1") (got $got); not kept" >&2
    exit 1
  fi
  mv "$dest.part" "$dest"
  echo "ok (downloaded)    $(basename "$1")"
}

fetch truehd/atmos.thd 020c9b9e67f80de105663af191740f8b60f550107c9f765b632f4cd5efb1c6ab
fetch dts/master_audio_7.1_24bit.dts 227f1008f9529b2bdf937ce856d2562d0128162ac930e2579ef4b8fd7474ee18
fetch dts/dtsx_7.1.4_24bit.dts f3b5ac8a758fbf341805d00878a91507c4c663f9466a1bb56a5a3a93813da517
fetch dts/dcadec-suite/x96_xxch_71_24_96_3840.dtshd c8c1ddabb3850f4ff3d25bbed94259a2b53c0336ce0f2b0185a65761f82346a2
fetch eac3/the_great_wall_7.1.eac3 d698981ddc1c10e65d234dd6a02ff2b0f4c88787595c9d3e5adf7f097f2c9e50

for f in atmos.thd master_audio_7.1_24bit.dts dtsx_7.1.4_24bit.dts x96_xxch_71_24_96_3840.dtshd the_great_wall_7.1.eac3; do
  "$FFMPEG" -hide_banner -loglevel error -y -i "$OUT/$f" -map 0:a -c copy "$OUT/${f%.*}.mkv"
done
"$FFMPEG" -hide_banner -loglevel error -y -i "$OUT/the_great_wall_7.1.eac3" -map 0:a -c copy "$OUT/the_great_wall_7.1.mp4"
echo "ok (copied into MKV, and MP4 for Dolby Digital Plus)"
