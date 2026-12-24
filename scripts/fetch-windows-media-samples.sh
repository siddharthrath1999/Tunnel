#!/usr/bin/env bash
# Downloads six short Windows Media and Flash films into testdata/samples/windows-media (never
# committed), each checked against a pinned SHA-256: about 5 MB. The Mac's ffmpeg can't make VC-1
# or VP6, so these are FFmpeg's own FATE test samples (no licence stated): https://fate-suite.ffmpeg.org/
# Then wraps the bare streams in the containers people have, for the damaged-films test
# (crates/tunnel-capi/tests/damaged_files.rs) and for playing.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=testdata/samples/windows-media
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
mkdir -p "$OUT"

fetch() { # folder on the site, file, expected sha256
  local dest="$OUT/$2"
  if [[ -f "$dest" && "$(shasum -a 256 "$dest" | cut -d' ' -f1)" == "$3" ]]; then echo "ok (already here)  $2"; return; fi
  curl -fL --proto '=https' --retry 3 --silent --show-error -o "$dest.part" "https://fate-suite.ffmpeg.org/$1/$2"
  if [[ "$(shasum -a 256 "$dest.part" | cut -d' ' -f1)" != "$3" ]]; then
    rm -f "$dest.part"
    echo "checksum mismatch for $2; not kept" >&2
    exit 1
  fi
  mv "$dest.part" "$dest"
  echo "ok (downloaded)    $2"
}
fetch flv  Enigma_Principles_of_Lust-part.flv a0b6d22bd69054d1e7082de11a825e72739e3cdd3409a54349365bffcd3a40fb # VP6
fetch vc1  SA10143.vc1       5d4a5dff66ca45f32331810fc7f845ab0600850a0ee97d05db32572bb588222e
fetch vc1  SA20021.vc1       99098ebb84a71b3a62d48988d79169843d73dbfd12c620961ab5f1973a9f1b05
fetch vc1  ilaced_twomv.vc1  8052c6f2514d7b9e0e6322b4cde440a590cbf6c7e97487336eafa4145ba74d30 # interlaced
fetch vc1  SMM0015.rcv       67baabd762ed35f70cd70c492e83e8744d068a5a567d9b19cc509851bf9f1d44 # Windows Media 9
fetch wmv8 wmv8_x8intra.wmv  0694e4140214044fbae14116038779dbfb5d96bf82594f00ef30b4578f7ea51e

wrap() { [[ -f "$OUT/$2" ]] || "$FFMPEG" -v error -nostdin -fflags +genpts -i "$OUT/$1" -c copy "$OUT/$2"; }
wrap SA10143.vc1 SA10143.mkv
wrap SA20021.vc1 SA20021.mkv
wrap ilaced_twomv.vc1 ilaced_twomv.mkv
wrap SMM0015.rcv SMM0015.wmv
