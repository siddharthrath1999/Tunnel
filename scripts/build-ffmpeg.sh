#!/usr/bin/env bash
# Builds a minimal, LGPL-only FFmpeg for Apple Silicon into third_party/ffmpeg.
# Usage: scripts/build-ffmpeg.sh            (FFMPEG_TAG=n9.1 by default)
set -euo pipefail

FFMPEG_TAG="${FFMPEG_TAG:-n9.1}"
MACOS_MIN="26.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/third_party/src/ffmpeg"
PREFIX="$ROOT/third_party/ffmpeg"
JOBS="$(sysctl -n hw.ncpu)"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Tunnel builds on Apple Silicon only." >&2
  exit 1
fi

if [[ ! -d "$SRC/.git" ]]; then
  mkdir -p "$(dirname "$SRC")"
  git clone --quiet --depth 1 --branch "$FFMPEG_TAG" https://github.com/FFmpeg/FFmpeg.git "$SRC"
fi

cd "$SRC"
make distclean >/dev/null 2>&1 || true

# Apple decodes what it can (compressed passthrough). FFmpeg decodes only the
# audio Apple can't take from these containers (prototype 4): TrueHD/MLP and
# DTS (including DTS-HD), FLAC, Opus, Vorbis and PCM, to multichannel PCM.
./configure \
  --prefix="$PREFIX" \
  --arch=arm64 --cc=clang \
  --extra-cflags="-mmacosx-version-min=$MACOS_MIN" \
  --extra-ldflags="-mmacosx-version-min=$MACOS_MIN" \
  --enable-static --disable-shared \
  --disable-programs --disable-doc --disable-network \
  --disable-autodetect --enable-zlib \
  --enable-videotoolbox --enable-audiotoolbox \
  --disable-everything \
  --enable-protocol=file \
  --enable-demuxer=matroska,mov,mpegts,avi,ivf \
  --enable-parser=hevc,h264,av1,vp9,mpeg4video,mpegvideo,ac3,aac,dca,mlp,opus,flac,vorbis,mpegaudio \
  --enable-bsf=extract_extradata,hevc_mp4toannexb,h264_mp4toannexb \
  --enable-decoder=truehd,mlp,dca,flac,opus,vorbis,alac,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_f64le,pcm_f64be

# Licence guard: Tunnel only ships LGPL-2.1-or-later FFmpeg builds.
if grep -Eq '^#define CONFIG_(GPL|NONFREE|VERSION3) 1' config.h; then
  echo "Refusing to build: this FFmpeg configuration is not LGPL-2.1-or-later." >&2
  exit 1
fi

make -j"$JOBS" >/dev/null
make install >/dev/null
echo "FFmpeg $FFMPEG_TAG (LGPL-2.1-or-later) installed in $PREFIX"
