# Legal notes

This page records Tunnel's licence stack and the legal choices behind it. It is not legal advice; open questions are marked.

## Licence stack

| Component | Licence | How Tunnel uses it |
| --- | --- | --- |
| Tunnel's own code | MPL-2.0 | Everything in this repository unless marked otherwise |
| FFmpeg (libavformat, libavcodec, libswresample, libavutil) | LGPL-2.1-or-later | Built from source by `scripts/build-ffmpeg.sh` without `--enable-gpl` or `--enable-nonfree`; the script fails if either is enabled. Sound decoders: TrueHD/MLP, DTS, FLAC, Opus, Vorbis, Apple Lossless, Windows Media Audio, PCM, Blu-ray's and DVD's LPCM, and a few kinds from old AVI and Flash files; MP3 and MP2 are only framed by FFmpeg and decoded by Apple. Picture decoders (since 1.1): VP8, VP9, MPEG-1, MPEG-2, MPEG-4 Part 2 (Xvid, DivX), Windows Media Video and VC-1, ProRes, Motion JPEG and Flash's (Sorenson H.263, VP6). H.264 and HEVC are decoded by Apple only. One encoder, FFmpeg's own for Dolby Digital Plus (since 1.11), for surround sound on its way to a TV over AirPlay |
| libass 0.17.5 | ISC | Styled subtitles; built from source by `scripts/build-libass.sh` |
| FreeType 2.15.0 (via libass) | FreeType License (chosen over its GPL option) | Font rendering |
| HarfBuzz 15.2.0 (via libass) | MIT | Text shaping |
| FriBidi 1.0.18 (via libass) | LGPL-2.1-or-later | Bidirectional text; static, so the same relinking note as FFmpeg applies |
| dav1d 1.5.5 | BSD-2-Clause, with the Alliance for Open Media's patent licence | AV1 decoding on Macs whose chip has no AV1 decoder (M1 and M2); built from source by `scripts/build-dav1d.sh` and called through FFmpeg |
| Sparkle 2.11.2 | MIT (its notice ships in the app as `Sparkle-LICENSE.txt`) | In-app updates (D46): the framework as Sparkle builds and signs it |
| `dolby_vision` Rust crate, with bitvec, bitvec_helpers, bitstream-io, crc, tinyvec, anyhow and their small helpers | MIT (the helpers: MIT, Apache-2.0 or Zlib, all permissive) | Reads and rewrites Dolby Vision RPUs to convert profile 7 to 8.1 |

Rust dependencies and their licences: `cargo tree -e normal --format "{p} {l}"`. Since 1.1 every build carries their licence texts, and those of FFmpeg, dav1d and the libass libraries, in `Tunnel.app/Contents/Resources/Licences` (`scripts/build-app.sh`; up to 1.0.1 only Sparkle's went along). The FreeType License's required credit is in the About window: "Portions of this software are copyright © The FreeType Project (www.freetype.org). All rights reserved."

**LGPL compliance.** FFmpeg and FriBidi are linked statically. Because Tunnel is open source, anyone can rebuild it, including against a modified FFmpeg or FriBidi, from this repository; `scripts/build-ffmpeg.sh` holds the exact configure line. Each GitHub release attaches the exact source of every library in that build (FFmpeg 9.1 from its official tag, and the dav1d, libass, FreeType, HarfBuzz and FriBidi archives the build scripts download with pinned checksums), and the About window credits them. Releases are signed ad hoc and not notarised by Apple (the project doesn't pay for Apple's Developer Program), which adds no relinking restriction. *Open question:* a lawyer's review of this before 1.0.

## Methods from GPL projects, written afresh

Some of the best descriptions of what Tunnel needs come from GPL projects, so Tunnel uses their published methods and writes its own code:

- **Skip Intro and credits** (`tunnel-analysis`): episodes of a season are compared by audio fingerprint, the method Plex and Jellyfin's Intro Skipper (GPL-3.0) describe. The fingerprint is the energy-difference method published by Haitsma and Kalker (ISMIR 2002), with Tunnel's own bands, timing and matching. No Intro Skipper or Chromaprint code.
- **Automatic subtitle sync** (`tunnel-analysis`): the speech-mask and cross-correlation method that ffsubsync (MIT) publishes, written afresh. Nothing from alass (GPL-3.0).
- **Generated subtitles** use Apple's on-device Speech framework.

## Patents

Tunnel prefers Apple's system decoders (VideoToolbox and AudioToolbox), which Apple licenses, for H.264, HEVC, AC-3 and E-AC-3. *Open question:* whether to keep FFmpeg's own software H.264/HEVC decoders as a fallback for files Apple's hardware rejects; to decide with a lawyer and record here. *Open question:* FFmpeg's TrueHD and DTS (including DTS-HD) decoders are in the build since prototype 4, because Apple has no decoder for them; whether any patents still apply to decoding them in software is for the same lawyer's review. *Open question:* the picture decoders added in 1.1. VP8, VP9 and AV1 come with royalty-free patent licences from their makers; MPEG-2, MPEG-4 Part 2 and VC-1 had paid patent pools, and whether every patent has run out in every country is for that review too.

## Trademarks

Dolby, Dolby Vision, Dolby Atmos, Dolby TrueHD, DTS, HDR10+ and other format names are trademarks of their owners. The app names formats in plain text only, uses no format logos, and does not claim certification.

Google Drive, OneDrive, Dropbox, Box, Proton Drive and iCloud Drive are trademarks of their owners. The app names them in plain text to say where a film is, with plain icons of its own (decision D88). On the page for adding films and in the sidebar, a service whose own app is installed shows that app's icon, unchanged, as macOS hands it over; Tunnel carries and fetches none of their logos (decision D103). The website shows the services' own icons, small, beside their names: in the list of places on the home page and in Help, by the owner's choice since 30 Dec 2026 (decision D108), and inside pictures and films of that page of the app. They are copies of the services' icons, unchanged in shape and colour; Proton Drive's stands on a plain white tile. They only say which page is about which service. Tunnel isn't affiliated with any of them, and the footers of those pages say so. If an owner asks, their icon comes down and their name stays in plain text. The icons for a folder, a drive, a NAS, a server and a link are our own drawings.

The website's home page shows five format logos in one quiet row, small and in one colour: 4K Ultra HD, HDR10, Dolby Vision, Dolby Atmos and DTS, by the owner's choice since 30 Dec 2026 (decision D108; from 26 Dec it had shown none, D73). They come from the owner's own icon pack, whose sources are Wikimedia Commons' copies of the logos. These marks belong to the companies behind the formats, which license them to their partners, and Tunnel isn't one: the row says which formats Tunnel plays, claims no certification, and the footer says whose marks they are. If an owner asks, that logo comes down the same day and the plain word stays. Everywhere else, in the app as on the website, formats are plain words. Its Download buttons show Apple's logo, by the owner's choice (D38). Apple licenses its logo to its partners, and Tunnel isn't one, so the footer says Tunnel isn't affiliated with, certified or endorsed by any of the companies named. If a trademark owner asks, the logo comes down. GitHub's mark appears only as a link to Tunnel's GitHub page, unchanged and smaller than Tunnel's own, as GitHub's logo policy allows.

The website's comparison pages (`site/compare`, decision D133) name VLC, IINA and Infuse, in plain words and without their logos. VLC is a trademark of VideoLAN, Infuse's name belongs to Firecore and IINA's to its makers. Each page says that Tunnel isn't affiliated with or endorsed by them, where its facts come from and when they were checked, and how to tell us of a mistake.

## Data services

- **TMDB** (in use since beta 1, decision D30): off until the viewer switches it on; only a film's or show's title and year are sent. Tunnel shows TMDB's logo and its notice, "This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB.", in Settings, on the first-run screen and in the About window, and keeps nothing from TMDB longer than six months, as its terms require. Tunnel uses a free, personal (non-commercial) TMDB key, which fits Tunnel being free with no ads or payments; taking donations or any income later would need TMDB's agreement first. The key is copied into the app at build time and is never in this repository.
- **TVmaze** and **AniList** (from beta 5, decision D43): asked only when TMDB doesn't know a title, under the same switch and the same rules (only a title and year are sent; nothing is kept longer than six months). TVmaze's data is under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) and credited beside the switch and in the About window; AniList's API is free for apps earning under $150 a month, which Tunnel does. Neither needs a key.
- **MDBList** (from 1.4, decision D75): the scores of IMDb, Rotten Tomatoes, Metacritic and Letterboxd, only for viewers who paste in a key of their own (its terms don't allow one key shared inside an app). Tunnel sends the key and TMDB's numbers for the library's titles, keeps the scores seven days at most, and names the sites in plain text, without their logos. The names belong to their owners.
- **IntroDB** (from 1.10, decision D122): times of intros, recaps and credits sent in by viewers, off until the viewer says yes. Its whole list is fetched at most once a week and looked up on the Mac, so IntroDB never learns which film or episode anybody watches; switching it off deletes the list. The list is under the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Tunnel shows the credit it asks for, "Contains data from IntroDB (introdb.app), available under the ODbL.", beside the switch and in the About window. The list isn't part of the app or of this repository, and Tunnel doesn't change it or pass it on.
- **Subtitle websites:** none (decision D35). Tunnel makes and translates subtitles on the Mac with Apple's own speech recognition and translation; macOS downloads a language from Apple the first time, after asking.

## The website's typeface

The website's headings are set in [Bricolage Grotesque](https://github.com/ateliertriay/bricolage) by Mathieu Triay, under the SIL Open Font License 1.1. The website serves its own copy, cut down to the letters and weights it uses, with the licence beside it (`site/assets/fonts/OFL.txt`).

## Film clips on the website and in What's New

The website shows short, silent clips (10 to 15 seconds) from Blender Studio's open films, cut from the copies that `scripts/fetch-open-films.sh` fetches from Blender's own video site, video.blender.org: plain by `scripts/make-film-clips.sh`, and with Tunnel's own player drawn over them, by the app itself, by `scripts/draw-demo-frames.sh` and `scripts/make-demos.sh`. Each film is shared under a Creative Commons Attribution licence, which allows this with credit. The tunnel at the top and the bottom of the home page, and in the picture shown when the website is shared, is made of about fifty still scenes from these films, bent onto its walls by `scripts/tunnel-art.swift`. The clips are shortened and have no sound, and they leave out the films' title logos, which the licences don't cover. Tunnel's own What's New window shows small copies of some of them, with the same credit (`app/Resources/WhatsNew`).

Credit: **(CC) Blender Foundation | [studio.blender.org](https://studio.blender.org)**

| Film | Year | Licence |
| --- | --- | --- |
| Spring | 2019 | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Charge | 2022 | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| Sprite Fright | 2021 | Creative Commons Attribution (its project page names [version 1.0](https://creativecommons.org/licenses/by/1.0/)) |
| Tears of Steel | 2012 | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| Caminandes 2: Gran Dillama | 2013 | Creative Commons Attribution, as its end credits say |
| Caminandes 3: Llamigos | 2016 | Creative Commons Attribution, as its end credits say |

The Cartographers, the subtitle scenes and the library's films in this repository are made up, with art made for them.

## Posters of real films, on tunnellabs.online alone

By the owner's choice of 31 December 2026 (decision D134), the pictures of Tunnel's library on tunnellabs.online show famous films and shows with their real posters, as the app shows them after looking a title up at TMDB. The posters, wide pictures and title lettering belong to the studios and broadcasters behind them. What we hold to:

- **They're only ever part of a picture of Tunnel's own window**, small, to show what the library does. Nothing of those films plays: whatever moves is an open film or made up.
- **Everyone is named** on [Sources and credits](https://tunnellabs.online/credits/), which every page's footer leads to. It says that Tunnel offers no films, that nobody named there endorses it, and where to write to have a picture taken down. A request is honoured, not argued with.
- **Naming isn't a licence.** Credit doesn't replace permission, and whether a use like this is fair is decided case by case (17 U.S.C. § 107 in the United States, other rules elsewhere). *Open question,* for the same lawyer's review as the patents.
- **None of them are in this repository**, its README, its releases, the app or the pictures shown when a link is shared. The files take the place of the made-up ones only when the website is published (`scripts/publish-site.sh`), so a complaint about one can't touch the source code or the list of versions the app reads here.
- **TMDB:** the same free key and terms as the app's, with its logo and notice on the credits page. Its terms are for non-commercial use, and let nothing be kept longer than six months: the pictures are made again before then (next by June 2027), and come down first if TMDB asks.
