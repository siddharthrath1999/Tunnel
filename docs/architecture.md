# Architecture

Status: draft, written for prototype 1 (December 2026). Background: [research report](research/2026-12-design-and-engine-research.md), sections B1–B3.

## The shape

```
┌──────────────────────────────────────────────────────┐
│ Tunnel.app — Swift, SwiftUI + AppKit                 │
│   Library · Player UI · Settings                     │
├──────────────────────────────────────────────────────┤
│ Render layer — Swift, deliberately thin              │
│   AVSampleBufferDisplayLayer / VideoRenderer         │
│   AVSampleBufferAudioRenderer                        │
│   AVSampleBufferRenderSynchronizer  (the clock)      │
│   Picture in Picture · Now Playing · subtitle layer  │
├──────────────────── C ABI (tunnel.h) ────────────────┤
│ Engine — Rust, platform-neutral                      │
│   tunnel-media   open files (FFmpeg): streams,       │
│                  packets, HDR and Dolby Vision data  │
│   tunnel-capi    the C interface the app calls       │
│   later: session/buffer policy, subtitles (libass),  │
│          library (SQLite), intro and credit finding  │
├──────────────────────────────────────────────────────┤
│ FFmpeg 9.1 — LGPL-only build in third_party/         │
└──────────────────────────────────────────────────────┘
```

## Why this split

- **Apple presents, Tunnel reads.** Apple's sample-buffer pipeline does hardware decoding, HDR and Dolby Vision mapping, audio/video sync, picture in picture and power-efficient full screen. It is the only public route to native Dolby Vision and picture in picture. Tunnel's job is to read every file people own and hand Apple correctly described packets.
- **Renderer calls live in Swift.** macOS 27 deprecated the classic enqueue API in favour of a Swift-concurrency Receiver API. Keeping renderer calls in a thin Swift layer means one place to support both generations.
- **The engine stays portable.** Plain Rust with a C interface, so iPad, iPhone, Apple TV and Vision Pro versions can reuse it.
- **Video crosses the boundary once.** Packets are copied once into a `CMBlockBuffer`; no per-frame calls into UI code.

## Data flow: compressed passthrough (prototype 1)

1. The engine opens the file and reports each stream: codec, time base, codec configuration (for example `hvcC`), colour tags, mastering display and content light level, and Dolby Vision configuration. Colour tags come from the container, or from the video stream's own header (the HEVC SPS) when the container has none; without them Apple treats HDR video as SDR.
2. The render layer builds a `CMFormatDescription` per stream.
   - Video: codec type (`hvc1`, `avc1`, `av01`), the configuration record as a sample-description extension atom, colour extensions (primaries, transfer function, matrix) and HDR extensions (mastering display colour volume, content light level).
   - Dolby Vision: the engine also serialises the container's Dolby Vision configuration as a 24-byte `dvcC`/`dvvC` record, added as a second atom. Profile 5 uses the `dvh1` codec type; profiles 8.x work as `hvc1` or `dvh1` (prototype 2). Apple then attaches the per-frame Dolby Vision metadata to each decoded frame, which is how the player tells that Dolby Vision is active. Apple doesn't support profile 7 (some files play only their base layer, others don't decode at all), so the engine converts it to 8.1 as it reads: it drops the enhancement layer and rewrites each RPU with the `dolby_vision` crate. Profile 7 stored as two tracks isn't converted yet.
   - Audio: compressed AAC, AC-3 and E-AC-3 go to Apple's renderer with their channel layout. For E-AC-3 the engine reads the frame headers (its FFmpeg has no E-AC-3 decoder to ask), finds the true layout and the Atmos flag, and gives Apple a `dec3` box built from them as magic cookie. Everything Apple can't take from these containers (TrueHD, DTS, FLAC, Opus, Vorbis, PCM) is decoded by FFmpeg to interleaved 32-bit float and labelled with a Core Audio channel bitmap, which matches FFmpeg's channel bits, so spatial audio places each channel correctly (prototype 4). Atmos in TrueHD plays as its 7.1 bed.
3. The engine hands over packets with presentation and decode times, duration and a keyframe flag. The render layer wraps each in a `CMSampleBuffer` and enqueues it when its renderer asks for more data.
4. The synchronizer is the master clock; the audio renderer drives its timebase.

Fallback path (later): the engine decodes with FFmpeg and hands over `CVPixelBuffer`s in the renderer's recommended format.

## Seeking

Pause the synchronizer, flush both renderers, seek the file to the keyframe at or before the target, enqueue from there with frames before the target marked "do not display", then restart the synchronizer at the target time.

## Threads

Each playback session has one serial queue in the render layer. It pulls packets from the engine and feeds each renderer when that renderer is ready. Packets for a renderer that is full wait in a small per-stream queue; reading pauses when any queue is full.

## Subtitles (prototype 3)

Rendered by libass into a separate overlay layer above the video. Never composited into Dolby Vision frames.

- The `tunnel-subtitles` crate wraps libass (built by `scripts/build-libass.sh` with Core Text fonts) and converts SRT to ASS. Each track renders, whenever its picture changes, into one premultiplied BGRA image placed in the video's rectangle; the app shows it in an sRGB layer, so white stays at normal (SDR) brightness over HDR.
- Redraws are cheap by design: the engine doesn't call libass while no event starts, ends or animates, and the app checks at most once per video frame.
- Cost: while subtitles are on screen in full screen, Apple can't use its power-saving display path (measured in prototype 3).
- Picture in picture shows only the video layer. While it's on, video that isn't Dolby Vision is decoded by VideoToolbox in the app and Core Image draws the captions into each frame (sRGB white lands at about 203 nits in HDR10, BT.2408's reference white); Dolby Vision plays there without captions, because its frames can't be drawn into. Switching re-reads from the last keyframe.
