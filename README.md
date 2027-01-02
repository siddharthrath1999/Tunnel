<p align="center">
  <a href="https://tunnellabs.online/"><img src="site/assets/share.jpg" alt="Tunnel. Every film you own. One beautiful place. A free video player for Mac" width="100%"></a>
</p>

<p align="center">
  <b>The films and shows you own, as easy as streaming.</b><br>
  A free, open-source video player for Mac, with a library that builds itself.
</p>

<p align="center">
  <a href="https://github.com/siddharthrath1999/Tunnel/releases/latest"><img src="https://img.shields.io/github/v/release/siddharthrath1999/Tunnel?label=version&color=ffb54a&labelColor=17110a" alt="The latest version"></a>
  <img src="https://img.shields.io/badge/macOS_26+-Apple_silicon-ffb54a?labelColor=17110a" alt="For macOS 26 or later, on Apple silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MPL_2.0-ffb54a?labelColor=17110a" alt="Licence: MPL 2.0"></a>
</p>

<p align="center">
  <a href="https://github.com/siddharthrath1999/Tunnel/releases/download/v1.11.3/Tunnel-1.11.3.dmg"><b>Download</b></a> ·
  <a href="https://tunnellabs.online/">Website</a> ·
  <a href="https://tunnellabs.online/help/">Help</a> ·
  <a href="https://tunnellabs.online/whats-new/">What’s new</a> ·
  <a href="https://github.com/siddharthrath1999/Tunnel/discussions">Discussions</a>
</p>

```bash
brew install --cask siddharthrath1999/tap/tunnel
```

<p align="center">
  <img src="docs/images/play.webp" alt="Tunnel playing Spring: the controls lie over the film, and a preview shows where a jump would land" width="100%">
</p>

## What it does

- **Skips the intro of your own shows.** Tunnel listens to a season and finds it by itself. Skip Credits and Next Episode, too.
- **Turns folders into a library.** Posters, stories, cast, seasons, film series, and your place in everything.
- **Makes the subtitles you don’t have.** It listens and writes them, or translates the film’s own. All on your Mac.
- **Puts subtitles back in step** with the voices, with one click.
- **Lets you hear every word.** Dialogue Boost lifts voices out of the music. Night Mode evens out loud and quiet.
- **Plays your best copies.** 4K, HDR10, Dolby Vision, Dolby Atmos and DTS, in MKV, MP4, WebM, AVI, TS and more. [Every format](https://tunnellabs.online/help/formats/)
- **Finds films wherever they are.** Drives, a NAS, Google Drive, OneDrive, Dropbox, iCloud Drive, SFTP and FTP servers, or a web link.
- **Sends the film to your TV** with AirPlay. It’s new, and we haven’t tried it on a real TV yet: [tell us how it goes](https://github.com/siddharthrath1999/Tunnel/discussions).
- **Keeps to itself.** No account, no ads, no tracking. [All that goes online, and when](https://tunnellabs.online/help/privacy/)

<p align="center">
  <img src="docs/images/library.webp" alt="Tunnel’s Home page takes on the colours of the film in its banner. Further down, a card opens with its story and a Play button" width="100%">
</p>

<table>
  <tr>
    <td width="50%"><img src="docs/images/skip.webp" alt="A click on Skip Intro jumps past an episode’s intro"></td>
    <td width="50%"><img src="docs/images/next.webp" alt="As the credits roll, the Next Episode button fills up"></td>
  </tr>
  <tr>
    <td align="center"><b>Skip Intro</b>, found by listening</td>
    <td align="center"><b>Next Episode</b>, as the credits roll</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/make.webp" alt="A film with only Spanish subtitles gets English ones, made on the Mac"></td>
    <td width="50%"><img src="docs/images/sound.webp" alt="Dialogue Boost goes from Off to High, and Night Mode is switched on"></td>
  </tr>
  <tr>
    <td align="center"><b>Subtitles</b>, made on your Mac</td>
    <td align="center"><b>Dialogue Boost</b> and <b>Night Mode</b></td>
  </tr>
</table>

## Install

With [Homebrew](https://brew.sh), use the line at the top. Or [download the disk image](https://github.com/siddharthrath1999/Tunnel/releases/download/v1.11.3/Tunnel-1.11.3.dmg) and drag Tunnel into Applications.

**The first time, macOS asks before opening it.** Go to **System Settings › Privacy & Security** and click **Open Anyway**. That’s because Tunnel isn’t notarized by Apple, which takes a paid membership of $99 a year, and Tunnel makes no money. The [install guide](https://tunnellabs.online/install/) shows each step, and how to check your download. After that, Tunnel updates itself.

## Is it for you?

| Pick | if you |
| --- | --- |
| **Tunnel** | have an M1 Mac or later, and want the films you own to feel like a streaming app |
| **VLC** | need it on every computer, or play discs and live streams · [Tunnel and VLC](https://tunnellabs.online/compare/vlc/) |
| **IINA** | want plugins and your own keys, or have an Intel Mac · [Tunnel and IINA](https://tunnellabs.online/compare/iina/) |
| **Infuse** | also watch on an Apple TV or iPhone, or run Plex or Jellyfin · [Tunnel and Infuse](https://tunnellabs.online/compare/infuse/) |

## Questions

<details>
<summary><b>Does it come with films?</b></summary>

No. Tunnel plays the files you already have. It doesn’t sell, stream or find any.
</details>

<details>
<summary><b>Where do the posters come from?</b></summary>

From the artwork beside your files, and from TMDB if you say yes. Only a title and a year go out, never a file’s name.
</details>

<details>
<summary><b>Does it run on an Intel Mac, an iPhone or Windows?</b></summary>

No. It’s made for Apple silicon and macOS 26, and uses what they’re good at.
</details>

<details>
<summary><b>What is it made of?</b></summary>

A Rust engine reads your files with FFmpeg and keeps sound and picture in step. A Swift app hands every frame to the Mac’s own playback system, which does the hardware decoding, HDR and picture in picture. The whole design is in [docs/architecture.md](docs/architecture.md).
</details>

<details>
<summary><b>Who makes it?</b></summary>

[Caracal Labs](https://caracallabs.xyz/tunnel), an independent software lab in India.
</details>

## Take part

- **Something wrong, or a file that won’t play?** [Open an issue](https://github.com/siddharthrath1999/Tunnel/issues/new/choose).
- **A question or an idea?** [Discussions](https://github.com/siddharthrath1999/Tunnel/discussions).
- **Want to write code?** [CONTRIBUTING.md](CONTRIBUTING.md) comes first. The rule that matters most: no GPL code.
- **Like it?** A star helps other people find it.

<details>
<summary><b>Build it yourself</b></summary>

You’ll need an Apple silicon Mac with macOS 26 or later, Xcode 27 and a stable Rust toolchain.

```bash
scripts/build-dav1d.sh        # dav1d, for AV1 on M1 and M2
scripts/build-ffmpeg.sh       # FFmpeg, built LGPL-only
scripts/build-libass.sh       # libass, for styled subtitles
scripts/build-app.sh --open   # builds Tunnel.app and opens it
cargo test --release --workspace   # the engine’s tests
```

A build without a TMDB key works fully; it just has no TMDB switch. [CLAUDE.md](CLAUDE.md) says what every script does and how the app tests itself, and [docs/releasing.md](docs/releasing.md) how releases are made.
</details>

## Licence and credits

Tunnel is under the [Mozilla Public License 2.0](LICENSE). It’s made with FFmpeg (LGPL 2.1 or later), dav1d, libass, FreeType, HarfBuzz and FriBidi; the exact source of each is attached to every release. All third-party parts are in [LEGAL.md](LEGAL.md).

The films in these pictures are Spring, Caminandes and other open films by [Blender Studio](https://studio.blender.org/films/), (CC) Blender Foundation, or made up, with art made for them.

This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB. Dolby, Dolby Vision and Dolby Atmos are trademarks of Dolby Laboratories, and DTS of DTS, Inc. Other names belong to their owners. Tunnel isn’t affiliated with or endorsed by any of them.
