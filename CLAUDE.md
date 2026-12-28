# Tunnel: notes for AI coding agents

Tunnel is a free, open-source (MPL-2.0) video player for Apple Silicon Macs. A Rust engine reads files with FFmpeg and feeds Apple's sample-buffer pipeline; the app is Swift/SwiftUI.

## Where things are

| Path | What it is |
| --- | --- |
| `docs/architecture.md` | The engine and app architecture (the spec) |
| `docs/prototypes.md` | The seven playback prototypes, their pass marks and status |
| `app/` | The Tunnel app (Swift): `Playback/` is the render layer proven in the prototypes, `Player/` the player window, `Library/` the library and its window, `App/` menus and opening files |
| `scripts/build-app.sh` | Builds the engine and the app into `build/Tunnel.app` (signed ad hoc) |
| `scripts/make-episode-clips.sh` | Makes three short episodes with chapter markers, and links prototype 7's season as `testdata/season`, for checking Skip Intro, Up Next and listening |
| `scripts/make-library-clips.sh` | Makes three short films in `testdata/library/Films` (one with its own NFO file, poster and backdrop), for checking the library |
| `scripts/make-subtitle-clips.sh` | Makes `testdata/subs` from prototype 7's spoken film, for checking subtitle files, Sync to the Speech and subtitles made on the Mac |
| `scripts/make-disc-subtitle-clips.sh`, `scripts/disc-subtitles.swift`, `scripts/vobsub-index.py` | Makes `testdata/disc-subs` in a few seconds: films with Blu-ray, DVD, TV and DivX picture subtitles, MP4 and WebVTT text, and subtitle files beside one |
| `scripts/check-disc-subtitles.sh` | Plays those four at a time in a copy of the built app and looks at the subtitles really on screen (`TUNNEL_PROBE=disc-subtitles`); needs an unlocked screen, takes about a minute |
| `scripts/make-track-clips.sh` | Makes `testdata/tracks`: a short film with 24 subtitle files beside it, for checking the Audio and Subtitles panel scrolls and works by keyboard; and `testdata/choices`: a show and films in several languages, for checking picks are remembered (`TUNNEL_PROBE=choices`) and "What did they say?" (`TUNNEL_PROBE=said`) |
| `scripts/make-credits-clips.sh` | Makes `testdata/credits`: a film with end credits, a scene between them and no chapters (the page of credits drawn by `scripts/credits-text.swift`), for checking Skip Credits (`TUNNEL_PROBE=credits`); `TUNNEL_PROBE=credits-look` says where any film's credits were found, such as the open films' |
| `scripts/make-damaged-clips.sh` | Makes `testdata/damaged`: films cut short, scrambled or emptied, for `TUNNEL_PROBE=damaged-play` and the message a film that can't open gets |
| `scripts/make-sound-format-clips.sh` | Makes test films for the sound formats the app's self-test checks (MP3, MP2, Apple Lossless, HE-AAC, WMA, Blu-ray's and DVD's LPCM), and one Tunnel can't play |
| `scripts/make-format-clips.sh`, `scripts/field-stream.py` | Makes `testdata/formats`: short films in every container and picture format, playable and not yet, with their number written in the picture |
| `scripts/check-app.sh` | Runs the app's whole self-test suite on test copies of the built app and prints a line per run; `player`, `others`, `windows` or names pick a part. `player` and `others` run in all but invisible windows beside whoever is using the Mac: prefer them. `windows` needs the Mac left alone (about six minutes): ask the owner first. Needs an unlocked screen and to run outside a sandbox |
| `scripts/check-network.sh`, `scripts/pretend-nas.py` | Films and a library folder on a network drive that pauses, fails, goes away and is too slow: a pretend one, on this Mac alone (`TUNNEL_PROBE=network`, `network-library`), and the page for connecting to a NAS (D91, `Library/ConnectView.swift`), with a stand-in for macOS's own windows; `TUNNEL_FRESH` and `TUNNEL_LOOK` as for the cloud; needs an unlocked screen and to run outside a sandbox, takes a minute and a half. `TUNNEL_STUCK=<folder>` keeps a sample of whatever holds the windows up |
| `scripts/check-cloud.sh`, `app/Sources/Tunnel/App/CloudTest.swift` | Films in a cloud service's folder (D88), with a pretend Google Drive on a small disk image whose files say they aren't on this Mac: adding, playing, the service closing and opening, and that Tunnel reads no film by itself (`TUNNEL_PROBE=cloud`). In a corner of the screen, about a minute; needs an unlocked screen and to run outside a sandbox. `TUNNEL_CLOUD_REAL=<folder>` plays a film from a real service's folder instead, and says how much of it came down (D92). `TUNNEL_FRESH=1` takes the program just built, `TUNNEL_LOOK=<folder>` keeps pictures |
| `scripts/check-web.sh`, `scripts/pretend-web.py`, `app/Sources/Tunnel/App/WebTest.swift` | Films from a web link (D90), through File > Open Web Link…, from a pretend server on this Mac that pauses, fails, breaks off, is slow and lets links run out (`TUNNEL_PROBE=web`). In a corner of the screen, a minute and a half; needs an unlocked screen and to run outside a sandbox. `TUNNEL_WEB_LINK=<link>` only plays and jumps in a real film; `TUNNEL_FRESH` and `TUNNEL_LOOK` as for the cloud |
| `scripts/check-updates.sh` | Tunnel updating itself: a pretend new version on a list only this Mac serves is found, downloaded, mentioned in the sidebar and relaunched into (`TUNNEL_PROBE=updates`); needs the update key, an unlocked screen and to run outside a sandbox, takes under a minute. `TUNNEL_NEWS=ready`, `found` or `asking` only shows the sidebar's line, and `TUNNEL_WINDOW="{860, 560}"` opens a test copy's library in another size |
| `scripts/compare-vlc.py`, `scripts/measure-player.swift` | Tunnel and VLC side by side (D71): how soon a film opens and a jump lands, read off the screen, and what the whole Mac takes while each plays. Works on copies in a folder of yours, never the installed apps (`TUNNEL_PROBE=watch` only plays). Needs an unlocked screen, the Mac left alone and to run outside a sandbox; a minute in which something else was busy is taken again |
| `scripts/check-formats.sh` | Plays them all in a copy of the built app, four at a time, and reads the number on screen (`TUNNEL_PROBE=picture`); needs an unlocked screen, takes two to three minutes. `TUNNEL_FEED=callbacks` checks macOS 26's way of feeding |
| `scripts/make-smooth-clips.sh` | Makes `testdata/smooth`: twenty seconds of an open film in seventeen kinds of film, each picture's number written across it (about seven minutes, once) |
| `scripts/check-smooth.sh`, `scripts/measure-smooth.swift` | Whether films really play smoothly (D80): plays those in full screen in a copy of the built app and counts, off the screen, the pictures that never showed. Run it before every release and whenever `Playback/` changes: Tunnel's and Apple's own counters don't notice them. Needs an unlocked screen, the Mac left alone and to run outside a sandbox; three to five minutes. `TUNNEL_VLC=<VLC.app>` measures VLC beside it, `TUNNEL_APP=` another version |
| `scripts/make-tv-clips.sh`, `scripts/tv-text.swift` | Makes `testdata/tv`: made-up TV recordings and DVDs whose pictures come in halves, each with the original it was made from |
| `scripts/check-tv.sh` | Compares what Tunnel makes of them with the originals (`TUNNEL_PROBE=halves`, about 15 s, works while the screen is locked), then jumps and steps in them (needs an unlocked screen) |
| `scripts/fetch-windows-media-samples.sh` | Fetches six short Windows Media and Flash films (FFmpeg's test samples, pinned checksums) for the damaged-films test: the Mac's ffmpeg can't make VC-1 or VP6 |
| `scripts/fetch-open-films.sh` | Fetches six of Blender Studio's open films (Creative Commons Attribution) into `testdata/open-films`, with pinned checksums: the website's film clips are cut from them |
| `scripts/make-film-clips.sh` | Cuts the website's reel of film clips into `site/assets/clips` from those films |
| `scripts/make-player-clips.sh` | Has the app draw its own player over scenes of those films, frame by frame, for every picture of the player on the website (`site/assets/player`): the website never draws the player itself |
| `design/` | Design rounds as canvas source files; round 1 approved (D25) |
| `docs/research/` | The December 2026 research report and its notes |
| `scripts/make-dmg.sh` | Packs `build/Tunnel.app` into the download disk image, with its window laid out by `scripts/dmg-art.swift` and `scripts/dmg-window.swift` (needs to run outside a sandbox) |
| `scripts/make-update-key.swift`, `scripts/appcast.swift` | In-app updates (Sparkle, D46): the update-signing key (made once, kept in Keys and Secrets, never in git), and adding a signed release to `site/appcast.xml`, the list of versions the app checks |
| `scripts/pack-library-source.sh` | Packs the LGPL libraries' exact source for each release |
| `docs/releasing.md` | How to make a release |
| `site/` | The website: home page, What's New and install guide. Two places publish it (D55): Cloudflare at tunnellabs.online, by hand with `scripts/publish-site.sh` after pushing; and GitHub Pages at the old address, by itself (`.github/workflows/pages.yml`), whose pages send people on and whose `appcast.xml` is where Tunnel looks for updates |
| `site/whats-new/releases.json`, `scripts/make-whats-new.py` | What's New (D74): the list of versions and their stories, for the website's page (which the script makes) and the app's own window (`--clips` makes the small pictures it carries, `app/Resources/WhatsNew`). `TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=whatsnew TUNNEL_NEWS=new` checks the window |
| `scripts/publish-site.sh` | Publishes `site/` to Cloudflare (files only, `wrangler.jsonc`, the free plan), then checks every live file is ours, byte for byte; `--check` only checks |
| `app/Sources/Tunnel/App/MouseTest.swift` | The library by mouse alone (D78): clicks every kind of thing in it with real pointer events, and looks whether what it opened is still there a moment later (`scripts/check-app.sh mouse`, or `TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=mouse` with any `TUNNEL_DEMO`). Run it whenever the library's window or sidebar changes |
| `app/Sources/Tunnel/App/LayoutTest.swift`, `scripts/make-odd-library.sh` | Whether every page of the library holds together (D94): films with very wide, square and upright pictures, artwork of the wrong shape and names far too long, in four window sizes; nothing may lie on anything else, under the sidebar or in the title bar (`TUNNEL_SELFTEST=library-demo TUNNEL_PROBE=layout TUNNEL_DEMO=testdata/odd`, in a corner of the screen; `TUNNEL_SIZE=usual` for one size, `TUNNEL_SHOTS=<folder>` with `TUNNEL_BEHIND=1` keeps pictures). Run it whenever a page, a card or a picture's size changes |
| `app/Sources/Tunnel/App/SubtitlePlaceTest.swift`, `OutsideTest.swift` | Where subtitles are, picture by picture, as the controls come and go and the window changes size (`TUNNEL_PROBE=subtitle-place`), and clicks beside an open panel (`TUNNEL_PROBE=outside`), D83. Both work in a corner of the screen (`TUNNEL_SLOT=0`; `TUNNEL_SLOT_WIDTH=1120` for a window as big as people have) |
| `app/Sources/Tunnel/App/PreviewTest.swift`, `scripts/make-preview-clips.sh` | Silent previews (D85): `TUNNEL_SELFTEST=library-demo TUNNEL_DEMO=testdata/previews TUNNEL_PROBE=previews` checks every rule about them in a corner of the screen (the script makes that small library from the open films), and `TUNNEL_SELFTEST=previews TUNNEL_PREVIEW_DIR=<folder> Tunnel <films…>` only makes them, without a window. `TUNNEL_BEHIND=1` with a `TUNNEL_SLOT` puts a test library whole but under every other window, for `screencapture -l` |
| `app/Sources/Tunnel/App/PosterTest.swift` | Posters that open under the pointer, colour from the artwork and pictures flying between pages (D86): `TUNNEL_SELFTEST=library-demo TUNNEL_DEMO=testdata/demo TUNNEL_PROBE=posters`, in a corner of the screen with a pointer of its own. For pictures, `TUNNEL_DEMO_OPEN=<title>` opens that poster on the page `TUNNEL_DEMO_PAGE` shows, and `TUNNEL_DEMO_THEN=page` or `back` goes on to its page, or there and back |
| `app/Sources/Tunnel/App/LookTest.swift` | The pause screen (`TUNNEL_PROBE=pause`; `TUNNEL_SNAPSHOT_STORIES=<folder>` with `TUNNEL_SNAPSHOT_DIR` and `TUNNEL_SNAPSHOT_FRAME` draws it for every title in a folder), the opening card (`TUNNEL_PROBE=opening`: once, with the right facts, never after a pause) and how subtitles look (`TUNNEL_PROBE=subtitle-look`: every choice in Settings read off a playing film; `TUNNEL_SHOTS=<folder>` keeps pictures of those Settings pages), D84. All work in a corner of the screen |
| `scripts/make-loops.sh` | Makes the website's, README's and Notion's moving pictures of Tunnel (videos and GIFs in `site/assets/loops`) from the real player controls drawn frame by frame |
| `scripts/make-library-pictures.sh`, `scripts/record-window.swift` | Makes the website's pictures of the library (`site/assets/shots`) and What's New's moving ones (`site/assets/library`) by filming the real app's window, the library's or a playing film's, going through a tour (`TUNNEL_DEMO_KEYS`, see `KeysTest.swift`); some over the open films. Needs an unlocked screen, the Mac left alone and to run outside a sandbox; about three minutes for all of them, or name the ones you want |
| `scripts/make-demo-library.sh` | Makes a demo library of made-up films (art by `scripts/demo-art.swift`) for pictures of Tunnel; open it with `TUNNEL_SELFTEST=library-demo TUNNEL_DEMO=testdata/demo`. `TUNNEL_DEMO_PAGE="film:Northbound"` (or `show:`, `person:`, `search:`, `settings:`) opens one page, `TUNNEL_DEMO_ONLINE=1` asks TMDB about files with real names, `TUNNEL_DEMO_PARTLY=<title>` is one half watched, `TUNNEL_PROBE=keys` goes through it by keyboard. `TUNNEL_SELFTEST=library TUNNEL_PROBE=titles` checks what the pages are made from |
| `scripts/build-dav1d.sh` | Builds dav1d (AV1 for Macs without a decoder for it) into `third_party/dav1d`; run it before `build-ffmpeg.sh` |
| `scripts/build-ffmpeg.sh` | Builds the LGPL-only FFmpeg into `third_party/ffmpeg` and checks its licence |
| `scripts/build-libass.sh` | Builds libass with FreeType, HarfBuzz and FriBidi into `third_party/libass` (styled subtitles) |
| `LEGAL.md` | Licence stack, third-party licences, trademarks and data credits |
| `notes/` | The project's records: Home (where we are), Decisions (D-numbered), Roadmap, Changelog; read in Obsidian or on GitHub. `notes/private/` (the owner's own tasks) stays out of git |

## Rules

- **No GPL or AGPL code or dependencies.** Don't copy from mpv, IINA, alass, Intro Skipper or other GPL projects. Study them, then write our own.
- **FFmpeg stays LGPL-only.** Never configure it with `--enable-gpl` or `--enable-nonfree`; the build script refuses to finish if either slips in.
- **Plain format names in the app.** Write "Dolby Vision" and "Dolby Atmos" as text; the app and the website use no format logos (D73). The website shows Apple's logo by the owner's choice (D38): keep its footer's trademark notice and `LEGAL.md` in step with it.
- **Apple Silicon and macOS 26+ only.** The renderer code must support both the macOS 26 enqueue API and the macOS 27 Receiver API.
- **No media in git.** Test clips live in `testdata/` (ignored). Scripts make them, or download free samples with pinned checksums (`scripts/fetch-dv-samples.sh`).
- **Privacy.** No telemetry. No network request without a visible, user-controlled reason.
- **Keep it on this disk.** Build output, dependencies and test media stay inside the repo folder.

## Records

- Keep `notes/` current in the same commit as the work: tick Home's list, add a new decision (next D-number) to Decisions, and add a line to the Changelog. Bugs and tasks go to GitHub Issues; the owner's own tasks go to `notes/private/`. Notion HQ is a frozen archive (D42): don't update it.

## Checks

- Check what you changed while building, then run the full self-tests once at the end of a piece. A release whose code hasn't changed since that run gets a smoke test and the disk-image checks, not the whole suite again. Fix flaky checks instead of rerunning them.

## Commits

Small, focused commits with a clear message. Sign off for the Developer Certificate of Origin (`git commit -s`).
