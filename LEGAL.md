# Legal notes

This page records Tunnel's licence stack and the legal choices behind it. It is not legal advice; open questions are marked.

## Licence stack

| Component | Licence | How Tunnel uses it |
| --- | --- | --- |
| Tunnel's own code | MPL-2.0 | Everything in this repository unless marked otherwise |
| FFmpeg (libavformat, libavcodec, libswresample, libavutil) | LGPL-2.1-or-later | Built from source by `scripts/build-ffmpeg.sh` without `--enable-gpl` or `--enable-nonfree`; the script fails if either is enabled. Decoders: audio only (TrueHD/MLP, DTS, FLAC, Opus, Vorbis, Apple Lossless, PCM); MP3 and MP2 are only framed by FFmpeg and decoded by Apple |
| libass 0.17.5 | ISC | Styled subtitles; built from source by `scripts/build-libass.sh` |
| FreeType 2.15.0 (via libass) | FreeType License (chosen over its GPL option) | Font rendering |
| HarfBuzz 15.2.0 (via libass) | MIT | Text shaping |
| FriBidi 1.0.18 (via libass) | LGPL-2.1-or-later | Bidirectional text; static, so the same relinking note as FFmpeg applies |
| dav1d (planned) | BSD-2-Clause | AV1 software decoding on M1 and M2 |
| `dolby_vision` Rust crate, with bitvec, bitvec_helpers, bitstream-io, crc, tinyvec, anyhow and their small helpers | MIT (the helpers: MIT, Apache-2.0 or Zlib, all permissive) | Reads and rewrites Dolby Vision RPUs to convert profile 7 to 8.1 |

Rust dependencies and their licences: `cargo tree -e normal --format "{p} {l}"`. Release builds will bundle their licence notices, including the libass libraries' licence files (kept in `third_party/libass/licences`) and the FreeType License's required credit: "Portions of this software are copyright © The FreeType Project (www.freetype.org). All rights reserved."

**LGPL compliance.** Because Tunnel is open source, anyone can rebuild it, including against a modified FFmpeg, from this repository. Release builds will also ship the exact FFmpeg source and configuration used. *Open question:* whether signed, notarised builds need anything more for relinking; to confirm with a lawyer before the first public release.

## Methods from GPL projects, written afresh

Some of the best descriptions of what Tunnel needs come from GPL projects, so Tunnel uses their published methods and writes its own code:

- **Skip Intro and credits** (`tunnel-analysis`): episodes of a season are compared by audio fingerprint, the method Plex and Jellyfin's Intro Skipper (GPL-3.0) describe. The fingerprint is the energy-difference method published by Haitsma and Kalker (ISMIR 2002), with Tunnel's own bands, timing and matching. No Intro Skipper or Chromaprint code.
- **Automatic subtitle sync** (`tunnel-analysis`): the speech-mask and cross-correlation method that ffsubsync (MIT) publishes, written afresh. Nothing from alass (GPL-3.0).
- **Generated subtitles** use Apple's on-device Speech framework.

## Patents

Tunnel prefers Apple's system decoders (VideoToolbox and AudioToolbox), which Apple licenses, for H.264, HEVC, AC-3 and E-AC-3. *Open question:* whether to keep FFmpeg's own software H.264/HEVC decoders as a fallback for files Apple's hardware rejects; to decide with a lawyer and record here. *Open question:* FFmpeg's TrueHD and DTS (including DTS-HD) decoders are in the build since prototype 4, because Apple has no decoder for them; whether any patents still apply to decoding them in software is for the same lawyer's review.

## Trademarks

Dolby, Dolby Vision, Dolby Atmos, DTS, HDR10+ and other format names are trademarks of their owners. Tunnel names formats in plain text only, uses no logos, and does not claim certification.

## Data services (planned)

- **TMDB:** "This product uses the TMDB API but is not endorsed or certified by TMDB." TMDB's free licence is non-commercial, which fits Tunnel being free.
- **OpenSubtitles:** each person signs in with their own account; Tunnel stores no shared credentials.
