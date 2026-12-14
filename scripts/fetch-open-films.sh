#!/usr/bin/env bash
# Downloads six of Blender Studio's open films into testdata/open-films/ (never committed)
# and checks each one against a pinned SHA-256. About 760 MB to download. The website's
# short clips (10 to 15 seconds each) are cut from these.
#
#   Spring (2019).mp4                     1920 x 804, 7 min 44 s    110 MB
#   Charge (2022).mp4                     3840 x 1608 (4K), 4 min 22 s   192 MB
#   Sprite Fright (2021).mp4              1920 x 804, 10 min 29 s   111 MB
#   Tears of Steel (2012).mp4             1920 x 800, 12 min 14 s   248 MB
#   Caminandes S01E02 Gran Dillama.mp4    1920 x 1080, 2 min 26 s    47 MB
#   Caminandes S01E03 Llamigos.mp4        1920 x 1080, 2 min 30 s    51 MB
#
# All from Blender's own video site, video.blender.org, which offers them for download.
# Blender Studio shares its films under Creative Commons Attribution: free to show and
# share, also commercially, with the credit "(CC) Blender Foundation | studio.blender.org".
# Their logos and title logos are not covered, so the clips leave them out.
#
# Files already present with the right checksum are not downloaded again.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/testdata/open-films"
SITE=https://video.blender.org/download/web-videos

fetch() { # $1 file on the site, $2 name under $OUT, $3 expected sha256
  local url="$SITE/$1" dest="$OUT/$2" want="$3" got
  if [[ -f "$dest" && "$(shasum -a 256 "$dest" | cut -d' ' -f1)" == "$want" ]]; then
    echo "ok (already here)  $2"
    return
  fi
  mkdir -p "$OUT"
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

fetch 3d95fb3d-c866-42c8-9db1-fe82f48ccb95-804.mp4 "Spring (2019).mp4" \
  9d11691b30a9fd192205224e9b0b59f918f33043ae600a791c9c6c1909d42309
fetch 04da454b-9893-4184-98f3-248d00625efe-1608.mp4 "Charge (2022).mp4" \
  4288be5a6737379b1c16b95b56708bd288c72097665797b2beff1c40ec5ba3e2
fetch a69d68a5-a0e0-4a80-9d66-49f093c97aaf-804.mp4 "Sprite Fright (2021).mp4" \
  85af52d5f82976256d5f091aea4cf276a3d8599d14d36bae5d51e43a9acfd076
fetch 8533ea43-4271-4a57-9694-e9d0b35e1aa1-800.mp4 "Tears of Steel (2012).mp4" \
  727f3af5a80ae9763426eb8ae9b5559b0a266cf5dc20b9442dd1973f90e26193
fetch fb70d459-48d2-4db5-adba-813c84f9200a-1080.mp4 "Caminandes S01E02 Gran Dillama.mp4" \
  7c0f22495d7e6d33576068af668aa887e4dfbe38690c8f6b75ae953c9df80aea
fetch 23f3ef79-15dc-44c5-aa45-cf92e78a4509-1080.mp4 "Caminandes S01E03 Llamigos.mp4" \
  5d57bf180186a1e2923d34824aae00f19d3ea658564e6e5ff36636f535375e66
