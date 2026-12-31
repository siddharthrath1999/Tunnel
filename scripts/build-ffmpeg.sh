#!/usr/bin/env bash
# Builds a minimal, LGPL-only FFmpeg for Apple Silicon into third_party/ffmpeg.
# Usage: scripts/build-ffmpeg.sh            (FFMPEG_TAG=n9.1 by default)
# Run scripts/build-dav1d.sh first: FFmpeg decodes AV1 with it.
set -euo pipefail

FFMPEG_TAG="${FFMPEG_TAG:-n9.1}"
MACOS_MIN="26.0"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/third_party/src/ffmpeg"
PREFIX="$ROOT/third_party/ffmpeg"
JOBS="$(sysctl -n hw.ncpu)"
DAV1D="$ROOT/third_party/dav1d"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Tunnel builds on Apple Silicon only." >&2
  exit 1
fi

if [[ ! -f "$DAV1D/lib/libdav1d.a" ]]; then
  echo "dav1d not found in $DAV1D. Run scripts/build-dav1d.sh first." >&2
  exit 1
fi

if [[ ! -d "$SRC/.git" ]]; then
  mkdir -p "$(dirname "$SRC")"
  git clone --quiet --depth 1 --branch "$FFMPEG_TAG" https://github.com/FFmpeg/FFmpeg.git "$SRC"
fi

cd "$SRC"
make distclean >/dev/null 2>&1 || true

# FFmpeg asks pkg-config where dav1d is. This answers for it, so nothing has to be installed,
# with a path from here: FFmpeg's build can't take one with spaces in it.
cat > ffbuild/find-dav1d <<'FIND'
#!/bin/sh
case "$*" in
  --version) echo 1.0 ;;
  *--exists*dav1d*) ;;
  *--cflags*) echo "-I../../dav1d/include" ;;
  *--libs*) echo "-L../../dav1d/lib -ldav1d" ;;
  *--variable=includedir*) echo "../../dav1d/include" ;;
  *) exit 1 ;;
esac
FIND
chmod +x ffbuild/find-dav1d

# Apple decodes what it can (compressed passthrough): H.264, HEVC and, where the chip does it,
# AV1. FFmpeg decodes the rest.
#   Pictures: AV1 (with dav1d), VP8, VP9, MPEG-1, MPEG-2, MPEG-4 (Xvid, DivX), the older DivX 3
#     and Windows Media kinds, VC-1, Flash's (Sorenson H.263, VP6), ProRes and Motion JPEG.
#   Sound: TrueHD/MLP, DTS (including DTS-HD), FLAC, Opus, Vorbis, Apple Lossless, Windows Media
#     Audio, PCM (Blu-ray's and DVD's too), and what old AVI and Flash files hold.
#   It makes one sound itself: Dolby Digital Plus, for surround sound on its way to a TV (AirPlay),
#     where Apple's own formats don't go. The rest of that stream is Tunnel's and macOS's work.
#   Subtitles kept as pictures: Blu-ray's (PGS), DVD's (VobSub), TV's (DVB) and DivX's (XSUB).
#   Files: MKV and WebM, MP4 and MOV, transport streams, program streams (.mpg, .vob), AVI,
#     Windows Media and Flash, and subtitle files beside a film (.sup, .idx with its .sub).
#     The three raw kinds at the end are only there to recognise a
#     program stream's picture: Tunnel doesn't open such files themselves (tunnel-media).
pictures=libdav1d,vp8,vp9,mpeg1video,mpeg2video,mpeg4,msmpeg4v1,msmpeg4v2,msmpeg4v3,wmv1,wmv2,wmv3,vc1,flv,h263,vp6,vp6f,vp6a,prores,mjpeg
sound=truehd,mlp,dca,flac,opus,vorbis,alac,wmav1,wmav2,wmapro,wmalossless,wmavoice
sound+=,pcm_s16le,pcm_s16be,pcm_s24le,pcm_s24be,pcm_s32le,pcm_s32be,pcm_f32le,pcm_f32be,pcm_f64le,pcm_f64be
sound+=,pcm_bluray,pcm_dvd,pcm_u8,pcm_alaw,pcm_mulaw,adpcm_ms,adpcm_ima_wav,adpcm_swf,nellymoser,speex
subtitles=pgssub,dvdsub,dvbsub,xsub
./configure \
  --prefix="$PREFIX" \
  --arch=arm64 --cc=clang \
  --extra-cflags="-mmacosx-version-min=$MACOS_MIN" \
  --extra-ldflags="-mmacosx-version-min=$MACOS_MIN" \
  --enable-static --disable-shared \
  --disable-programs --disable-doc --disable-network \
  --disable-autodetect --enable-zlib \
  --enable-videotoolbox --enable-audiotoolbox \
  --enable-libdav1d --pkg-config=ffbuild/find-dav1d \
  --disable-everything \
  --enable-protocol=file \
  --enable-demuxer=matroska,mov,mpegts,mpegps,avi,asf,flv,ivf,sup,vobsub,mpegvideo,h264,hevc \
  --enable-parser=hevc,h264,av1,vp8,vp9,mpeg4video,mpegvideo,vc1,ac3,aac,dca,mlp,opus,flac,vorbis,mpegaudio,dvdsub,dvbsub \
  --enable-bsf=extract_extradata,hevc_mp4toannexb,h264_mp4toannexb \
  --enable-decoder="$pictures,$sound,$subtitles" \
  --enable-encoder=eac3

# Licence guard: Tunnel only ships LGPL-2.1-or-later FFmpeg builds.
if grep -Eq '^#define CONFIG_(GPL|NONFREE|VERSION3) 1' config.h; then
  echo "Refusing to build: this FFmpeg configuration is not LGPL-2.1-or-later." >&2
  exit 1
fi

make -j"$JOBS" >/dev/null
make install >/dev/null
echo "FFmpeg $FFMPEG_TAG (LGPL-2.1-or-later) installed in $PREFIX"
