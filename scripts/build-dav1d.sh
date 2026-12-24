#!/usr/bin/env bash
# Builds dav1d 1.5.5 (BSD-2-Clause), VideoLAN's AV1 decoder, as a static arm64 library in
# third_party/dav1d, for Macs whose chip has no AV1 decoder (M1 and M2). FFmpeg calls it, so run
# this before scripts/build-ffmpeg.sh. Only Xcode's command-line tools are needed: dav1d's own
# build uses Meson, so its settings for Apple silicon and its list of files are given here
# instead (from its meson.build and src/meson.build). The source is checked against a pinned
# SHA-256 (VideoLAN's published digest).
set -euo pipefail

VERSION=1.5.5
SHA256=ca96b1d0ba3f01f55de7231d775892b64994ba061aaeeaaa4f662a390b3abf9e
MACOS_MIN="26.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/third_party/src"
PREFIX="$ROOT/third_party/dav1d"
DIR="$SRC/dav1d-$VERSION"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Tunnel builds on Apple Silicon only." >&2
  exit 1
fi

archive="$SRC/dav1d-$VERSION.tar.xz"
mkdir -p "$SRC"
sum() { shasum -a 256 "$1" | cut -d' ' -f1; }
if [[ ! -f "$archive" || "$(sum "$archive")" != "$SHA256" ]]; then
  curl -fL --proto '=https' --retry 3 --silent --show-error -o "$archive.part" \
    "https://downloads.videolan.org/pub/videolan/dav1d/$VERSION/dav1d-$VERSION.tar.xz"
  if [[ "$(sum "$archive.part")" != "$SHA256" ]]; then
    rm -f "$archive.part"
    echo "checksum mismatch for dav1d-$VERSION.tar.xz; not kept" >&2
    exit 1
  fi
  mv "$archive.part" "$archive"
fi
rm -rf "$DIR"
tar -xJf "$archive" -C "$SRC"
cd "$DIR"

mkdir -p build/obj
# What dav1d's build finds out about an Apple silicon Mac. (SVE instructions don't exist there.)
cat > build/config.h <<'C'
#pragma once
#define ARCH_AARCH64 1
#define ARCH_ARM 0
#define ARCH_LOONGARCH 0
#define ARCH_LOONGARCH32 0
#define ARCH_LOONGARCH64 0
#define ARCH_PPC64LE 0
#define ARCH_RISCV 0
#define ARCH_RV32 0
#define ARCH_RV64 0
#define ARCH_X86 0
#define ARCH_X86_32 0
#define ARCH_X86_64 0
#define AS_ARCH_LEVEL armv8.6-a
#define CONFIG_16BPC 1
#define CONFIG_8BPC 1
#define CONFIG_ASM_DEBUG 0
#define CONFIG_LOG 0
#define ENDIANNESS_BIG 0
#define HAVE_ALIGNED_ALLOC 1
#define HAVE_ASM 1
#define HAVE_AS_ARCHEXT_DOTPROD_DIRECTIVE 1
#define HAVE_AS_ARCHEXT_I8MM_DIRECTIVE 1
#define HAVE_AS_ARCHEXT_SVE2_DIRECTIVE 0
#define HAVE_AS_ARCHEXT_SVE_DIRECTIVE 0
#define HAVE_AS_ARCH_DIRECTIVE 1
#define HAVE_AS_FUNC 0
#define HAVE_C11_GENERIC 1
#define HAVE_CLOCK_GETTIME 1
#define HAVE_DLSYM 1
#define HAVE_DOTPROD 1
#define HAVE_ELF_AUX_INFO 0
#define HAVE_GETAUXVAL 0
#define HAVE_I8MM 1
#define HAVE_IO_H 0
#define HAVE_MEMALIGN 0
#define HAVE_POSIX_MEMALIGN 1
#define HAVE_PTHREAD_GETAFFINITY_NP 0
#define HAVE_PTHREAD_NP_H 0
#define HAVE_PTHREAD_SETAFFINITY_NP 0
#define HAVE_PTHREAD_SETNAME_NP 1
#define HAVE_PTHREAD_SET_NAME_NP 0
#define HAVE_SIGACTION 1
#define HAVE_SVE 0
#define HAVE_SVE2 0
#define HAVE_SYS_TYPES_H 1
#define HAVE_UNISTD_H 1
#define PREFIX 1
#define TRIM_DSP_FUNCTIONS 1
C
echo "#define DAV1D_VERSION \"$VERSION\"" > build/vcs_version.h

plain=(cdf cpu ctx data decode dequant_tables getbits intra_edge itx_1d lf_mask lib log mem msac obu
  pal picture qm ref refmvs scan tables thread_task warpmv wedge arm/cpu)
# Compiled twice: for 8-bit pictures, and for 10 and 12 bits.
by_depth=(cdef_apply cdef fg_apply filmgrain ipred_prepare ipred itx lf_apply loopfilter
  looprestoration lr_apply mc recon)
assembly=(itx lf_mask looprestoration_common msac refmvs cdef filmgrain ipred loopfilter
  looprestoration mc mc_dotprod cdef16 filmgrain16 ipred16 itx16 loopfilter16 looprestoration16 mc16)

flags="-arch arm64 -mmacosx-version-min=$MACOS_MIN -I. -Ibuild -Iinclude -Iinclude/dav1d -Isrc"
cflags="$flags -std=c11 -O3 -DNDEBUG -fvisibility=hidden -fomit-frame-pointer -ffast-math -fno-align-functions -Werror=missing-prototypes"
{
  for f in "${plain[@]}"; do echo "$cflags -c src/$f.c -o build/obj/${f//\//_}.o"; done
  for f in "${by_depth[@]}"; do
    for depth in 8 16; do echo "$cflags -DBITDEPTH=$depth -c src/${f}_tmpl.c -o build/obj/${f}_$depth.o"; done
  done
  for f in "${assembly[@]}"; do echo "$flags -c src/arm/64/$f.S -o build/obj/asm_$f.o"; done
} | xargs -P "$(sysctl -n hw.ncpu)" -L 1 clang

mkdir -p "$PREFIX/lib" "$PREFIX/include/dav1d"
rm -f "$PREFIX/lib/libdav1d.a"
libtool -static -no_warning_for_no_symbols -o "$PREFIX/lib/libdav1d.a" build/obj/*.o
cp include/dav1d/*.h "$PREFIX/include/dav1d/"
cp COPYING "$PREFIX/COPYING"
echo "dav1d $VERSION (BSD-2-Clause) installed in $PREFIX"
