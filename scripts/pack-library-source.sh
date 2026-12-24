#!/bin/bash
# Packs the exact source of the open-source libraries built into Tunnel, for attaching to
# each GitHub release beside the disk image (LEGAL.md, "LGPL compliance"):
#   build/Tunnel-<version>-library-source.tar
# FFmpeg from its official tag (git archive of third_party/src/ffmpeg), and the dav1d, libass,
# FreeType, HarfBuzz and FriBidi archives scripts/build-dav1d.sh and scripts/build-libass.sh
# downloaded (checksums pinned there), with the three build scripts, which hold the exact
# configure lines.
#
#   scripts/pack-library-source.sh    (after the three build scripts)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

plist() { /usr/libexec/PlistBuddy -c "Print :$1" app/Info.plist 2>/dev/null || true; }
VERSION=$(plist CFBundleShortVersionString)
RELEASE=$(plist TunnelReleaseName)
SUFFIX=""
if [[ "$RELEASE" =~ ^Beta\ ([0-9]+)$ ]]; then SUFFIX="-beta.${BASH_REMATCH[1]}"; fi
NAME="Tunnel-$VERSION$SUFFIX-library-source"

FFMPEG=third_party/src/ffmpeg
TAG=$(git -C "$FFMPEG" describe --tags --exact-match HEAD)
[ -z "$(git -C "$FFMPEG" status --porcelain --untracked-files=no)" ] || { echo "FFmpeg's source has changes." >&2; exit 1; }

WORK="build/$NAME"
rm -rf "$WORK"; mkdir -p "$WORK"
whole() { xz -t "$1" 2>/dev/null && [ "$(xz -dc "$1" 2>/dev/null | head -c 1024 | wc -c)" -eq 1024 ]; }
# The copies go first: on the external drive this is built on, xz writing the first file into a
# new folder has left it empty while reporting success. So each archive is checked, and
# FFmpeg's is made again if it didn't come out whole.
cp scripts/build-dav1d.sh scripts/build-ffmpeg.sh scripts/build-libass.sh "$WORK/"
for archive in dav1d-1.5.5 libass-0.17.5 freetype-2.15.0 harfbuzz-15.2.0 fribidi-1.0.18; do
  cp "third_party/src/$archive.tar.xz" "$WORK/"
done
FFMPEG_ARCHIVE="$WORK/ffmpeg-${TAG#n}.tar.xz"
for try in 1 2 3; do
  git -C "$FFMPEG" archive --format=tar --prefix="ffmpeg-${TAG#n}/" HEAD | xz -6 > "$FFMPEG_ARCHIVE"
  whole "$FFMPEG_ARCHIVE" && break
  rm -f "$FFMPEG_ARCHIVE"
done
for archive in "$WORK"/*.tar.xz; do
  whole "$archive" || { echo "$(basename "$archive") is empty or damaged." >&2; exit 1; }
done
[ -f "$FFMPEG_ARCHIVE" ] || { echo "FFmpeg's source didn't come out whole." >&2; exit 1; }
cat > "$WORK/README.txt" <<TEXT
The source of the open-source libraries in Tunnel $VERSION${RELEASE:+ ($RELEASE)}

Tunnel links these libraries statically. This is their exact source, as built:

  ffmpeg-${TAG#n}.tar.xz       FFmpeg ${TAG#n}, LGPL 2.1 or later (official tag $TAG)
  dav1d-1.5.5.tar.xz        dav1d, BSD 2-Clause
  libass-0.17.5.tar.xz      libass, ISC
  freetype-2.15.0.tar.xz    FreeType, FreeType License
  harfbuzz-15.2.0.tar.xz    HarfBuzz, MIT
  fribidi-1.0.18.tar.xz     FriBidi, LGPL 2.1 or later

build-dav1d.sh, build-ffmpeg.sh and build-libass.sh are the scripts that built them, with
the exact configure lines. FFmpeg is built without --enable-gpl and without --enable-nonfree.

To rebuild Tunnel against your own changes to any of them, get Tunnel's source:
https://github.com/siddharthrath1999/Tunnel (Mozilla Public License 2.0), put the
changed library where these scripts install it, and run scripts/build-app.sh.
TEXT
(cd build && tar -cf "$NAME.tar" "$NAME")
for archive in "$WORK"/*.tar.xz; do   # and whole again inside the pack
  tar -xOf "build/$NAME.tar" "$NAME/$(basename "$archive")" | xz -t ||
    { echo "$(basename "$archive") came out damaged in the pack: run this again." >&2; exit 1; }
done
(cd build && shasum -a 256 "$NAME.tar" > "$NAME.tar.sha256")
rm -rf "$WORK"
echo "made build/$NAME.tar ($(du -h "build/$NAME.tar" | cut -f1))"
