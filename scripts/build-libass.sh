#!/usr/bin/env bash
# Builds libass, the styled-subtitle renderer, and the three libraries it
# needs as static arm64 libraries in third_party/libass (prototype 3):
#
#   libass 0.17.5    ISC
#   FreeType 2.15.0  FreeType License (FTL), chosen over its GPL option
#   HarfBuzz 15.2.0  MIT
#   FriBidi 1.0.18   LGPL-2.1-or-later
#
# Fonts come from macOS through Core Text, so there is no Fontconfig. Only
# Xcode's command-line tools are needed: HarfBuzz is compiled as its single
# documented source file, and the other three use their release tarballs'
# configure scripts, with dependencies passed directly instead of through
# pkg-config (a stand-in answers its version check). Sources are checked against pinned SHA-256s (GitHub's published
# digests; FreeType's matched on two mirrors).
set -euo pipefail

MACOS_MIN="26.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JOBS="$(sysctl -n hw.ncpu)"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Tunnel builds on Apple Silicon only." >&2
  exit 1
fi

# FreeType's and libtool's build systems can't cope with spaces in paths
# (this repo lives under "Samsung T7/Claude Code"), so build through a
# space-free link. Everything is still written inside the repository.
if [[ "$ROOT" == *" "* ]]; then
  LINK="${TMPDIR:-/tmp}/tunnel-build-$(id -u)"
  ln -sfn "$ROOT" "$LINK"
  ROOT="$LINK"
fi
SRC="$ROOT/third_party/src"
PREFIX="$ROOT/third_party/libass"

export CC=clang CXX=clang++
export CFLAGS="-O2 -arch arm64 -mmacosx-version-min=$MACOS_MIN"
export CXXFLAGS="$CFLAGS"
export LDFLAGS="-arch arm64 -mmacosx-version-min=$MACOS_MIN"

# The configure scripts insist on pkg-config even when every dependency is
# passed directly; this stand-in satisfies the check and finds nothing.
mkdir -p "$SRC"
printf '%s\n' '#!/bin/sh' 'case "$1" in --version) echo 0.29.2 ;; --atleast-pkgconfig-version) exit 0 ;; *) exit 1 ;; esac' >"$SRC/pkg-config-stand-in"
chmod +x "$SRC/pkg-config-stand-in"
export PKG_CONFIG="$SRC/pkg-config-stand-in"

fetch() { # $1 file name, $2 URL, $3 expected sha256
  local dest="$SRC/$1"
  mkdir -p "$SRC"
  if [[ -f "$dest" && "$(shasum -a 256 "$dest" | cut -d' ' -f1)" == "$3" ]]; then
    return
  fi
  curl -fL --proto '=https' --retry 3 --silent --show-error -o "$dest.part" "$2"
  if [[ "$(shasum -a 256 "$dest.part" | cut -d' ' -f1)" != "$3" ]]; then
    rm -f "$dest.part"
    echo "checksum mismatch for $1; not kept" >&2
    exit 1
  fi
  mv "$dest.part" "$dest"
}

unpack() { # $1 tarball; prints the fresh source directory
  local dir="$SRC/${1%.tar.xz}"
  rm -rf "$dir"
  tar -xJf "$SRC/$1" -C "$SRC"
  echo "$dir"
}

fetch freetype-2.15.0.tar.xz \
  https://download.savannah.gnu.org/releases/freetype/freetype-2.15.0.tar.xz \
  93cd47eb719c325107f2d3cf087d06299e944c3b48a40b55537302304dea1dd5
fetch fribidi-1.0.18.tar.xz \
  https://github.com/fribidi/fribidi/releases/download/v1.0.18/fribidi-1.0.18.tar.xz \
  1de5e8073d035388b71d0b2d452b1da1f8caeea8a7702997b401fe1b6250727f
fetch harfbuzz-15.2.0.tar.xz \
  https://github.com/harfbuzz/harfbuzz/releases/download/15.2.0/harfbuzz-15.2.0.tar.xz \
  e2ec49090744383cdbe7df808c1cedaafba06a97be8dc4211fe546ba585f12cb
fetch libass-0.17.5.tar.xz \
  https://github.com/libass/libass/releases/download/0.17.5/libass-0.17.5.tar.xz \
  2dca25c0e0c837ddf00b52011b3f82cac1e4ddd3ad018227806b0c2288864acc

rm -rf "$PREFIX"
mkdir -p "$PREFIX/lib" "$PREFIX/include" "$PREFIX/licences"

# FreeType, with no optional dependencies (and so no loop with HarfBuzz).
# Its experimental HVF driver needs Apple's libhvf from newer SDKs; Tunnel
# runs on macOS 26, so the header check is answered "no" to keep it off.
dir="$(unpack freetype-2.15.0.tar.xz)"
(
  cd "$dir"
  ac_cv_header_hvf_Scaler_h=no ./configure --prefix="$PREFIX" --enable-static --disable-shared \
    --without-zlib --without-bzip2 --without-png --without-harfbuzz --without-brotli >/dev/null
  make -j"$JOBS" >/dev/null
  make install >/dev/null
  cp docs/FTL.TXT "$PREFIX/licences/FreeType-FTL.txt"
)

# FriBidi.
dir="$(unpack fribidi-1.0.18.tar.xz)"
(
  cd "$dir"
  ./configure --prefix="$PREFIX" --enable-static --disable-shared --disable-deprecated >/dev/null
  make -j"$JOBS" -C lib >/dev/null
  make -C lib install >/dev/null
  cp COPYING "$PREFIX/licences/FriBidi-LGPL-2.1.txt"
)

# HarfBuzz: one translation unit with FreeType support, flags as in its meson.build.
dir="$(unpack harfbuzz-15.2.0.tar.xz)"
(
  cd "$dir/src"
  $CXX $CXXFLAGS -std=c++11 -fno-exceptions -fno-rtti -fno-threadsafe-statics \
    -fvisibility-inlines-hidden -DHAVE_FREETYPE=1 -DHAVE_FT_GET_VAR_BLEND_COORDINATES=1 \
    -DHAVE_FT_DONE_MM_VAR=1 -DHAVE_FT_GET_TRANSFORM=1 -I"$PREFIX/include/freetype2" \
    -c harfbuzz.cc -o "$PREFIX/harfbuzz.o"
  ar rcs "$PREFIX/lib/libharfbuzz.a" "$PREFIX/harfbuzz.o"
  rm "$PREFIX/harfbuzz.o"
  mkdir -p "$PREFIX/include/harfbuzz"
  cp hb.h hb-*.h "$PREFIX/include/harfbuzz/"
  cp ../COPYING "$PREFIX/licences/HarfBuzz-MIT.txt"
)

# libass, with Core Text for fonts.
dir="$(unpack libass-0.17.5.tar.xz)"
(
  cd "$dir"
  FREETYPE_CFLAGS="-I$PREFIX/include/freetype2" FREETYPE_LIBS="-L$PREFIX/lib -lfreetype" \
  FRIBIDI_CFLAGS="-I$PREFIX/include/fribidi" FRIBIDI_LIBS="-L$PREFIX/lib -lfribidi" \
  HARFBUZZ_CFLAGS="-I$PREFIX/include/harfbuzz" HARFBUZZ_LIBS="-L$PREFIX/lib -lharfbuzz -lc++" \
    ./configure --prefix="$PREFIX" --enable-static --disable-shared \
    --disable-fontconfig --disable-libunibreak --enable-coretext >/dev/null
  make -j"$JOBS" >/dev/null
  make install >/dev/null
  cp COPYING "$PREFIX/licences/libass-ISC.txt"
)

# Only the static libraries and headers are kept.
rm -rf "$PREFIX/bin" "$PREFIX/share" "$PREFIX/lib/pkgconfig"
find "$PREFIX/lib" -name '*.la' -delete
echo "libass 0.17.5 with FreeType 2.15.0, HarfBuzz 15.2.0 and FriBidi 1.0.18 installed in third_party/libass"
ls "$PREFIX/lib"
