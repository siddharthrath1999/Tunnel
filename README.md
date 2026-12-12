# Tunnel

A free, open-source video player for Apple Silicon Macs. It plays almost anything, correctly and efficiently, and gives your own films and shows the calm polish of a streaming service.

> **Status: pre-alpha.** The playback core is proven by seven prototypes, and the app itself is under way: the first build is a player. There is nothing to download yet.

## What Tunnel will be

- **Plays almost anything.** MKV, MP4 and the rest; HEVC, AV1, H.264 and older formats; HDR10, HLG and Dolby Vision; Dolby Atmos, TrueHD and DTS. The Mac's own media hardware does the heavy lifting.
- **A library that respects your drives.** Point it at folders on your Mac or on external drives. Unplug a drive and nothing is lost; Tunnel tells you which drive to connect.
- **Skip Intro and Up Next** for your own shows, with markers you can see and adjust.
- **Subtitle superpowers.** Find, auto-sync, generate on-device and translate subtitles; styled anime subtitles shown exactly as authored.
- **Native and calm.** A real Mac app with no account, no ads and no tracking.

## How it's built

| Layer | Technology |
| --- | --- |
| App | Swift and SwiftUI, macOS 26 and later, Apple Silicon only |
| Engine | Rust: reads files, keeps sound and picture in step, handles subtitles and the library |
| File reading | FFmpeg, built LGPL-only |
| Presentation | Apple's sample-buffer pipeline (display layer, audio renderer, synchronizer): hardware decoding, HDR and Dolby Vision mapping, picture-in-picture |
| Styled subtitles | libass |

Details: [docs/architecture.md](docs/architecture.md). Prototype plan: [docs/prototypes.md](docs/prototypes.md). Background research: [docs/research](docs/research/).

## Building

You need an Apple Silicon Mac with macOS 26 or later, Xcode 27 and a stable Rust toolchain.

```bash
scripts/build-ffmpeg.sh                                   # minimal, LGPL-only FFmpeg into third_party/ffmpeg
scripts/build-libass.sh                                   # libass and its font libraries into third_party/libass
cargo test --release --workspace                          # the Rust engine
scripts/build-app.sh --open                               # Tunnel.app into build/, then open it
swift build -c release --package-path prototypes/p1-player  # the prototype test player
swift build -c release --package-path prototypes/p6-library # the drive and library prototype
swift build -c release --package-path prototypes/p7-features # the feature-speed prototype
```

To check the app, muted and without screen recording (details in [docs/architecture.md](docs/architecture.md)):

```bash
scripts/make-sound-format-clips.sh                                            # extra sound test films into testdata/
TUNNEL_SELFTEST=1 build/Tunnel.app/Contents/MacOS/Tunnel testdata/p3-sdr-srt.mkv  # the player, as a viewer uses it
TUNNEL_SELFTEST=sound build/Tunnel.app/Contents/MacOS/Tunnel testdata/sound-mp3.mkv # seamless sound
```

How to run the prototypes and what they showed: [docs/prototypes.md](docs/prototypes.md).

## Contributing

Tunnel isn't open to contributions yet; it will be once the first prototype works. [CONTRIBUTING.md](CONTRIBUTING.md) sets out the rules we'll follow. The most important one: no GPL code.

## Licence

Tunnel is licensed under the [Mozilla Public License 2.0](LICENSE). Third-party components and their licences are listed in [LEGAL.md](LEGAL.md).

Dolby, Dolby Vision and Dolby Atmos are trademarks of Dolby Laboratories. Tunnel is not affiliated with, endorsed or certified by Dolby.
