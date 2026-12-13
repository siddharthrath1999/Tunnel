<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/brand/tunnel-on-dark.svg">
    <img src="design/brand/tunnel-on-light.svg" alt="Tunnel" width="420">
  </picture>
</p>

<p align="center">
  <b>A free video player for your Mac.</b><br>
  It plays almost anything, and gives your own films and shows the calm of a streaming service.
</p>

<p align="center">
  <a href="#what-its-like">What it's like</a> ·
  <a href="#where-it-stands">Where it stands</a> ·
  <a href="#build-it-yourself">Build it yourself</a> ·
  <a href="docs/architecture.md">How it works</a>
</p>

Tunnel is still being made, so there's nothing to download yet. The first beta will be the first release.

## What it's like

<p align="center">
  <img src="docs/images/welcome.png" alt="Tunnel's welcome window: the hand-drawn mark, an Open button, and Continue watching with two part-watched films" width="480">
</p>

**The film comes first.** Nothing sits on the picture. Move the mouse and one bar of glass appears with everything you need, then fades away.

**It plays almost anything.** MKV and MP4; HEVC and H.264; HDR10 and Dolby Vision; Dolby Atmos, TrueHD and DTS; anime subtitles styled exactly as they were made. Your Mac's own media chips do the work, so it stays cool and quiet.

**It picks up where you left off.** Close a film and it remembers your place. Unplug the drive mid-film and Tunnel waits; plug it back in and it carries on.

**It's yours alone.** No account, no ads, no tracking.

**Coming next:** Skip Intro and Up Next for your own shows, a library that keeps track of your drives, and subtitles that find, sync and even write themselves, all on your Mac.

## Where it stands

- [x] Research, and a plan
- [x] Seven test builds that prove the playback core
- [x] The player: clean controls, with sound and picture in perfect step
- [x] The logo, drawn by hand
- [ ] Skip Intro and Up Next
- [ ] The library
- [ ] The first beta, when this page opens to everyone

## Build it yourself

You'll need an Apple Silicon Mac with macOS 26 or later, Xcode 27 and a stable Rust toolchain.

```bash
scripts/build-ffmpeg.sh       # FFmpeg, built LGPL-only
scripts/build-libass.sh       # libass, for styled subtitles
scripts/build-app.sh --open   # builds Tunnel.app and opens it
```

<details>
<summary>Tests, the self-test and the prototypes</summary>

```bash
cargo test --release --workspace                              # the Rust engine
scripts/make-sound-format-clips.sh                            # extra sound test films into testdata/
TUNNEL_SELFTEST=1 build/Tunnel.app/Contents/MacOS/Tunnel testdata/p3-sdr-srt.mkv     # the player, as a viewer uses it
TUNNEL_SELFTEST=sound build/Tunnel.app/Contents/MacOS/Tunnel testdata/sound-mp3.mkv  # seamless sound
swift build -c release --package-path prototypes/p1-player    # the prototype test player
swift build -c release --package-path prototypes/p6-library   # the drive and library prototype
swift build -c release --package-path prototypes/p7-features  # the feature-speed prototype
```

The self-test runs muted and needs no screen recording; [docs/architecture.md](docs/architecture.md) lists everything it checks. How to run the prototypes, and what they showed: [docs/prototypes.md](docs/prototypes.md).

</details>

## How it works

Tunnel has two halves. A Rust engine reads your files with FFmpeg and keeps sound and picture in step; a Swift app hands every frame to the Mac's own playback pipeline, the one that does hardware decoding, HDR and picture-in-picture.

<details>
<summary>The layers</summary>

| Layer | Technology |
| --- | --- |
| App | Swift and SwiftUI, macOS 26 and later, Apple Silicon only |
| Engine | Rust: reads files, keeps sound and picture in step, handles subtitles and the library |
| File reading | FFmpeg, built LGPL-only |
| Presentation | Apple's sample-buffer pipeline (display layer, audio renderer, synchronizer): hardware decoding, HDR and Dolby Vision mapping, picture-in-picture |
| Styled subtitles | libass |

The full design is in [docs/architecture.md](docs/architecture.md), and the research behind it in [docs/research](docs/research/). The logo's drawings and how they're made are in [design](design/).

</details>

## Contributing

Tunnel isn't open to contributions yet. When it is, [CONTRIBUTING.md](CONTRIBUTING.md) has the rules. The most important one: no GPL code.

## Licence

Tunnel is licensed under the [Mozilla Public License 2.0](LICENSE). Third-party parts and their licences are listed in [LEGAL.md](LEGAL.md).

Dolby, Dolby Vision and Dolby Atmos are trademarks of Dolby Laboratories. Tunnel is not affiliated with, endorsed or certified by Dolby.
