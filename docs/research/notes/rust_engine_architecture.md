# Rust video engine on macOS with a Swift/SwiftUI app: ecosystem, interop and architecture (as of 11 December 2026)

> How this was researched: crate versions, release dates, licences and download counts come from the crates.io API, and repo activity comes from the GitHub API. Both were queried on 2026-12-11. Primary files were read directly: FFmpeg `configure`, `LICENSE.md` and `ffplay.c` (release/9.1 branch), mpv `options.rst`, WebKit and Chromium media sources, and Apple's DocC metadata. The shared web-search budget ran out part-way through, so a few items could not be checked. They are listed under each section's Gaps. "STALE" means no crates.io release in the 12 months before 2026-12-11.

---

## 1. FFmpeg from Rust: binding crates, FFmpeg 8.x/9.x support, LGPL builds for macOS arm64, linking/XCFramework bundling, companion libraries

### Takeaway
ffmpeg-next and ffmpeg-sys-next are the only Rust bindings that already support FFmpeg 9.1. Version 9.1.0 shipped on 2026-11-11 and commits continued to 2026-12-10. rsmpeg is still on FFmpeg 8.0 on crates.io (last release 2025-08-24), and ffmpeg-the-third stops at 9.0.

An LGPL FFmpeg simply means building without `--enable-gpl` and `--enable-nonfree` (and without `--enable-version3` unless LGPLv3 is acceptable). FFmpeg's `configure` lists exactly which libraries and filters those switches pull in.

The companion libraries are all compatible with an MPL-2.0 app: dav1d (BSD-2), libass (ISC), FreeType (FTL or GPLv2, your choice), FriBidi (LGPL-2.1), libunibreak (Zlib) and libplacebo (LGPL-2.1). libplacebo, however, has no Metal backend.

### Cited Findings

#### Binding crates (crates.io snapshot, 2026-12-11)
| Crate | Latest (date) | FFmpeg versions | Licence | Activity / notes |
|---|---|---|---|---|
| `ffmpeg-next` / `ffmpeg-sys-next` | 9.1.0 / 9.1.1 (2026-11-11) | 3.4 → 9.1 (crate major.minor tracks FFmpeg) | WTFPL | ~2.87M downloads in 90 days; commits to 2026-12-10 — [crates.io](https://crates.io/crates/ffmpeg-next), [crates.io](https://crates.io/crates/ffmpeg-sys-next) |
| `ffmpeg-the-third` / `-sys-the-third` | 6.0.0+ffmpeg-9.0 (2026-08-09) | 5.1 → 9.0 | WTFPL | MSRV 1.80; last push 2026-08-09 — [crates.io](https://crates.io/crates/ffmpeg-the-third), [README](https://github.com/shssoichiro/ffmpeg-the-third) |
| `rsmpeg` | 0.18.0+ffmpeg.8.0 (2025-08-24), **STALE** | 6, 7, 7.1, 8 (features); no `ffmpeg9` feature on master | MIT | MSRV 1.81; one commit since Aug 2025 (2026-12-11) — [crates.io](https://crates.io/crates/rsmpeg), [Cargo.toml](https://github.com/larksuite/rsmpeg/blob/master/Cargo.toml) |
| `rusty_ffmpeg` (rsmpeg's -sys) | 0.17.0+ffmpeg.8.1 (2026-04-10) | up to `ffmpeg8_1` feature on master | MIT | — [crates.io](https://crates.io/crates/rusty_ffmpeg), [Cargo.toml](https://github.com/CCExtractor/rusty_ffmpeg/blob/master/Cargo.toml) |
| `ac-ffmpeg` | 0.19.0 (2025-05-16), **STALE** | — | MIT | 3.8k downloads in 90 days — [crates.io](https://crates.io/crates/ac-ffmpeg) |
| `libmpv2` (libmpv bindings, alternative path) | 7.0.1 (2026-11-07) | via mpv | LGPL-2.1 | — [crates.io](https://crates.io/crates/libmpv2) |
| `gstreamer` (gstreamer-rs) | 0.25.4 (2026-09-21) | n/a | MIT OR Apache-2.0 | MSRV 1.92 — [crates.io](https://crates.io/crates/gstreamer) |

- **ffmpeg-next, recent activity:** "Add support for ffmpeg 9.1" (2026-11-11), "CI: test FFmpeg 9.1 via docker image" (2026-11-30) and "format: make StreamIo::set_interrupt public (#303)" (2026-12-10). Most recent commits are by outside contributors; the owner merges CI changes — [commits](https://github.com/zmwangx/rust-ffmpeg/commits/master)
- **ffmpeg-next README (stale text):** it still says the crate is "in maintenance mode… currently from 3.4 til 8.0". It also says it is "in maintenance-only mode for the most part", that crate major and minor versions track FFmpeg's, and it invites experienced collaborators — [README](https://github.com/zmwangx/rust-ffmpeg)
- **Conflicting claim:** ffmpeg-the-third's README calls ffmpeg-next "abandoned". That is contradicted by ffmpeg-next's 9.0.1 (Oct 2026) and 9.1.0 (Nov 2026) releases — [ffmpeg-the-third README](https://github.com/shssoichiro/ffmpeg-the-third); [ffmpeg-next commits](https://github.com/zmwangx/rust-ffmpeg/commits/master)
- **rsmpeg's own description:** "a thin and safe layer above the FFmpeg's Rust bindings, its main goal is to safely expose FFmpeg inner APIs in Rust as much as possible". Its master README still says "Supported FFmpeg versions are 6.*, 7.*", while the 0.18.0 docs say 6/7/8 with `ffmpeg8` as the default — [README](https://github.com/larksuite/rsmpeg); [docs.rs](https://docs.rs/crate/rsmpeg/0.18.0)

#### FFmpeg release timeline
- **Tag commit dates:** n8.0 2025-08-21, n8.1 2026-03-16, n9.0 2026-08-03, n9.1 2026-11-19. Point releases exist up to n8.1.4 and n9.0.3, and the branches are release/8.0, 8.1, 9.0 and 9.1 — [FFmpeg tags](https://github.com/FFmpeg/FFmpeg/tags)
- **FFmpeg 9.0 "Lei"** was reported released on 4 Aug 2026 — [Phoronix](https://www.phoronix.com/news/FFmpeg-9.0-Released); [J-B Kempf](https://jbkempf.com/blog/2026/ffmpeg-9.0/)
- **9.0 features relevant to a player:** VideoToolbox-accelerated ProRes RAW decoding, a bitstream filter that splits multilayer Dolby Vision HEVC, SMPTE 2094-50 dynamic metadata and native animated WebP. Library majors were bumped (libavcodec 63, libavformat 63, libavutil 61). These come from secondary press and were not checked against FFmpeg's Changelog — [Linuxiac](https://linuxiac.com/ffmpeg-9-0-released-with-animated-webp-decoding-and-new-hardware-acceleration/); [LinuxCompatible](https://www.linuxcompatible.org/story/ffmpeg-90-lei-released-library-bumps-and-dev-impact/)
- **9.0.1** was a maintenance release — [UbuntuHandbook](https://ubuntuhandbook.org/index.php/2026/08/ffmpeg-9-0-1-released/)

#### LGPL rules (primary sources)
- **LICENSE.md (release/9.1):**
  - "Most files in FFmpeg are under the GNU Lesser General Public License version 2.1 or later".
  - GPL parts are "not used by default, you have to explicitly pass `--enable-gpl`". `--enable-version3` switches the licence to (L)GPLv3.
  - Three libjpeg-derived files require crediting the IJG in documentation if you ship only executables.
  - Source: [LICENSE.md](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/LICENSE.md)
- **`configure` (release/9.1) licence lists, verbatim:**
  - GPL externals: `avisynth frei0r libcdio libdavs2 libdvdnav libdvdread librubberband libvidstab libx264 libx265 libxavs libxavs2 libxvid`
  - Non-free externals: `decklink libfdk_aac libfdk_xhe_aac libmpeghdec`
  - Externals that force version 3: `gmp libaribb24 libastcenc liblensfun libopencore_amrnb libopencore_amrwb libvo_amrwbenc mbedtls rkmpp`
  - GPLv3 externals: `libsmbclient`
  - Non-free hwaccel: `cuda_nvcc cuda_sdk`
  - Source: [configure](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/configure)
- **Filters that depend on `gpl`** (unavailable in an LGPL build): blackframe, boxblur, colormatrix, cover_rect, cropdetect, delogo, eq, find_rect, fspp, histeq, hqdn3d, interlace, kerndeint, mcdeint, mpdecimate, mptestsrc, nnedi, owdenoise, perspective, phase, pp7, pullup, repeatfields, sab, signature, smartblur, spp, stereo3d, super2xsai, tinterlace, uspp and vaguedenoiser — [configure](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/configure)
- **Apple components in `configure`:**
  - `videotoolbox_deps="corefoundation coremedia corevideo VTDecompressionSessionDecodeFrame"`
  - `videotoolbox_hwaccel_extralibs="-framework QuartzCore"`
  - `audiotoolbox_outdev`, `avfoundation_indev` and `coreimage_filter` (the last links OpenGL)
  - The Metal shader compiler is `xcrun -sdk macosx metal`
  - Source: [configure](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/configure)
- **FFmpeg's LGPL compliance checklist** includes:
  - build without `--enable-gpl` and `--enable-nonfree`
  - "use dynamic linking"
  - distribute the exact matching source, a changes diff and a text file with the configure line
  - credit FFmpeg as LGPLv2.1 on download pages and in the About box
  - don't rename the libraries to obfuscated names
  - repeat these checks for any LGPL external library compiled in
  - "Ensure your program uses no GPL libraries, notably libx264"
  - It also notes that patent risk varies by jurisdiction.
  - Source: [ffmpeg.org/legal](https://ffmpeg.org/legal.html)
- **MPL-2.0 alongside (L)GPL:**
  - MPL code "can be combined with (L)GPL code… by creating a 'Larger Work' under the terms of Section 3.3", unless the author marked it "Incompatible With Secondary Licenses". Code is not incompatible by default.
  - Executables built from MPL source "may be distributed under a license of your choosing" as long as recipients are told where the source is.
  - Source: [MPL 2.0 FAQ](https://www.mozilla.org/en-US/MPL/2.0/FAQ/)

#### Bundling precedents (FFmpeg/mpv packaged for Apple)
- **MPVKit** (latest release 1.1.0-n9.0.2, 2026-10-07; badges show mpv v0.41.0 and FFmpeg n9.0.2):
  - Builds mpv and FFmpeg as XCFrameworks for iOS, macOS, tvOS, Catalyst and visionOS, with `make build platform=ios,macos`.
  - Ships an LGPL flavour and a GPL flavour (the GPL one adds Samba).
  - Consumes them via SwiftPM `.binaryTarget(... "Libmpv.xcframework.zip")`.
  - Its README warns that MPVKit "is only suitable for learning libmpv and will not be maintained too frequently", and says mpv's Metal support is "only a patch (#7857)".
  - Source: [MPVKit](https://github.com/mpvkit/MPVKit)
- **kingslay/FFmpegKit** (GPL-3.0 per GitHub, pushed 2026-11-25) packages FFmpeg and mpv libraries for iOS, macOS, tvOS and visionOS. **KSPlayer** (GPL-3.0) is "based on AVPlayer and FFmpeg" with HLG, HDR10, HDR10+ and Dolby Vision support — [FFmpegKit](https://github.com/kingslay/FFmpegKit); [KSPlayer](https://github.com/kingslay/KSPlayer)
- **arthenica/ffmpeg-kit** is archived on GitHub (last release 2023-09-18) — [ffmpeg-kit](https://github.com/arthenica/ffmpeg-kit)
- Mac players for reference: mpv v0.42.0 (2026-11-05) — [mpv releases](https://github.com/mpv-player/mpv/releases); IINA v1.5.2 (2026-11-29), GPL-3.0, "The modern video player for macOS" — [IINA](https://github.com/iina/iina)

#### Companion C libraries
| Library | Latest / activity | Licence | Notes |
|---|---|---|---|
| dav1d | 1.5.4 (Jul 2026), Arch ships 1.5.5 (Nov 2026) | BSD-2-Clause | — [GitHub mirror](https://github.com/videolan/dav1d), [Phoronix](https://phoronix.com/news/dav1d-1.5.4), [Arch](https://archlinux.org/packages/extra-testing/x86_64/dav1d/) |
| libass | 0.17.5 (2026-06-24) | ISC | `configure.ac` requires FreeType ≥ 9.17.3 (libtool version), FriBidi ≥ 0.19.1 and HarfBuzz ≥ 1.2.3. libunibreak and fontconfig are optional, and CoreText and DirectWrite font providers exist — [libass](https://github.com/libass/libass), [configure.ac](https://github.com/libass/libass/blob/master/configure.ac) |
| FreeType | — | Choice of FreeType License (FTL) or GPLv2 ("you must choose one of the two") | — [LICENSE.TXT](https://gitlab.freedesktop.org/freetype/freetype/-/blob/master/LICENSE.TXT) |
| FriBidi | — | LGPL-2.1 | — [GitHub](https://github.com/fribidi/fribidi) |
| libunibreak | — | Zlib | — [GitHub](https://github.com/adah1972/libunibreak) |
| HarfBuzz | — | GitHub reports NOASSERTION (see Gaps) | — [GitHub](https://github.com/harfbuzz/harfbuzz) |
| libplacebo | v7.387.0 (2026-10-25) | LGPL-2.1 | Source backends are `d3d11 glsl gpu opengl vulkan` only, with no Metal — [GitHub](https://github.com/haasn/libplacebo) |
| MoltenVK (Vulkan on Metal, needed if libplacebo is used on Apple) | — | Apache-2.0 | — [GitHub](https://github.com/KhronosGroup/MoltenVK) |

### Inferences
- **Binding choice.**
  - Build a thin internal safe wrapper over `ffmpeg-sys-next` 9.1.x, and use `ffmpeg-next` only where its wrappers fit.
  - Avoid tying the engine to rsmpeg, which has no FFmpeg 9 support and a 15-month release gap.
  - A player touches a small part of the API: avformat open/read/seek with a custom AVIOContext, avcodec send/receive with a VideoToolbox hw device, swresample, and side data (HDR, Dolby Vision configuration and RPU). A narrow wrapper keeps FFmpeg major upgrades (such as the ABI bump at 9.0) cheap.
  - Alternatively, generate your own `-sys` crate with bindgen against the exact FFmpeg headers you build. Many players use FFmpeg's C API directly in this way.
- **Pin FFmpeg 9.1 (release/9.1)**, and track point releases. ffmpeg-next 9.1.0 was published eight days before the n9.1 tag, so it was presumably built against the branch. Re-run the bindings' CI against your pinned tag.
- **LGPL build recipe** (untested sketch; check option names with `./configure --help`):
  - `--enable-videotoolbox --enable-audiotoolbox --enable-libdav1d --disable-programs --disable-doc --disable-avdevice --enable-pic`
  - `--cc="xcrun -sdk macosx clang" --extra-cflags="-arch arm64 -mmacosx-version-min=26.0"`
  - Plus `--enable-shared` or `--enable-static` (see below).
  - Never pass `--enable-gpl` or `--enable-nonfree`. Avoid anything in the version-3 list unless LGPLv3 is acceptable; mbedtls is in that list, which matters later for HTTPS.
  - The GPL list contains libdvdnav and libdvdread, so DVD-Video menu/IFO support through FFmpeg would turn the build GPL.
- **Static or dynamic linking.**
  - FFmpeg's checklist says "use dynamic linking", which is written mainly with proprietary apps in mind.
  - In a fully open-source MPL-2.0 app, users can always relink, so static linking is defensible (an LGPL-2.1 §6 argument, not legal advice).
  - Shipping FFmpeg and FriBidi as dynamic frameworks inside the app (for example, an XCFramework of `.framework` dylibs) follows FFmpeg's checklist literally and keeps each library visibly replaceable.
  - Whichever you choose, ship FFmpeg's source tarball, configure line and patches with each release, and credit FFmpeg in the About box.
- **Subtitles.** Use libass with the CoreText font provider on macOS (no fontconfig) plus FreeType under the FTL. FTL has an attribution requirement; check its text.
- **libplacebo is optional on Apple.** Using it means MoltenVK (Vulkan on Metal) and its quirks. A native Metal path (or Apple's own renderers, see §4 and §6) avoids that dependency. mpv on macOS carries the same constraint; MPVKit calls its Metal support only a patch.

### Gaps
- FFmpeg 9.0 and 9.1 features were taken from secondary press; the primary `Changelog` was not read. The search budget ran out before 9.1 release coverage could be found.
- HarfBuzz's licence text was not fetched (GitHub reports NOASSERTION). It is widely understood to be MIT-style ("Old MIT"), but verify `COPYING`.
- Not verified: how much of VideoToolbox hw-frame handling and Dolby Vision/HDR side data `ffmpeg-next` exposes safely. Plan to use `ffmpeg-sys-next` for those.
- Not researched: App Store-specific LGPL compliance, and whether the patent risks noted in `legal.html` affect free distribution.

---

## 2. AV1 software decoding: dav1d vs rav1d (2026)

### Takeaway
Ship dav1d (through FFmpeg's libdav1d wrapper or the `dav1d` crate) as the software AV1 decoder. It is BSD-2, released steadily through 2026, and its maintainers have also started an AV2 decoder.

rav1d is actively developed (59 commits in 2026) but has had no release since 1.1.0 in May 2025. Its last published measurements show it about 6% slower than dav1d, both on x86_64 (2024) and single-threaded on an M3 (2025).

M3 and later chips have AV1 in the media engine, so VideoToolbox can handle AV1 there. M1 and M2 Macs need software decoding.

### Cited Findings
- **rav1d release state:** 1.1.0 was published on crates.io on 2025-05-07 (GitHub release 2025-05-06), BSD-2-Clause, MSRV 1.79 — [crates.io](https://crates.io/crates/rav1d); [releases](https://github.com/memorysafety/rav1d/releases)
- **rav1d in 2026:** 59 commits, the latest on 2026-12-10, including "Restore 1.1.0 types of `Rav1dSequenceHeader`'s color fields" and "Correct the comment on the deprecated `rav1d::src` module" — [commits](https://github.com/memorysafety/rav1d/commits/main)
- **rav1d build notes:** the README says it needs a nightly compiler for `arm` and `riscv64`, the `asm` feature "enables optimized assembly routines", and x86 builds need nasm — [README](https://github.com/memorysafety/rav1d)
- **Prossimo performance post (10 Sep 2024):**
  - The c2rust-transpiled code was 3.8% slower than C. Overhead peaked near 11% during the move to safe Rust and was then "under 6% now on x86_64".
  - Benchmark: Chimera 8-bit 1080p on a Ryzen 7700X with 8 threads. The authors say Apple and Android ARM gave similar results but publish no ARM figures.
  - rav1d reuses dav1d's assembly, and Rust accounts for about half of decode time with assembly enabled.
  - Overhead sources named: bounds checks (small), dynamic dispatch into assembly, lock contention, stack spills and buffer initialisation.
  - Source: [memorysafety.org](https://www.memorysafety.org/blog/rav1d-performance-optimization/)
- **Performance bounty:** $20,000, set against a gap of about 5%. Changes to the shared assembly were off-limits. The contest "concluded on December 31, 2025", and no results announcement was found — [bounty post](https://www.memorysafety.org/blog/rav1d-perf-bounty/); [rules](https://www.memorysafety.org/rav1d-bounty-official-rules/)
- **Apple Silicon data point (22 May 2025, M3 MacBook Air, `--threads 1`, Chimera 1080p):**
  - rav1d took 73.914 s against dav1d 1.5.1's 67.912 s, about 9% slower.
  - Two micro-optimisations (`MaybeUninit` scratch buffers in the NEON CDEF path, and byte-wise `PartialEq`) brought rav1d to 72.182 s, leaving a gap of about 6%.
  - Source: [Ohad Ravid](https://ohadravid.github.io/posts/2025-05-rav1d-faster)
- **dav1d status:**
  - 1.5.4 shipped in July 2026 — [Phoronix](https://phoronix.com/news/dav1d-1.5.4)
  - Distributions carry 1.5.5 as of November 2026 — [Arch](https://archlinux.org/packages/extra-testing/x86_64/dav1d/)
  - VideoLAN published an AV2 decoder, dav2d, in May 2026 — [Phoronix](https://phoronix.com/news/dav2d-open-source-av2-decode); [J-B Kempf](https://jbkempf.com/blog/2026/dav2d/)
  - Rust bindings: `dav1d` 0.12.1 and `dav1d-sys` 0.9.1 (2026-11-28), MIT, MSRV 1.85 — [crates.io](https://crates.io/crates/dav1d)
- **Hardware AV1 on the Mac:** in the M3 family, "for the first time, the media engine supports AV1 decoding" (30 Oct 2023) — [Apple Newsroom](https://www.apple.com/newsroom/2023/10/apple-unveils-m3-m3-pro-and-m3-max-the-most-advanced-chips-for-a-personal-computer/)
- **Supplemental decoders:** `VTRegisterSupplementalVideoDecoderIfAvailable(_:)` "Registers a video decoder for the specified codec type, if one exists on the current system". It is available on macOS 11.0+ and iOS, tvOS and visionOS 26.2+ — [Apple docs](https://developer.apple.com/documentation/videotoolbox/vtregistersupplementalvideodecoderifavailable(_:))

### Inferences
- **Decoder selection:** try VideoToolbox AV1 first (M3+), then dav1d. On M1 and M2, 4K60 10-bit AV1 in software is the heaviest real-world load; dav1d's frame and tile threading is the reason to prefer it there. Leave dav1d's thread count adaptive and watch for thermal throttling on fanless Airs.
- **rav1d as an option:** it is attractive for the memory-safety story, but adopt it only if a new release appears, it can sit behind FFmpeg's libdav1d wrapper (or you call it directly), and Apple Silicon benchmarks show parity. Its 2026 commits restoring 1.1.0 API types suggest a compatible release is being prepared, but that is speculation.
- **Codec licences:** dav1d's BSD-2 licence puts no extra obligations on an MPL-2.0 app beyond attribution.

### Gaps
- No 2026 rav1d-versus-dav1d benchmark on Apple Silicon was found, and no rav1d 2026 news (search budget exhausted).
- Not verified: whether rav1d 1.1 is a binary drop-in for the dav1d C API used by FFmpeg's `libdav1d.c`.
- Not verified: whether macOS ships a supplemental AV1 software decoder for M1/M2 that VideoToolbox could use. The registration API exists; which codecs it registers for AV1 was not checked.

---

## 3. Pure-Rust crates useful to a player (maturity and licences)

### Takeaway
The mature, maintained pure-Rust pieces are:
- symphonia for audio (MPL-2.0, but no AC-3, E-AC-3, DTS or TrueHD, so it cannot replace FFmpeg for film audio)
- `dolby_vision` and `hdr10plus` for HDR metadata (MIT, actively released)
- `re_mp4` and `mp4-atom` for MP4
- notify, rusqlite, sqlx, reqwest and cpal/coreaudio-rs

Subtitle and libass crates are weak:
- the `libass` bindings were last released in 2020
- `aspasia`, the best multi-format parser, was last released in mid-2024

Matroska support in pure Rust is limited to a WebM-compatible subset.

### Cited Findings
Crates.io snapshot 2026-12-11; "dl/90d" is downloads in the last 90 days.

| Crate | Latest (date) | Licence | What it is / maturity signal |
|---|---|---|---|
| `symphonia` | 0.6.1 (2026-08-13) | MPL-2.0 | Pure-Rust demux and audio decode; MSRV 1.85; 13.3M dl/90d — [crates.io](https://crates.io/crates/symphonia) |
| `mp4parse` (Mozilla) | 0.17.0 (2023-05-29), **STALE on crates.io** | MPL-2.0 | Repo still active (pushed 2026-11-24) — [crates.io](https://crates.io/crates/mp4parse), [GitHub](https://github.com/mozilla/mp4parse-rust) |
| `mp4` (alfg) | 0.14.0 (2023-08-01), **STALE** | MIT | — [crates.io](https://crates.io/crates/mp4) |
| `re_mp4` | 0.6.0 (2026-11-27) | MIT | MSRV 1.92 — [crates.io](https://crates.io/crates/re_mp4) |
| `mp4-atom` | 0.17.1 (2026-11-04) | MIT OR Apache-2.0 | MSRV 1.88 — [crates.io](https://crates.io/crates/mp4-atom) |
| `matroska` | 0.30.1 (2026-04-15) | MIT/Apache-2.0 | — [crates.io](https://crates.io/crates/matroska) |
| `matroska-demuxer` | 0.8.1 (2026-08-07) | Zlib OR MIT OR Apache-2.0 | — [crates.io](https://crates.io/crates/matroska-demuxer) |
| `webm-iterable` | 0.7.1 (2026-08-28) | MIT | — [crates.io](https://crates.io/crates/webm-iterable) |
| `dolby_vision` | 3.4.0 (2026-08-12) | MIT | MSRV 1.88; dovi_tool 2.3.4 released 2026-09-10 — [crates.io](https://crates.io/crates/dolby_vision), [dovi_tool](https://github.com/quietvoid/dovi_tool) |
| `hdr10plus` | 2.1.5 (2025-12-27) | MIT | MSRV 1.85 — [crates.io](https://crates.io/crates/hdr10plus) |
| `libass` / `libass-sys` | 0.2.0 / 0.1.2 (2020-11-21), **STALE (abandoned)** | ISC | — [crates.io](https://crates.io/crates/libass) |
| `aspasia` | 0.2.1 (2024-06-30), **STALE** | 0BSD | — [crates.io](https://crates.io/crates/aspasia) |
| `subparse` | 0.7.0 (2021-04-11), **STALE** | MPL-2.0 | — [crates.io](https://crates.io/crates/subparse) |
| `srtlib` | 0.2.0 (2024-08-18), **STALE** | MIT OR Apache-2.0 | — [crates.io](https://crates.io/crates/srtlib) |
| `rusty-chromaprint` | 0.3.0 (2024-10-26), **STALE** | MIT | — [crates.io](https://crates.io/crates/rusty-chromaprint) |
| `coreaudio-rs` | 0.14.2 (2026-04-29) | MIT/Apache-2.0 | 15.1M dl/90d — [crates.io](https://crates.io/crates/coreaudio-rs) |
| `cpal` | 0.18.2 (2026-08-16) | Apache-2.0 | MSRV 1.85 — [crates.io](https://crates.io/crates/cpal) |
| `notify` | 9.0.0 (2026-11-21) | CC0-1.0 | MSRV 1.91 — [crates.io](https://crates.io/crates/notify) |
| `rusqlite` | 0.44.0 (2026-12-10) | MIT | MSRV 1.89 — [crates.io](https://crates.io/crates/rusqlite) |
| `sqlx` | 0.9.1 (2026-11-18) | MIT OR Apache-2.0 | MSRV 1.94 — [crates.io](https://crates.io/crates/sqlx) |
| `reqwest` | 0.13.5 (2026-09-08) | MIT OR Apache-2.0 | MSRV 1.85 — [crates.io](https://crates.io/crates/reqwest) |

- **symphonia support matrix** (README ratings):

  | Item | Rating |
  |---|---|
  | **Formats** | |
  | WAV | Excellent |
  | AIFF, ISO/MP4, OGG | Great |
  | CAF, MKV/WebM | Good |
  | **Codecs** | |
  | FLAC, MP3, PCM, Vorbis | Excellent |
  | AAC-LC, ALAC, MP1, MP2 | Great |
  | ADPCM | Good |
  | HE-AAC, HE-AACv2, Opus, WavPack | in work or not started |

  AC-3, E-AC-3, DTS and TrueHD are not listed. NEON SIMD is an opt-in feature (`opt-simd-neon`). Source: [README](https://github.com/pdeljanov/Symphonia)
- **re_mp4:**
  - "does NOT decode the video".
  - A fork of the `mp4` crate with code ported from mp4box.js.
  - Aimed at WebCodecs-based Rust players.
  - Source: [README](https://github.com/rerun-io/re_mp4)
- **matroska-demuxer:** "For simplicity only the elements supported by both Matroska and WebM are supported" — [README](https://github.com/hasenbanck/matroska-demuxer)
- **dolby_vision** is a "Library to read & write Dolby Vision metadata". It comes as a Rust crate and as a C library (`libdovi`, built with cargo-c) — [README](https://github.com/quietvoid/dovi_tool/tree/main/dolby_vision)
- **dovi_tool conversion modes:**

  | Mode | Effect |
  |---|---|
  | 1 | MEL-compatible |
  | 2 | Profile 8.1-compatible; removes luma/chroma mapping for profile 7 FEL |
  | 3 | Profile 5 to 8.1 |
  | 5 | Profile 8.1 while preserving mapping (the old mode 2) |

  Source: [dovi_tool README](https://github.com/quietvoid/dovi_tool)
- **hdr10plus** is a "Library to read & write HDR10+ metadata. Also known as SMPTE ST2094-40" — [README](https://github.com/quietvoid/hdr10plus_tool/tree/main/hdr10plus)
- **aspasia:**
  - Parses SubRip (.srt), ASS v4+, SSA v4, WebVTT and MicroDVD.
  - Detects the format automatically and converts between formats.
  - Has utilities for time shifting.
  - Parsing is deliberately lenient.
  - Source: [README](https://github.com/ylysyym/aspasia)
- **rusty-chromaprint** describes itself as "an in-progress port of chromaprint" — [README](https://github.com/darksv/rusty-chromaprint)

### Inferences
- **FFmpeg stays the demuxer of record.** Matroska features a library player needs (ordered chapters, attachments carrying ASS fonts, many codec IDs) and film audio codecs are not covered by the pure-Rust crates above.
- **Where pure-Rust crates fit:**
  - Fast metadata or library scanning without opening FFmpeg (`mp4-atom`/`re_mp4` and `matroska` for durations, tracks and tags). Validate against FFmpeg results.
  - Dolby Vision RPU handling (`dolby_vision`, for profile 7 to 8.1 conversion before handing to VideoToolbox) and HDR10+ parsing (`hdr10plus`).
  - Audio fingerprinting for duplicate or intro detection (`rusty-chromaprint`, still marked in-progress).
- **Subtitles:** for SRT, ASS and WebVTT, either use FFmpeg's subtitle decoders feeding libass, or `aspasia` for sidecar files. Expect to fork or vendor, since all the dedicated crates are STALE. Write your own `bindgen` libass-sys rather than using `libass` 0.2.0.
- **Library database:** `rusqlite` (synchronous, simple, bundled SQLite) suits an embedded desktop library better than `sqlx` (async, MSRV 1.94). That is a judgement call. All MSRVs above are well below Rust 1.99.

### Gaps
- Not checked: `lofty` (tags), `rtrb`/`ringbuf` (lock-free audio rings), `crossbeam-channel`, `bytes`, `memmap2`, dedicated WebVTT crates, and PGS/VobSub parsers.
- No pure-Rust Matroska crate was verified for chapters, attachments or EBML lacing completeness.
- No `rav1d`/`dav1d`-style pure-Rust video decoders other than AV1 were evaluated (out of scope).

---

## 4. Apple frameworks from Rust: objc2 and the objc2-* crates; Rust vs Swift for platform work

### Takeaway
`objc2` 0.6.5 is mature and very widely used (about 82M downloads in 90 days). The auto-generated framework crates (AVFoundation, CoreMedia, VideoToolbox, Metal, QuartzCore, CoreVideo, IOSurface, CoreAudio and others) were all last published as 0.3.2 on 2025-10-04, over 14 months ago, even though the repo is active and was updated to the Xcode 27.2 SDK on 2026-12-10. That makes them usable but a lagging snapshot.

Every Apple API the data plane needs exists on macOS and on the iOS, tvOS and visionOS targets the engine will reuse:
- AVSampleBufferVideoRenderer (macOS 14, iOS 17, tvOS 17, visionOS 1)
- AVSampleBufferRenderSynchronizer and AVSampleBufferAudioRenderer
- CMTimebase, VTDecompressionSession, CVMetalTextureCache
- CAMetalDisplayLink (macOS 14 and later)

### Cited Findings
- **objc2 crate family (crates.io):**
  - `objc2` 0.6.5 (2026-10-05), MIT, MSRV 1.71, about 82.0M dl/90d.
  - `block2` 0.6.2 (2025-10-04).
  - `dispatch2` 0.3.1 (2026-02-26).
  - Framework crates, all 0.3.2 published 2025-10-04 under Zlib OR Apache-2.0 OR MIT: `objc2-av-foundation` (2.4M dl/90d), `objc2-core-media` (2.9M), `objc2-video-toolbox` (443k), `objc2-core-video` (8.9M), `objc2-io-surface` (44.9M), `objc2-metal` (29.7M), `objc2-quartz-core` (49.5M), `objc2-audio-toolbox`, `objc2-core-audio`, `objc2-media-player` and `objc2-av-kit`.
  - Source: [crates.io objc2](https://crates.io/crates/objc2); [crates.io objc2-av-foundation](https://crates.io/crates/objc2-av-foundation); [crates.io objc2-video-toolbox](https://crates.io/crates/objc2-video-toolbox)
- **Repo activity:**
  - Commits "Update to Xcode 27.2" (2026-12-10), "Add 'static bound to more dispatch2 callbacks (#896)" (2026-11-21) and "Allow signature-bound Clippy lints on define_class! methods (#891)" (2026-11-21).
  - The unreleased `objc2` changelog includes a **BREAKING** change to `define_class!` ivar syntax, `&CStr` support in method signatures, and `Result<T, Retained<NSError>>` returns from `define_class!`.
  - Source: [commits](https://github.com/madsmtm/objc2/commits/main); [CHANGELOG](https://github.com/madsmtm/objc2/blob/main/crates/objc2/CHANGELOG.md)
- **What the framework crates are:** "(mostly) autogenerated interfaces to Apple's Objective-C frameworks". They "use `block2::Block` in the public API", and Apple's documentation remains canonical — [docs.rs: about the framework crates](https://docs.rs/objc2/latest/objc2/topics/about_generated/index.html)
- **Apple API availability** (from Apple's DocC metadata):

  | API | Apple's abstract | Availability |
  |---|---|---|
  | `AVSampleBufferVideoRenderer` | "enqueues video sample buffers for rendering" | macOS 14.0, iOS 17.0, tvOS 17.0, visionOS 1.0 — [Apple](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer) |
  | `AVSampleBufferRenderSynchronizer` | "synchronize multiple queued sample buffers to a single timeline" | macOS 10.13+ and all other platforms — [Apple](https://developer.apple.com/documentation/avfoundation/avsamplebufferrendersynchronizer) |
  | `AVSampleBufferAudioRenderer` | "decompress audio and play compressed or uncompressed audio" | macOS 10.13+ — [Apple](https://developer.apple.com/documentation/avfoundation/avsamplebufferaudiorenderer) |
  | `AVSampleBufferDisplayLayer` | — | macOS 10.8+, tvOS 10.2+, visionOS 1.0 — [Apple](https://developer.apple.com/documentation/avfoundation/avsamplebufferdisplaylayer) |
  | `CAMetalDisplayLink` | — | macOS 14.0, iOS 17.0, tvOS 17.0, visionOS 1.0 — [Apple](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink) |
  | `CMTimebase` | "A model of a timeline under application control" | — [Apple](https://developer.apple.com/documentation/coremedia/cmtimebase) |
  | `VTDecompressionSession` | — | — [Apple](https://developer.apple.com/documentation/videotoolbox/vtdecompressionsession) |
  | `CVMetalTextureCache` | — | — [Apple](https://developer.apple.com/documentation/corevideo/cvmetaltexturecache) |
  | `CAEDRMetadata` | EDR tone-mapping metadata | iOS 16, macOS 10.15, visionOS 1.0; **tvOS is not listed** — [Apple](https://developer.apple.com/documentation/quartzcore/caedrmetadata) |
  | `AVPictureInPictureController.ContentSource` | — | macOS 12.0+ — [Apple](https://developer.apple.com/documentation/avkit/avpictureinpicturecontroller/contentsource-swift.class) |
  | `AVPlayerItemVideoOutput` | — | macOS 10.8+ — [Apple](https://developer.apple.com/documentation/avfoundation/avplayeritemvideooutput) |

- **WebKit's Mac media path** (`MediaPlayerPrivateMediaSourceAVFObjC.mm`):
  - Uses `AVSampleBufferRenderSynchronizer`, `AVSampleBufferAudioRenderer` and `AVSampleBufferDisplayLayer`.
  - Its `VideoMediaSampleRenderer` drives `WebCoreDecompressionSession` (wrapping `VTDecompressionSession`) into `AVSampleBufferVideoRenderer`/`AVSampleBufferDisplayLayer`.
  - It uses `CMTimebase` timers, `requestMediaDataWhenReady`, `expectMinimumUpcomingSampleBufferPresentationTime` and `copyDisplayedPixelBuffer`.
  - Source: [MediaPlayerPrivateMediaSourceAVFObjC.mm](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/platform/graphics/avfoundation/objc/MediaPlayerPrivateMediaSourceAVFObjC.mm); [VideoMediaSampleRenderer.mm](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/platform/graphics/cocoa/VideoMediaSampleRenderer.mm)

### Inferences
- **Do platform work in Rust (via objc2) for the data plane:** VTDecompressionSession (or FFmpeg's videotoolbox hwaccel), CMSampleBuffer and CMFormatDescription creation, AVSampleBuffer renderers and synchronizer, CMTimebase, CoreAudio, IOSurface and CVPixelBuffer. That keeps the engine identical on iPad, iPhone, Apple TV and Vision Pro, and it keeps Swift concurrency out of real-time paths.
- **Do platform work in Swift for the app:** SwiftUI and AppKit UI, AVKit (PiP UI, AVRoutePickerView), MediaPlayer Now Playing and remote commands, sandbox security-scoped bookmarks for external drives, menus and window management. Any Swift-only API cannot be reached from objc2.
- **Pin `objc2-*` 0.3.2 for now, or use a git dependency.** Budget for a breaking upgrade when the Xcode 27-era release lands; the unreleased changelog already contains breaking `define_class!` changes. For APIs newer than 0.3.2's SDK snapshot, hand-declare them with `extern_class!`/`msg_send!`.
- **Platform caveat:** `CAEDRMetadata` is not listed for tvOS. A custom Metal HDR path that relies on it may not port to Apple TV, whereas AVSampleBuffer renderers handle HDR on every platform. This is an inference from the availability lists.

### Gaps
- The docs page fetched did not cover the safety model of the generated crates (which methods are `unsafe`) or the exact SDK they were generated from. Not verified that `objc2-av-foundation` 0.3.2 includes `AVSampleBufferVideoRenderer`, though it is likely given the API dates from 2023.
- No production video app built on objc2's AVFoundation bindings was identified. Heavy `objc2-metal` and `objc2-quartz-core` downloads most likely come from graphics stacks such as wgpu and winit (inference).

---

## 5. Swift and Rust interop, packaging for Xcode, per-frame costs, zero-copy frames, production experience

### Takeaway
Use UniFFI (MPL-2.0, v0.33.0 in November 2026) for the control-plane API. It supports async functions, foreign-implemented traits (callbacks), objects and errors, and it is what Bitwarden, Matrix/Element X and Mozilla ship on iOS.

Do not send frames or audio buffers through UniFFI: compound types are serialised through `RustBuffer`. Keep the data plane entirely in Rust, or use a few hand-written C-ABI functions (cbindgen) that pass retained CoreFoundation pointers such as CVPixelBuffer, IOSurface or the renderer layer.

Package the Rust static library (plus FFmpeg and its dependencies) as an XCFramework consumed by a local Swift package. This is the pattern Signal, Bitwarden and Mozilla use.

### Cited Findings

#### UniFFI
- **Release and changes:**
  - `uniffi` 0.33.0, MPL-2.0. The CHANGELOG dates v0.33.0 to 2026-11-20; crates.io shows the publish on 2026-11-25.
  - New in 0.33: `uniffi_parse_rs` (generates bindings by parsing Rust source, with no build step) and "remote trait interfaces".
  - Breaking in 0.33: bindings' module names now default to the library name rather than the package name.
  - Unreleased: a panic while dropping an async future is now caught instead of aborting.
  - Source: [CHANGELOG](https://github.com/mozilla/uniffi-rs/blob/main/CHANGELOG.md); [crates.io](https://crates.io/crates/uniffi)
- **Async:**
  - Rust `async fn` maps to Swift async/await. "The foreign bindings supply the executor", and there is "no requirement for a Rust event loop".
  - Async methods on foreign-implemented traits are supported.
  - Cancellation is not supported: "We don't directly support cancellation in UniFFI even when the underlying platforms do"; the advice is a library-level `cancel()`.
  - Source: [UniFFI futures](https://mozilla.github.io/uniffi-rs/latest/futures.html)
- **Async callback internals:** UniFFI creates a oneshot channel and passes the leaked sender to the foreign side, which completes it through a callback — [async overview](https://mozilla.github.io/uniffi-rs/latest/internals/async-overview.html)
- **Foreign trait methods** cannot take references: "all parameters must be passed by value" — [foreign_traits.md](https://github.com/mozilla/uniffi-rs/blob/main/docs/manual/src/foreign_traits.md)
- **Serialisation and design priorities:** strings and other compound types are lowered to a `RustBuffer` (serialised); see "Lifting, Lowering and Serialization". The design principles say "Performance is a feature, but not a deal-breaker" — [lifting_and_lowering.md](https://github.com/mozilla/uniffi-rs/blob/main/docs/manual/src/internals/lifting_and_lowering.md); [design_principles.md](https://github.com/mozilla/uniffi-rs/blob/main/docs/manual/src/internals/design_principles.md)
- **Recent Swift fixes:** 0.31.1 fixed an async memory leak in Swift, and 0.31.2 fixed a strict-concurrency warning on callback-interface tables (per search-result summary of the CHANGELOG) — [CHANGELOG](https://github.com/mozilla/uniffi-rs/blob/main/CHANGELOG.md)
- **Xcode integration doc:** add build phases that compile the crate to a static library and run `uniffi-bindgen`, then include the generated bridging header. It admits "configuring Xcode to compile the Rust crate into a staticlib is beyond the scope of this document" and points to the example `xc-universal-binary.sh`. The Swift docs folder also has `uniffi-bindgen-swift.md` and `configuration.md` — [xcode.md](https://github.com/mozilla/uniffi-rs/blob/main/docs/manual/src/swift/xcode.md); [Swift docs folder](https://github.com/mozilla/uniffi-rs/tree/main/docs/manual/src/swift)

#### Alternatives
- **swift-bridge:**
  - 0.1.59 (2026-01-06), Apache-2.0/MIT, last push 2026-09-05, 101 open issues.
  - Bridges `String`, `Option`, `Result`, structs, classes, async functions and generics.
  - The book notes "There is no zero-copy way to construct a Swift `String` from a byte buffer", and that `Copy` types can be passed "by copying the bytes instead of allocating".
  - Source: [crates.io](https://crates.io/crates/swift-bridge); [README](https://github.com/chinedufn/swift-bridge); [book: String](https://github.com/chinedufn/swift-bridge/blob/master/book/src/built-in/string/README.md); [book: opaque types](https://github.com/chinedufn/swift-bridge/blob/master/book/src/bridge-module/opaque-types/README.md)
- **cbindgen** 0.29.4 (2026-06-09), MPL-2.0 — [crates.io](https://crates.io/crates/cbindgen)
- **swift-rs** 1.0.9 (2026-10-10), MIT OR Apache-2.0, 12.9M dl/90d — [crates.io](https://crates.io/crates/swift-rs)
- **cargo-swift** 0.11.1 (2026-05-20), described as "A cargo plugin to easily build Swift packages from Rust code" — [GitHub](https://github.com/antoniusnaumann/cargo-swift)

#### Production apps with Rust cores
- **Signal (libsignal):**
  - The Swift binding is "implemented on top of the C FFI produced by rust/bridge/ffi/".
  - Swift code is built from source, while "the Rust library is distributed separately as a prebuilt XCFramework" via `.binaryTarget(url:checksum:)`.
  - If the Swift package and binary versions differ, "linking will fail with an undefined `signal_ffi_version_X_Y_Z` symbol".
  - New APIs need `build_ffi.sh --generate-ffi`.
  - Latest release v0.109.3 (2026-12-10), AGPL-3.0.
  - Source: [libsignal swift/README](https://github.com/signalapp/libsignal/blob/main/swift/README.md); [GitHub](https://github.com/signalapp/libsignal)
- **Mozilla (Firefox for iOS):**
  - `rust-components-swift`, the "Swift Package for distributing Mozilla's Rust-based application components" against "a pre-compiled binary release", is now deprecated and archived (archived 2025-12-02): "firefox-ios gets releases directly from application-services now".
  - application-services v163.0 was released 2026-12-03.
  - Source: [rust-components-swift](https://github.com/mozilla/rust-components-swift); [application-services](https://github.com/mozilla/application-services)
- **Bitwarden:** `sdk-internal` contains `bitwarden-uniffi`, `bitwarden-ffi`, `bitwarden-uniffi-error` and a `uniffi-bindgen` crate. The Swift package `sdk-swift` publishes per-build releases (for example `v4.0.0-10261-c2ee901` on 2026-12-11) — [sdk-internal](https://github.com/bitwarden/sdk-internal); [sdk-swift](https://github.com/bitwarden/sdk-swift)
- **Element X iOS (Matrix):** "Next generation Matrix client for iOS built with SwiftUI on top of matrix-rust-sdk". The FFI crate "uses uniffi to build the matrix bindings". Latest releases: element-x-ios release/26.12.0 (2026-12-02) and matrix-sdk 0.20.0 (2026-11-25) — [element-x-ios](https://github.com/element-hq/element-x-ios); [matrix-sdk-ffi README](https://github.com/matrix-org/matrix-rust-sdk/blob/main/bindings/matrix-sdk-ffi/README.md)
- **1Password:** 1Password 8 for iOS "was written with a combination of SwiftUI and Rust", with the shared Rust "1Password Core". The aim was to move nearly everything except the UI into it. 1Password also open-sourced Typeshare for cross-language type generation — [1Password blog](https://blog.1password.com/1password-8-the-story-so-far); [Typeshare](https://blog.1password.com/typeshare-for-rust)

### Inferences
- **Per-frame call cost:**
  - A plain C-ABI call (cbindgen) is a direct function call, nanoseconds per call.
  - A UniFFI call passing only primitives or object handles adds a `RustCallStatus` out-parameter and handle bookkeeping, still microseconds at most. Calls with strings or records pay serialisation and allocation.
  - At 24–120 fps, even 10 µs per frame is negligible. The real risks are allocation, locking and actor hops on the audio render thread and the vsync path.
  - Design rule: no Swift code on the audio render thread, no UniFFI calls per audio buffer, and UI position updates batched to about 4–10 Hz.
- **Zero-copy frame handoff:**
  - Hardware frames (and software frames uploaded into IOSurface-backed `CVPixelBuffer`s) can be passed as retained CF pointers.
  - In Rust: `CFRetained<CVPixelBuffer>` (objc2-core-video).
  - Across the C ABI: `*mut c_void` plus an explicit retain/release contract.
  - In Swift: `Unmanaged<CVPixelBuffer>.fromOpaque(ptr).takeRetainedValue()`.
  - Metal wraps the same IOSurface via `CVMetalTextureCache` without a CPU copy.
  - Preferred design: Swift hands the engine a renderer or layer once (or the engine creates one and returns it), and Rust enqueues `CMSampleBuffer`s itself, so no frame ever crosses into Swift.
- **Interop layering:**
  - UniFFI for commands and queries: async `open`, `seek`, `set_track`, library queries.
  - A foreign trait for the event sink: state, position, tracks, errors and buffering.
  - Three or four `extern "C"` functions (cbindgen) for pointer handoff (layer or renderer, IOSurface thumbnails).
  - swift-bridge is a credible alternative, but its pre-1.0 status and slower cadence make UniFFI the lower-risk choice. UniFFI's MPL-2.0 licence also matches the app.
- **Packaging, from production practice:**
  1. Build `staticlib`s per target with cargo. Start with `aarch64-apple-darwin`; later add iOS device and simulator slices, then tvOS and visionOS.
  2. Merge them with FFmpeg, dav1d and libass archives (`libtool -static`), or keep FFmpeg as dynamic frameworks for LGPL clarity.
  3. Run `xcodebuild -create-xcframework`.
  4. Generate Swift sources with `uniffi-bindgen-swift`.
  5. Ship a local SwiftPM package (`EngineKit`) with a `binaryTarget` plus the generated Swift sources.
  - Add a Signal-style version symbol to catch mismatched binary and source.
  - Publish directly from the engine repo; Mozilla deprecated its separate distribution repo.
  - For development, use an Xcode "Run Script" phase (or `cargo xtask`) that rebuilds only when Rust sources change. UniFFI's doc leaves Xcode staticlib setup to the integrator.

### Gaps
- No published benchmark of UniFFI Swift call overhead was found. Only the Kotlin JNA overhead work is documented in the 0.33 changelog.
- The contents of `uniffi-bindgen-swift.md` (modulemap/XCFramework guidance) were not read.
- Not verified: Rust's support tier for tvOS and visionOS targets (may need `-Zbuild-std`). Check before promising Apple TV and Vision Pro builds.
- WhatsApp's reported Rust media library and Proton's Rust core could not be verified: a guessed URL returned 404 and the search budget was exhausted. They are omitted.

---

## 6. Engine architecture patterns from proven players (threads, clocks, A/V sync, seeking, buffering, subtitles, errors)

### Takeaway
Every reference player converges on the same shape:
- a demux/IO thread feeding **bounded per-stream packet queues**
- per-stream decoders feeding **small frame queues**
- an **audio-master clock** by default: ffplay's default, mpv's default `audio` mode, and GStreamer's usual choice of the audio sink as pipeline clock
- a presenter that, every display refresh, picks the frame for that vsync interval, drops late frames and repeats according to cadence

Seeks flush everything by generation or segment. Precise seeks decode from the previous keyframe and discard frames before the target.

On Apple platforms, WebKit shows that AVSampleBufferRenderSynchronizer, the audio and video sample-buffer renderers and CMTimebase can do the clocking and presentation for you.

### Cited Findings

#### ffplay (FFmpeg's reference player)
- **Constants in `fftools/ffplay.c` (release/9.1):**

  | Constant | Value |
  |---|---|
  | `MAX_QUEUE_SIZE` | 15 MiB |
  | `MIN_FRAMES` | 25 |
  | `AV_SYNC_THRESHOLD_MIN` | 0.04 s |
  | `AV_SYNC_THRESHOLD_MAX` | 0.1 s |
  | `AV_SYNC_FRAMEDUP_THRESHOLD` | 0.1 |
  | `AV_NOSYNC_THRESHOLD` | 10.0 s |
  | `SAMPLE_CORRECTION_PERCENT_MAX` | 10 |
  | External clock speed | 0.900–1.010 in 0.001 steps |
  | `AUDIO_DIFF_AVG_NB` | 20 |
  | `REFRESH_RATE` | 0.01 s |
  | `VIDEO_PICTURE_QUEUE_SIZE` | 3 |
  | `SUBPICTURE_QUEUE_SIZE` | 16 |
  | `SAMPLE_QUEUE_SIZE` | 9 |

  Source: [ffplay.c](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/fftools/ffplay.c)
- **Default sync and frame dropping:** the default is `AV_SYNC_AUDIO_MASTER` ("default choice"), with video and external master as alternatives. Late frames are dropped when `time > is->frame_timer + duration` unless video is master — [ffplay.c](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/fftools/ffplay.c)
- **Thread structure:** ffplay is organised as a read (demux) thread, separate audio, video and subtitle decoder threads, an SDL audio callback, and a main-thread video refresh loop. Packet queues carry a serial number so a seek invalidates in-flight packets and frames. This structure is long-standing; function names were not re-read in this session — [ffplay.c](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/fftools/ffplay.c)

#### mpv (production player core; documented behaviour)
- **`--video-sync` modes:**
  - `audio` (default): "Time video frames to audio. This is the most robust mode… it can lead to occasional frame drops or repeats". Without audio it uses the system clock. With presentation feedback, a frame is presented "half a vsync before the vsync nearest its time", or at its exact time on VRR displays.
  - `display-resample`: "Resample audio to match the video".
  - Also `display-resample-vdrop`, `display-tempo`, `display-vdrop`, `display-adrop` and test-only desync modes.
  - The display modes "require a vsync blocked presentation mode" and "Media files must use constant framerate". The player may revert to `audio` mode.
  - Source: [options.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/options.rst)
- **Display-sync limits:**
  - `--video-sync-max-video-change` defaults to 1%, so 24 fps on 60 Hz plays in a "2-3-2-3" pattern, and 23.976 to 25 is not allowed by default.
  - `--video-sync-max-audio-change` defaults to 0.125%.
  - Source: [options.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/options.rst)
- **`--framedrop=vo` (default):** "Drop late frames on video output… This still decodes and filters all frames". Dropping stops if the effective rate falls below 10 fps. Decoder-side framedrop is "Not recommended" — [options.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/options.rst)
- **Seeking:**
  - `--hr-seek=<no|absolute|default|yes>`: precise seeks "require decoding video from the previous keyframe up to the target position". The default uses them for absolute seeks but not for relative arrow-key seeks.
  - `--hr-seek-demuxer-offset` works around demuxers that land after the target.
  - `--hr-seek-framedrop` lets the decoder drop frames before the target.
  - Source: [options.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/options.rst)
- **Buffering:**
  - `--demuxer-readahead-secs` defaults to 1 s and exists mainly "to limit the readhead for local playback".
  - `--demuxer-max-bytes` caps forward buffering; `--demuxer-max-back-bytes` keeps a back-buffer so backward seeks within the cache are instant.
  - `--demuxer-hysteresis-secs` buffers in chunks for "significant power savings". For "a very slow disk… the hysteresis value should be larger".
  - `--cache-secs` and `--cache-on-disk` cover network or large caches.
  - Source: [options.rst](https://github.com/mpv-player/mpv/blob/master/DOCS/man/options.rst)

#### VLC
- VLC's `src/clock/clock.h` ("Output modules synchronisation clock", 2018–2019, LGPL-2.1+) defines a main clock.
  - Its owner callback receives `system_ts` ("system date when the ts will be rendered", possibly in the future), the stream `ts`, the `rate` and the frame rate.
  - Users of a clock get discontinuity events "when the master source triggered a discontinuity".
  - Source: [clock.h](https://github.com/videolan/vlc/blob/master/src/clock/clock.h)

#### GStreamer
- **Clock and time model:**
  - In PLAYING, the pipeline picks the clock provider furthest upstream, which "usually means an audio sink in playback pipelines".
  - "running-time = absolute-time − base-time", so running time stops while paused.
  - Stream time (the media position) is "never used for synchronization".
  - Source: [GStreamer clocks](https://gstreamer.freedesktop.org/documentation/application-development/advanced/clocks.html)
- **Sinks, latency and seeks:**
  - Sinks convert each buffer's timestamp to running time via the preceding SEGMENT event, add pipeline latency (the maximum queried from sinks), wait for the clock, and drop late buffers.
  - Flushing seeks restart running time at 0, with new SEGMENTs.
  - Source: [GStreamer clocks](https://gstreamer.freedesktop.org/documentation/application-development/advanced/clocks.html)

#### Chromium
- **Pipeline layout:**
  - `WebMediaPlayerImpl` owns a `PipelineController` coordinating `DataSource`, `Demuxer` (`FFmpegDemuxer` or `ChunkDemuxer`) and `Renderer`.
  - `RendererImpl` owns `AudioRenderer` and `VideoRenderer`. Each owns its decoders and "issues an async read to a `media::DemuxerStream`".
  - Source: [media/README.md](https://chromium.googlesource.com/chromium/src/+/main/media/README.md)
- **`VideoRendererAlgorithm`:**
  - Selects frames "with the goal of providing a smooth playback experience", for each render interval.
  - Primary method: "forced integer cadence" (`VideoCadenceEstimator`).
  - Otherwise it picks "the frame which covers the most of the current render interval", then the least-drift frame.
  - Callers should expire stale frames when render callbacks stall.
  - Source: [video_renderer_algorithm.h](https://chromium.googlesource.com/chromium/src/+/main/media/filters/video_renderer_algorithm.h)
- **`TimeSource`** interface ("capable of providing the current media time"): StartTicking, StopTicking, SetPlaybackRate and SetMediaTime — [time_source.h](https://chromium.googlesource.com/chromium/src/+/main/media/base/time_source.h)

#### WebKit / Apple pattern
- WebKit's Cocoa MSE player combines VideoToolbox decode (`WebCoreDecompressionSession`) with `AVSampleBufferVideoRenderer`/`DisplayLayer` and `AVSampleBufferAudioRenderer` under an `AVSampleBufferRenderSynchronizer`. It drives frame enqueueing with `CMTimebase` timers and `requestMediaDataWhenReady`, and reads back the current frame with `copyDisplayedPixelBuffer` — [MediaPlayerPrivateMediaSourceAVFObjC.mm](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/platform/graphics/avfoundation/objc/MediaPlayerPrivateMediaSourceAVFObjC.mm); [VideoMediaSampleRenderer.mm](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/platform/graphics/cocoa/VideoMediaSampleRenderer.mm)
- KSPlayer (iOS, macOS, tvOS, visionOS) is "based on AVPlayer and FFmpeg", a dual-engine design — [KSPlayer](https://github.com/kingslay/KSPlayer)

### Inferences
Patterns to adopt, distilled from the sources above:
1. **Threads:**
   - One control actor (state machine plus command queue).
   - One IO thread with a byte cache, separate from the demux thread so slow-disk stalls never block `av_read_frame` mid-packet.
   - One demux thread.
   - Per-stream decode workers. VideoToolbox decodes asynchronously; dav1d has its own thread pool.
   - A presenter tied to vsync (CAMetalDisplayLink) or to synchronizer timebase timers.
   - A real-time audio path that never allocates or locks.
2. **Clock:**
   - Audio master by default.
   - System clock when there is no audio or a still image.
   - "Display-resample" is an optional later mode, worth it only for judder-free 24p on fixed-refresh displays; ProMotion and VRR Macs reduce the need.
   - On Apple, the synchronizer's timebase is the master. The engine reads `currentTime` to schedule enqueues and drop decisions.
3. **Frame queues:** small video queues (3–8 frames), as in ffplay's 3. Audio is buffered by duration (about 100–300 ms ahead of the hardware). Subtitles are queued deeper, as ffplay's 16 slots suggest.
4. **Back-pressure:**
   - Limit packet queues by both bytes and duration, as ffplay and mpv do.
   - Stop reading when every active stream has "enough". Never block on a single starved stream, which would deadlock interleaved files.
   - Use hysteresis for power.
5. **Seeking:**
   - A seek generation counter, in the spirit of ffplay's serial and GStreamer's flushing seek with new segments.
   - Coalesce scrub requests so the latest wins.
   - Keyframe seeks while dragging; precise (hr) seek on release or on absolute jumps.
   - Discard decoded frames before the target.
   - Preroll audio and the first video frame before setting the rate to 1.
6. **External drives:**
   - Larger readahead by duration (for example 10–30 s, capped by bytes).
   - Large sequential reads (1–4 MiB).
   - Hysteresis so spinning disks can sleep.
   - A "buffering" state with a resume threshold.
   - Explicit handling of unmount (treat it as end of stream with an error). The same cache layer later serves HTTP range requests.
7. **Subtitles:**
   - Decode events ahead and render at each presented frame's timestamp (libass), with a user offset.
   - Bitmap formats (PGS) go in a timed queue.
   - Compose as a separate layer or overlay so subtitles never force a video re-encode or copy.
8. **Error resilience:**
   - Skip corrupt packets.
   - On repeated VideoToolbox errors, fall back to software for the rest of the file.
   - Use an IO interrupt callback with timeouts (ffmpeg-next just made `StreamIo::set_interrupt` public).
   - Treat timestamp discontinuities as clock resets, as VLC does.
   - Emit typed errors to Swift.

### Gaps
- Not verified: how AVSampleBufferRenderSynchronizer picks its master clock when an audio renderer is attached (it is commonly understood to follow the audio device clock).
- Not reviewed: VLC 4's input and clock design talks (VideoLAN Dev Days), mpv's internal `player/video.c` timing code, and GStreamer QoS events (the fetched page did not cover QoS). The search budget was exhausted.

---

## 7. Testing and quality: test media, golden frames, A/V sync measurement, fuzzing, CI on macOS arm64

### Takeaway
- **Test media:** Netflix Open Content (CC BY 4.0) covers HDR10, Dolby Vision, Atmos, HFR and 4K. FFmpeg's FATE suite covers format breadth.
- **Fuzzing:** cargo-fuzz (libFuzzer) works on macOS arm64 with a nightly toolchain.
- **CI:** GitHub-hosted `macos-26` arm64 runners (GA since 26 Feb 2026; `macos-latest` now points to them) and an `xcode-27` image (GA 15 Oct 2026) can build the engine and run software-decode tests. Plan self-hosted Apple Silicon Macs for VideoToolbox, HDR and real-time sync tests.

### Cited Findings
- **Netflix Open Content**, all under CC BY 4.0:

  | Title | What it offers |
  |---|---|
  | Sol Levante | 4K HDR 24 fps, HDR10 1000 nit, Dolby Vision, Atmos, IMF |
  | Nocturne | 120 fps and 60 fps masters |
  | Sparks | 4K HFR, 4000-nit Dolby Vision IMF |
  | Meridian | Dolby Vision, Atmos, "multiple language tracks, subtitles", UHD 59.94 HDR MP4 |
  | Cosmos Laundromat | Blender-made, 2K 24p HDR |
  | Chimera | DCI 4K HDR at 23.98 and 59.94 fps |
  | El Fuente | 4096×2160 60 fps 10-bit Y4M |

  Source: [opencontent.netflix.com](https://opencontent.netflix.com/)
- **Chimera as a benchmark:** `Chimera-AV1-8bit-1920x1080-6736kbps.ivf` is the clip used in rav1d/dav1d benchmarking — [Ohad Ravid](https://ohadravid.github.io/posts/2025-05-rav1d-faster); [memorysafety.org](https://www.memorysafety.org/blog/rav1d-performance-optimization/)
- **FFmpeg FATE:**
  - Samples are fetched with `make fate-rsync` (configurable via `SAMPLES=`, `FATE_SAMPLES` or `--samples=`) from `fate-suite.ffmpeg.org`.
  - `GEN=1` regenerates missing or mismatched reference outputs, so FATE is reference-output-based.
  - Source: [ffmpeg.org/fate](https://ffmpeg.org/fate.html)
- **cargo-fuzz:** "libFuzzer needs LLVM sanitizer support, so this only works on x86-64 and Aarch64, and only on Unix-like operating systems (not Windows)", and it needs nightly. Latest release 0.13.2 (2026-06-09) — [cargo-fuzz](https://github.com/rust-fuzz/cargo-fuzz)
- **GitHub-hosted macOS runners:**
  - macOS 26 has been GA for GitHub-hosted runners since 26 Feb 2026 (labels `macos-26` and `macos-26-xlarge` on arm64) — [GitHub changelog](https://github.blog/changelog/2026-02-26-macos-26-is-now-generally-available-for-github-hosted-runners/)
  - The runner-images README maps `macos-latest` to macOS 26 arm64, lists an "Xcode 27" arm64 image (`xcode-27` / `xcode-27-xlarge`), and keeps macOS 15 arm64 — [runner-images](https://github.com/actions/runner-images)
  - The Xcode 27 runner image became GA on 15 Oct 2026 — [GitHub changelog](https://github.blog/changelog/2026-10-15-xcode-27-runner-image-generally-available)
- **VMAF:** Netflix's metric repo is public; GitHub reports its licence as NOASSERTION — [Netflix/vmaf](https://github.com/Netflix/vmaf)

### Inferences
- **Golden-frame tests:**
  - Software paths (dav1d, FFmpeg software decoders) are deterministic, so hash decoded frames (framemd5-style) for the first N frames and after seeks.
  - VideoToolbox output may not be bit-exact across OS versions or chips. Compare against software references with PSNR/SSIM thresholds (for example PSNR > 45 dB for 8-bit SDR), with VMAF as an optional extra.
  - Keep HDR tests on PQ/HLG metadata pass-through (assert attachments on CVPixelBuffers) rather than on pixel values after tone mapping.
- **A/V sync measurement:**
  - Generate synthetic clips with FFmpeg's lavfi (flash frame plus beep at known timestamps, at 23.976, 25, 29.97, 50, 59.94 and 120 fps, CFR and VFR, in MKV and MP4).
  - Make the engine log, for each presented frame, its PTS and the host time it was displayed (synchronizer timebase or display-link timestamp), and for audio, the host time of the corresponding sample.
  - Assert that |A−V| stays under about 20–40 ms, using ffplay's 0.04 s minimum threshold as a sanity bound, and that drift stays near zero over a 2-hour soak.
  - Count dropped and repeated frames against the expected cadence, for example 2-3 for 24p on 60 Hz.
  - For end-to-end truth, capture screen and audio on a self-hosted Mac, or use a photodiode and microphone rig occasionally.
- **Seek tests:** randomised seek sequences (property-based tests) asserting that the first frame after a precise seek has PTS ≥ the target and within one frame of it, latency budgets (for example under 150 ms for keyframe seeks from the cache), and no leaked frames from earlier generations.
- **IO resilience tests:** a throttled or failing IO shim (latency, bandwidth caps, `EIO`, unplug mid-read) to exercise read-ahead, hysteresis, the buffering state and error paths without real drives.
- **Fuzzing:**
  - cargo-fuzz targets for your own parsers: subtitles, playlist/NFO, Dolby Vision and HDR10+ wrappers, and the custom AVIO/cache layer.
  - A target that feeds arbitrary bytes through `avformat_open_input` + `av_read_frame` + decode via your wrapper, to catch unsoundness in the safe layer.
  - Run nightly in CI on arm64 runners.
- **CI matrix:**
  - Hosted `macos-26` / `xcode-27` arm64 runners: build, Rust unit tests, Swift tests, software golden frames, fuzz smoke tests.
  - Self-hosted M1 (no hardware AV1) and M3 or later (hardware AV1) runners: VideoToolbox, HDR/EDR, real-time sync and power tests.
  - Keep a licence manifest for all test media, since CC BY requires attribution.

### Gaps
- **Blender open movies:** their licence pages (mango.blender.org, studio.blender.org) returned HTTP 403 and could not be verified. Blender films are generally CC BY, but confirm per film.
- **Kodi samples wiki:** returned 403. Jellyfin and mpv sample collections were not fetched (search budget exhausted), so their contents and licences are unverified.
- Not verified: whether GitHub-hosted Apple Silicon runners (VMs) expose VideoToolbox hardware decode or a usable Metal GPU for media tests. Assume no until tested.
- VMAF's exact licence was not read (GitHub shows NOASSERTION).
- No published open-source A/V sync measurement tool for macOS players was identified. OSS-Fuzz coverage of FFmpeg was not checked.

---

## Implications for a new Mac player

### Takeaway
Build the engine in Rust on FFmpeg 9.1 (LGPL, VideoToolbox plus dav1d) through a thin wrapper over `ffmpeg-sys-next`.

Present through Apple's AVSampleBuffer renderers under an AVSampleBufferRenderSynchronizer, used as an audio-master clock. This is the same pattern WebKit uses. Keep a Metal/CAMetalDisplayLink path as a later "advanced renderer".

Expose a coarse async control API to Swift with UniFFI, with zero per-frame Swift involvement. Ship everything as an XCFramework inside a local Swift package.

Test with CC BY HDR content, FATE samples and synthetic sync clips, fuzz with cargo-fuzz, and use hosted arm64 CI plus self-hosted M1 and M3+ machines.

### Cited Findings
These are the key anchors from the sections above:
- ffmpeg-next 9.1.0 and ffmpeg-sys-next 9.1.1 are the only bindings with FFmpeg 9.1 support (2026-11-11); rsmpeg is still at FFmpeg 8.0 (2025-08-24) — [crates.io](https://crates.io/crates/ffmpeg-next); [crates.io](https://crates.io/crates/rsmpeg)
- An LGPL build means no `--enable-gpl`/`--enable-nonfree`; FFmpeg's checklist favours dynamic linking — [legal](https://ffmpeg.org/legal.html); [configure](https://github.com/FFmpeg/FFmpeg/blob/release/9.1/configure)
- MPL-2.0 code may be combined with (L)GPL code as a Larger Work — [MPL FAQ](https://www.mozilla.org/en-US/MPL/2.0/FAQ/)
- AVSampleBufferVideoRenderer and CAMetalDisplayLink are available from macOS 14, iOS 17, tvOS 17 and visionOS 1 — [Apple](https://developer.apple.com/documentation/avfoundation/avsamplebuffervideorenderer); [Apple](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink)
- WebKit pairs VideoToolbox decode with AVSampleBuffer renderers and a render synchronizer — [WebKit](https://github.com/WebKit/WebKit/blob/main/Source/WebCore/platform/graphics/cocoa/VideoMediaSampleRenderer.mm)
- UniFFI 0.33 provides async functions and foreign traits, serialises compound types, and has no built-in cancellation — [CHANGELOG](https://github.com/mozilla/uniffi-rs/blob/main/CHANGELOG.md); [futures](https://mozilla.github.io/uniffi-rs/latest/futures.html)
- Signal, Bitwarden and Mozilla distribute their Rust cores as prebuilt XCFramework binaries plus Swift packages — [libsignal](https://github.com/signalapp/libsignal/blob/main/swift/README.md); [sdk-swift](https://github.com/bitwarden/sdk-swift); [rust-components-swift](https://github.com/mozilla/rust-components-swift)

### Inferences

#### (a) Recommended crates and libraries, with licences
| Layer | Choice | Licence | Status / note |
|---|---|---|---|
| Demux and decode | FFmpeg 9.1 (LGPL build: VideoToolbox, AudioToolbox, libdav1d) | LGPL-2.1+ | n9.1 tagged 2026-11-19 |
| FFmpeg FFI | `ffmpeg-sys-next` 9.1.x (+ `ffmpeg-next` where useful), behind your own safe wrapper | WTFPL | Active in Nov–Dec 2026; README text stale |
| AV1 software decode | dav1d 1.5.x (via FFmpeg) | BSD-2-Clause | Re-evaluate `rav1d` (BSD-2) when a new release ships |
| Subtitles | libass 0.17.x (CoreText provider) + FreeType (FTL) + HarfBuzz + FriBidi + optional libunibreak; write your own bindgen `-sys` | ISC / FTL / MIT-style (verify) / LGPL-2.1 / Zlib | `libass` crate STALE (2020) |
| Sidecar subtitle parsing | `aspasia` (or FFmpeg's decoders) | 0BSD | STALE (2024-06-30); vendor it if needed |
| HDR metadata | `dolby_vision` 3.4 (RPU parse, P7 to 8.1), `hdr10plus` 2.1 | MIT | Active |
| Apple frameworks | `objc2` 0.6.5, `objc2-av-foundation`/`-core-media`/`-video-toolbox`/`-core-video`/`-io-surface`/`-metal`/`-quartz-core`/`-core-audio` 0.3.2, `block2`, `dispatch2` | MIT; Zlib OR Apache-2.0 OR MIT | Framework crates last published 2025-10-04; pin them and plan an upgrade |
| Swift interop | `uniffi` 0.33 (control plane) + `cbindgen` 0.29 (a few pointer-handoff fns) | MPL-2.0 / MPL-2.0 | Active |
| Library DB | `rusqlite` 0.44 (bundled SQLite) | MIT | Active |
| File watching | `notify` 9.0 (plus re-scan on volume mount events) | CC0-1.0 | Active |
| Networking (metadata, later streams) | `reqwest` 0.13 | MIT OR Apache-2.0 | Active |
| Optional audio-only path | `symphonia` 0.6 (no AC-3/DTS/TrueHD) | MPL-2.0 | Active |
| Optional fingerprinting | `rusty-chromaprint` 0.3 | MIT | STALE (2024-10-26) |
| Optional fast MP4 probing | `mp4-atom` 0.17 / `re_mp4` 0.6 | MIT OR Apache-2.0 / MIT | Active |
| Avoid as primary | `rsmpeg` (no FFmpeg 9), `libass` crate (2020), `mp4` (2023), `subparse` (2021), libplacebo on Apple (no Metal backend; needs MoltenVK) | — | — |

#### (b) Interop and packaging recommendation
1. **Engine workspace layout:**
   - `engine-core`: pure Rust (clock, queues, state machine), testable on any host.
   - `engine-ffmpeg`: safe wrapper over `ffmpeg-sys-next`.
   - `engine-apple`: objc2 renderers, VideoToolbox and CoreAudio.
   - `engine-ffi`: UniFFI surface plus a few `extern "C"` functions.
2. **API shape:**
   - `Player` object with async `open(url)`, `play()`, `pause()`, `seek(to, mode: Fast|Precise)`, `select_track()`, `set_subtitle_delay()`.
   - A foreign trait `PlayerObserver` receiving `on_state`, `on_position` (throttled to ≤10 Hz), `on_tracks`, `on_buffering` and `on_error`.
   - Implement cancellation through generation numbers, since UniFFI has none.
3. **Frame handoff:** Swift creates the view or layer host and passes the `AVSampleBufferVideoRenderer`/`DisplayLayer` (or a container CALayer) to Rust once through a C function as a retained pointer. Rust enqueues `CMSampleBuffer`s itself. Thumbnails and screenshots come back as IOSurface-backed `CVPixelBuffer`s via `Unmanaged`.
4. **Build and package:**
   - `cargo build --release --target aarch64-apple-darwin` produces the staticlib.
   - Combine it with FFmpeg, dav1d and libass archives (`libtool -static`), or keep FFmpeg and FriBidi as dynamic frameworks for literal LGPL-checklist compliance.
   - `xcodebuild -create-xcframework`, then `uniffi-bindgen-swift`, then a local SwiftPM package with a `binaryTarget` plus the generated Swift.
   - Add a Signal-style link-time version symbol.
   - Add an Xcode Run Script (or `cargo xtask`) that rebuilds only when Rust changes, for the inner loop.
   - Add iOS, tvOS and visionOS slices later (check Rust target tiers first).
5. **Licensing hygiene:** publish the FFmpeg source tarball, configure line and patches with each release. Credit FFmpeg (LGPL-2.1), libass, FreeType (FTL), dav1d and the Netflix test content (CC BY) in About and in the repo.

#### (c) Engine thread and clock sketch
```
Swift/SwiftUI app (UI, AVKit PiP, Now Playing, bookmarks for external drives)
   │ UniFFI async commands                      ▲ PlayerObserver events (≤10 Hz position)
   ▼                                            │
┌───────────────────────── Rust engine ─────────────────────────────────────────┐
│ Control actor: state machine · command queue · seek generation counter        │
│                                                                               │
│ IO thread ──► byte cache (readahead by secs+bytes, hysteresis, unmount detect)│
│      └─► custom AVIOContext (interrupt callback / timeouts)                   │
│ Demux thread (avformat) ──► per-stream packet queues (bounded: bytes + secs)  │
│   ├─► Video: VideoToolbox (hw, async) │ dav1d (sw) ──► frame queue (3–8)      │
│   ├─► Audio: decode + swresample ──► PCM/CMSampleBuffers (100–300 ms ahead)   │
│   └─► Subs: text→ASS events / PGS bitmaps ──► timed list; libass at frame PTS │
│ Presenter: per vsync interval pick frame (cadence), drop late, repeat per     │
│            cadence; driven by synchronizer timebase timers or CAMetalDisplayLink│
└───────────────────────────────────────────────────────────────────────────────┘
Default output (A): AVSampleBufferRenderSynchronizer (master clock, rate, seek)
   ├─ AVSampleBufferAudioRenderer          ← audio-master timeline
   ├─ AVSampleBufferVideoRenderer/DisplayLayer (HDR/EDR, PiP via ContentSource)
   └─ subtitle overlay layer (IOSurface-backed BGRA from libass)
Advanced output (B, later): CAMetalLayer + CAMetalDisplayLink + CoreAudio AudioUnit;
   own clock = audio-master (hardware timestamps), display-resample optional
```
- **Seek protocol:**
  1. Increment the generation and flush all queues.
  2. Seek avformat backward to a keyframe.
  3. Flush the decoders.
  4. Discard frames with PTS below the target (precise mode) or take the first keyframe (fast mode).
  5. Flush the renderers and set the synchronizer rate to 0.
  6. Preroll the first video frame plus about 100 ms of audio, then call `setRate(1, time: target)`.
  - While scrubbing: coalesce requests, use fast mode, and optionally run a separate keyframe-only thumbnail decoder.
- **Sync policy:** audio master by default; system clock when there is no audio. Drop late frames at output (mpv `framedrop=vo` semantics, with a floor so playback never goes below about 10 fps), with ffplay-like thresholds of 40–100 ms.

#### (d) Testing plan
1. **Unit:** clock maths, queue limits and back-pressure, and the seek state machine, under a simulated clock (deterministic, any host).
2. **Golden frames:** software-decode hashes (framemd5-style) on a curated corpus (FATE subset, synthetic lavfi clips). VideoToolbox paths compared by PSNR/SSIM thresholds against software references.
3. **A/V sync:** synthetic flash-and-beep clips at many frame rates and in many containers. Engine telemetry asserts |A−V| under about 20–40 ms, near-zero drift over a 2-hour soak, and expected cadence patterns.
4. **Seek and scrub:** randomised seek fuzzing with PTS assertions and latency budgets.
5. **IO resilience:** throttled or failing IO shim (latency, bandwidth, EIO, unplug); later, an HTTP range-request shim.
6. **Fuzzing:** cargo-fuzz targets (nightly) for subtitle, RPU and HDR10+ wrappers, the AVIO cache, and an end-to-end "open+demux+decode" target through the safe wrapper.
7. **CI:** hosted `macos-26` / `xcode-27` arm64 runners for build, unit, golden and fuzz smoke tests. Self-hosted M1 and M3+ Macs for VideoToolbox, AV1 hardware, HDR/EDR, PiP and real-time sync. Netflix Open Content (CC BY 4.0) for HDR10, Dolby Vision, Atmos and HFR, with a licence manifest.

### Gaps
- Real-world gaps that need hands-on prototyping:
  - How well AVSampleBufferVideoRenderer handles Dolby Vision profiles 5 and 8.x from FFmpeg-demuxed streams.
  - How subtitle layers compose over EDR content.
  - The power cost of dav1d 4K AV1 on M1/M2.
- Unverified items carried from earlier sections: HarfBuzz and VMAF licence texts, Blender and Kodi media licences, Rust tier support for tvOS and visionOS, whether hosted runners have VideoToolbox, UniFFI Swift call-overhead numbers, and rav1d's C-API drop-in status.
- The web-search budget was exhausted mid-research. A follow-up pass could confirm the FFmpeg 9.1 changelog, rav1d's 2026 status, VLC 4's clock design talk, and production lessons from WhatsApp and Proton (both unverified and omitted here).
