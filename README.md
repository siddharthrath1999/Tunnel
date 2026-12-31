<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="design/brand/tunnel-on-dark.svg">
    <img src="design/brand/tunnel-on-light.svg" alt="Tunnel" width="380">
  </picture>
</p>

<h3 align="center">A free video player for your Mac.</h3>

<p align="center">
  It gathers the films and shows on your drives, in your cloud and on your network,<br>
  and plays them beautifully.
</p>

<p align="center">
  <a href="https://github.com/siddharthrath1999/Tunnel/releases/download/v1.11.1/Tunnel-1.11.1.dmg"><b>Download for Mac</b></a> ·
  <a href="https://tunnellabs.online/">Website</a> ·
  <a href="https://tunnellabs.online/install/">How to install</a> ·
  <a href="#build-it-yourself">Build it yourself</a>
</p>

<p align="center"><sub>Version 1.11.1 · free and open source · Macs with Apple silicon, macOS 26 or later</sub></p>

<p align="center">
  <img src="site/assets/loops/play.gif" alt="Tunnel playing The Last Lighthouse: the glass controls fade in, a preview glides along the timeline, and they fade away again" width="860">
</p>

## What it's like

**The film comes first.** Nothing sits on the picture. Move the mouse and one bar of glass appears, with a timeline that previews where you're going and names the chapters, then fades away. Play at half speed or twice as fast, or go picture by picture.

**Skip Intro and Up Next, for your own shows.** Tunnel finds the intro by listening to the season, and when the credits roll, the next episode is ready. Films get Skip Credits, which takes you to a scene after the credits if it finds one.

**Hear every word.** Dialogue Boost brings the talk out from under music and effects, and Night Mode evens out loud and quiet. When lips and voices don't match, Lip Sync moves the sound until they do.

**Subtitles that keep time.** Tunnel finds the subtitle files beside a film and puts them back in step with the voices when they run early or late. When none are in your language, it makes them on your Mac: it translates the film's own, or listens and writes them. Missed a line? Press W: the last ten seconds again, with subtitles. Pick their font, size, colour and place. Nothing leaves your Mac.

**Your library, as calm as streaming.** Posters, stories, scores and cast from the files you already keep, and from TMDB if you switch it on. Home takes the colours of your films, and Films and Shows narrow down by genre, quality, year or length. My List keeps what's for later. Rest the pointer on a poster and it opens with a silent look at the film, made on your Mac from your own file. Go through it all with the arrow keys. New films join by themselves, and each film and show keeps the sound and subtitles you picked. Several files of one film are one title, with its trailers and extras beside it, and every film series has its own page. Drives can come and go: their films stay, and Tunnel tells you which drive to plug in. Films can also be on a NAS, connected from inside Tunnel, on an SFTP or FTP server, in a folder of Google Drive, OneDrive, Dropbox or iCloud Drive, or behind a web link; a small icon says where each one is. [Help](https://tunnellabs.online/help/) shows every one of these step by step, in pictures, and explains everything else Tunnel does.

**Your best copies, as they were made.** MKV, MP4, MOV, AVI, WebM, TS and WMV files, with HEVC, H.264, VP9, AV1, MPEG-2 or Xvid picture; HDR10 and Dolby Vision; Dolby Atmos, TrueHD and DTS; anime subtitles styled exactly as they were made, and the subtitles of Blu-rays and DVDs. TV recordings and DVDs show without comb-like stripes. Your Mac's own media chips decode HEVC and H.264; Tunnel decodes the rest.

**On your TV, too.** Click the TV button and the film goes on where it was, on an Apple TV or a TV with AirPlay. Your Mac becomes the remote control. (New in 1.11. We’ve tried it in Apple’s own player on a Mac, but not yet on a real TV: tell us how it goes on yours.)

**Yours alone.** No account, no ads, no tracking. Tunnel goes online only for what you switch on or ask for, and a film leaves your Mac only when you send it to your own TV.

<table>
  <tr>
    <td width="50%"><img src="site/assets/loops/skip.gif" alt="A click on Skip Intro jumps past an episode's intro"></td>
    <td width="50%"><img src="site/assets/loops/upnext.gif" alt="As the credits of Caminandes 2 roll, the Next episode button fills up"></td>
  </tr>
  <tr>
    <td align="center"><sub>Skip Intro, always in the same corner</sub></td>
    <td align="center"><sub>Up Next, when the credits roll</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="site/assets/loops/sync.gif" alt="Subtitles running early: Sync to the Speech, in the Audio and Subtitles panel, lines them up with the voices and says it moved them 2.4 seconds later"></td>
    <td width="50%"><img src="site/assets/loops/make.gif" alt="A film with only Spanish subtitles: Make Subtitles in English, in the Audio and Subtitles panel, translates them on the Mac, and the English subtitles take their place"></td>
  </tr>
  <tr>
    <td align="center"><sub>Sync to the Speech, in seconds</sub></td>
    <td align="center"><sub>Subtitles in your language, made on your Mac</sub></td>
  </tr>
</table>

<p align="center">
  <img src="site/assets/loops/library.gif" alt="Tunnel's library: the pointer rests on a poster, which opens with a silent look at the film, its score and its story; a click goes to the film's own page" width="860">
</p>

<sub>Most films in these pictures are made up, with art made for them. Caminandes, Sprite Fright and Spring are <a href="https://studio.blender.org/films/">Blender Studio</a>'s open films, (CC) Blender Foundation.</sub>

## Install

1. [Download Tunnel](https://github.com/siddharthrath1999/Tunnel/releases/download/v1.11.1/Tunnel-1.11.1.dmg) and open the disk image.
2. Drag Tunnel into Applications.
3. Open it. The first time, macOS asks first: go to **System Settings › Privacy & Security** and click **Open Anyway**.

Why the extra step? Tunnel isn't notarized by Apple: that needs a paid Apple Developer membership ($99 a year), and Tunnel is free and makes no money. The [install guide](https://tunnellabs.online/install/) walks through it, with what to do if macOS says the app is damaged and how to check your download.

## What's next

- [x] The player, Skip Intro and Up Next, and the library
- [x] Beta 1
- [x] Beta 2: subtitle files, subtitles that sync to the speech, and subtitles made on your Mac
- [x] Beta 3: subtitles in your language, made and translated on your Mac, with no accounts and nothing sent away
- [x] Beta 4: your library your way (remove or change any drive or folder), a smoother library, and Settings with real options
- [x] Beta 5: a new library look with depth and gentle motion, posters and details that find real-world file names (with TVmaze and AniList as backups), and a sidebar that never gets cut off
- [x] Beta 6: Tunnel updates itself (Check for Updates, with Sparkle), an Audio and Subtitles panel that scrolls and works by keyboard, and an installer window that fits every screen
- [x] Beta 7: the first update to arrive inside Tunnel, with steadier self-checks behind the scenes
- [x] Beta 8: Start Over beside every Resume, ticks on what you've watched, the next episode waiting on Home, and a steadier, safer Tunnel underneath
- [x] 1.0: out of beta, after a full check of everything Tunnel does: thousands of damaged files, security and privacy, a long playback run and accessibility
- [x] 1.0.1: pictures in TS, M2TS and AVI files, and a plain message when a picture can't play yet
- [x] 1.1: the formats that were missing (WebM, AV1, MPEG-2, Xvid, Windows Media, ProRes) and Skip Credits for films
- [x] 1.1.1: subtitles from Blu-rays, DVDs and TV recordings, and subtitle files that show in the player window
- [x] 1.2: speed and picture by picture, chapters on the timeline, TV recordings and DVDs without the comb, and fixing a wrong match
- [x] 1.3: films on network drives, new films that join by themselves, sound and subtitle choices that stick, and "What did they say?"
- [x] 1.4: Home and film pages with scores, story and cast, the library by keyboard, updates that download themselves, and What's New in moving pictures
- [x] 1.4.1: films, shows and people open with a click again
- [x] 1.4.2: every picture of a film reaches the screen, so films play smoothly
- [x] 1.4.3: subtitles stay put through full screen, and a click beside a panel only closes it
- [x] 1.5: posters that open up with silent previews of your own films, a card with the facts as a film starts, a richer pause screen, and subtitles the way you like
- [x] 1.6: films from Google Drive, OneDrive, Dropbox and iCloud Drive folders, from a web link, and from a NAS connected inside Tunnel
- [x] 1.7: films from SFTP and FTP servers, with a warning before anything goes out unprotected
- [x] 1.7.1: untidy file names find their films and shows
- [x] 1.8: every service on one page, with how to add it; a page for the titles Tunnel could not place; and how good a file really is
- [x] 1.8.1: a film's quality as one plain line, for cloud films before you play them too
- [x] 1.8.2: artwork on every card of a film in the cloud
- [x] 1.9: a richer library: a new Home, filters and sorting, My List, Genres, and silent previews for films in Google Drive and Dropbox
- [x] 1.9.1: Settings made anew, with pages that scroll in a window of any size
- [x] 1.10: Dialogue Boost, Night Mode and Lip Sync, and Skip Intro on time, with IntroDB's list for the gaps if you want it
- [x] 1.11: AirPlay to a TV, several versions of a film as one title, extras, a page for every film series, and choosing artwork
- [x] 1.11.1: a spare copy of your library, and what else one thorough check of everything found

Found a problem or have an idea? [Open an issue](https://github.com/siddharthrath1999/Tunnel/issues/new/choose). For anything else, write to [hello@tunnellabs.online](mailto:hello@tunnellabs.online).

## Build it yourself

You'll need an Apple silicon Mac with macOS 26 or later, Xcode 27 and a stable Rust toolchain.

```bash
scripts/build-dav1d.sh        # dav1d, for AV1 on M1 and M2
scripts/build-ffmpeg.sh       # FFmpeg, built LGPL-only
scripts/build-libass.sh       # libass, for styled subtitles
scripts/build-app.sh --open   # builds Tunnel.app and opens it
scripts/make-dmg.sh           # optional: the disk image, as released
```

A build without a TMDB key works fully; it just has no TMDB switch. How releases are made: [docs/releasing.md](docs/releasing.md).

<details>
<summary>Tests and the self-test</summary>

```bash
cargo test --release --workspace                              # the Rust engine
scripts/make-test-clips.sh && scripts/make-library-clips.sh   # test films into testdata/
# the player, as a viewer uses it (muted), then the library
open -W -n --env TUNNEL_SELFTEST=1 --env TUNNEL_TEST_VOLUME0=1 build/Tunnel.app --args "$PWD/testdata/p3-sdr-srt.mkv"
open -W -n --env TUNNEL_SELFTEST=library build/Tunnel.app
```

The self-tests run muted and need no screen recording; [docs/architecture.md](docs/architecture.md) lists what they check, and [docs/prototypes.md](docs/prototypes.md) the prototypes behind the player.

</details>

## How it works

A Rust engine reads your files with FFmpeg and keeps sound and picture in step; a Swift app hands every frame to the Mac's own playback pipeline, the one that does hardware decoding, HDR and picture in picture.

<details>
<summary>The layers</summary>

| Layer | Technology |
| --- | --- |
| App | Swift and SwiftUI, macOS 26 and later, Apple silicon only |
| Engine | Rust: reads files, keeps sound and picture in step, handles subtitles and the library |
| File reading, and formats Apple doesn't decode | FFmpeg, built LGPL-only, with dav1d for AV1 |
| Presentation | Apple's sample-buffer pipeline: hardware decoding, HDR and Dolby Vision mapping, picture in picture |
| Styled subtitles | libass |
| Posters and details | Your own NFO files and artwork first; TMDB if you switch it on |

The full design is in [docs/architecture.md](docs/architecture.md), and the research behind it in [docs/research](docs/research/). The logo's drawings are in [design](design/).

</details>

## Contributing

Bug reports and ideas are very welcome as [issues](https://github.com/siddharthrath1999/Tunnel/issues/new/choose). Before writing code, read [CONTRIBUTING.md](CONTRIBUTING.md); the most important rule is no GPL code.

## Licence and credits

Tunnel is licensed under the [Mozilla Public License 2.0](LICENSE). It's made with FFmpeg (LGPL 2.1 or later), dav1d, libass, FreeType, HarfBuzz and FriBidi; the exact source of each is attached to every release. All third-party parts and their licences are in [LEGAL.md](LEGAL.md).

This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB.

Dolby, Dolby Vision and Dolby Atmos are trademarks of Dolby Laboratories. Tunnel is not affiliated with, endorsed or certified by Dolby.
