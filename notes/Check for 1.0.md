# The check for 1.0

The full check before Tunnel left beta (D49); 1.0 followed on 18 December 2026 (D52): what's been looked at, what was found, and what was done. Fixed before 1.0: anything a viewer would hit. Smaller finds go to [GitHub Issues](https://github.com/siddharthrath1999/Tunnel/issues) for 1.x.

## Damaged and unusual files

- [x] **The engine's file-reading code**, read line by line where it slices or indexes what a file says (E-AC-3 and AC-3 headers, HEVC units, Dolby Vision, SRT tags, subtitle files, the C entry points): every spot checks its bounds first.
- [x] **A guard on every way in.** Rust stops the whole app when an engine error reaches the app, so one unexpected error anywhere in the engine would close Tunnel. All 43 entry points now turn such an error into an ordinary "can't play this" error (a test proves it).
- [x] **6,000 damaged copies** of 20 test films and subtitle files (bytes flipped, stretches overwritten, zeroed, repeated or cut out, files cut short), read through everything the app uses: opening, every packet, seeking, sound decoding, Dolby Vision, subtitles and Sync to the Speech's lines. None crashed or stopped the engine (`cargo test --release -p tunnel-capi --test damaged_files`; `TUNNEL_DAMAGE_ROUNDS` for more).
- [x] **Damaged films in the player** (`scripts/make-damaged-clips.sh`, then `TUNNEL_SELFTEST=qa TUNNEL_PROBE=damaged-play` on each): cut short, or with 2 MB scrambled in the middle, MKV and MP4 alike, they play, carry on past the damage and end properly. One whose start is overwritten, an MP4 cut in half (its index is at the end) or an empty file can't open, and now says so in plain words ("It doesn't look like a film Tunnel can read. It may be damaged, still downloading, or another kind of file.") instead of "open(-1094995529)". A film macOS won't let Tunnel read says where to allow it; one that's gone says so. Nothing hung or closed.
- [x] **Odd files in a watched folder** (`TUNNEL_SELFTEST=library TUNNEL_PROBE=odd-files`): a pipe named like a film made the scan wait forever, and the library stopped answering until Tunnel quit. Found by the new probe and fixed: the scanner takes only files and links to files, and the player turns away anything else instead of waiting on it. Now the folder is taken in a fifth of a second: films with a very long name, an emoji and right-to-left name, and a link to a film play; an empty file, text and a picture wait as "can't be read yet" (by design, so a film still copying plays once whole); a folder, a pipe, looping links and hidden files are left out.

## Security and privacy

- [x] **Every way Tunnel reaches the internet**: TMDB, then TVmaze and AniList as backups, only once the viewer switches lookups on (D30, D43); Sparkle, only when asked or allowed (D46); links open in the browser only when clicked. FFmpeg is built without any network code, with only the file reader and five container readers, so a film can't make Tunnel reach anywhere.
- [x] **NFO files** are read as plain XML (no outside entities, at most 2 MB); artwork comes only from beside the film, never from a web address in a file.
- [x] **The library's database** takes every value as a bound parameter, never pasted into its commands.
- [x] **Pictures** now come only from TMDB's, TVmaze's and AniList's own picture servers, over HTTPS, at most 25 MB; an address anywhere else is refused before anything is asked, and so is a reply that went elsewhere (a check proves it).
- [x] **The TMDB key** ships readable inside the app, as most open-source players' do. It's a read-only key for public film details: anyone copying it learns nothing about viewers and can do them no harm. The risk is TMDB blocking it if someone abuses it; then posters stop until an update brings a new key, which in-app updates make quick. Kept as it is (D30).
- [x] **Hardened runtime on.** Nothing can be slipped into Tunnel through DYLD settings (checked: they're ignored now), no other app can read its memory, and its code can't be rewritten while it runs. Ad hoc signing gives Tunnel and Sparkle no shared Team ID, so the runtime's library check alone is set aside (`app/Tunnel.entitlements`); without that, Sparkle can't load.
- [x] **Test switches** inside the release app are kept on purpose: the shipped build is byte for byte the tested one. Each was checked: all but two act only with `TUNNEL_SELFTEST`, and those two only mute the sound or write a log where told. The one that mattered, a test's own list of updates, now needs `TUNNEL_SELFTEST` too, and updates still install only with Tunnel's signature.
- [x] **Known flaws in what Tunnel ships** (17 Dec): FFmpeg 9.1 is the newest release (20 Nov); its 2026 flaws are in parts Tunnel's build leaves out (the PGS one, CVE-2026-66041, is in a video filter; Tunnel builds no filters, no network, no muxers). libass 0.17.5 is the release that fixed both 2026 flaws (CVE-2026-61626, -61627). FreeType 2.15.0 (12 Oct) carries the fixes for CVE-2026-95512 and -50811. HarfBuzz 15.2.0 is past the 2026 null-pointer fix; its other 2026 flaw is in the experimental WebAssembly shaper, which isn't built. FriBidi 1.0.18: none known. Sparkle 2.11.0 is past every 2026 advisory (the last, GHSA-vp6v-v542-fff3, was fixed in 2.9.5), and Tunnel publishes no delta updates, where most of them were. The engine's own Rust crates that ship are few (the Dolby Vision parser and its helpers) and pure Rust, behind the new guard. Look again before each release.

## The whole suite, before Beta 8 (17 Dec)

- [x] Every self-test on the Beta 8 build, launched behind other apps: player 48, library 35, clicks and hover, loading 3, episodes 17, the Audio and Subtitles panel 8, a jump into a subtitle line 3 + 3 (plain and styled), subtitle files and Sync to the Speech 8, Make Subtitles 4, translating 9, finding intros and credits 7, and the nine sound formats. All passed.
- [x] Looked at like a viewer, in a test copy behind other apps: Start Over beside every Resume, ticks on posters, episodes and a film's page, progress and time left, "Ends at" in the player. Found and fixed: in a window that isn't in front, macOS greyed the warm tint of Play, Resume and the watched tick (dark words on grey glass); the tint is now painted in there.

## The whole suite, on 1.0 (18 Dec)

- [x] On the very build in 1.0's disk image: player 48, library 35, loading 3, episodes 17, the Audio and Subtitles panel 8, a jump into a subtitle line 3 + 3, subtitle files and Sync to the Speech 8, Make Subtitles 4, translating 9, intros and credits 7, odd files 2, damaged films 3 + 3 (and the plain message for an empty one), the nine sound formats, and every engine test.
- [x] The volume level's two hover checks failed, then failed again on the released Beta 8, which had passed them hours before: the Mac's screen had locked, and a locked screen counts every window as hidden, so nothing hovers (clicks still arrive). Not a fault in Tunnel; the probe now notices a locked screen and says the hover checks couldn't run, and waits for what it checks instead of fixed times.

## Long runs

- [x] **A long run** (`TUNNEL_PROBE=long-run` on a two-hour 1080p film with FLAC sound, decoded by Tunnel's own path): 30 minutes, then stopped as enough (the owner's call). The film stayed exactly in step with the clock (the same 0.4 s offset at minute 1 and minute 30: no drift, no stall), 43,304 frames and 84,557 pieces of sound queued with no break, memory flat (36 to 37 MB), and neither renderer failed. Sound can't drift by design either: Tunnel counts samples for a seamless clock and goes back to the file's own time whenever the two differ by more than 15 ms (#9).
- [ ] Sleep and wake mid-film, displays and headphones changing: need real hardware, so they're in the owner's tasks.

## Accessibility

- [x] **Every control has a spoken name** (read through the code): the player's buttons and its volume level, the timeline (adjustable with VoiceOver's own gestures), the library's buttons, and since Beta 8 its cards say how far along a film is, or that it's watched or the next episode. One was missing: each folder's "…" button in Settings, which VoiceOver would have read as "ellipsis circle"; it's "Actions for <folder>" now. Nothing clickable is a bare tap area.
- [x] **Reduce Motion**: the library already held still; the player's slides and zooms (the Carrying on note, Skip Intro and Up Next, notices, the volume level, the picture over the timeline, the skip pulse) are plain fades now when it's on. Apple's symbol effects follow the setting by themselves.
- [ ] VoiceOver and keyboard-only, tried by hand (needs the screen, and someone to listen).

## A viewer's whole path

- [x] **An update**: on 18 Dec the owner's own copy found 1.0 from Check for Updates, installed it and reopened as 1.0 (D52).
- [ ] Download, install, first open, adding folders, posters, playing, every control, settings.

## Open issues and code health

- [x] **#4 fixed**: a jump into the middle of a subtitle line now shows that line. A second reader for the subtitle track alone reads the 10 seconds before the jump off to the side and hands those lines over (lines handed over twice are kept once); checked on a plain and a styled film.
- [x] **#3 fixed**: Chinese or Japanese characters in a line styled with a Latin font (a sign in Avenir Next reading 出口) are drawn, not boxes. macOS's suggestion for them is a font in a private system folder FreeType can't open; libass now falls back last to Arial Unicode, which every Mac has in the open. Western fonts a Mac lacks still fall back to Helvetica, Korean and Arabic to macOS's own choice. A test draws the sign and fails without the fix.
- [x] libass's message hook could close Tunnel if standard error were ever closed (Rust's `eprintln!` panics then, and a panic inside a C callback stops the app); it writes without panicking now.
- [x] **Logs**: Tunnel writes no system log (no os_log, Logger or NSLog); its lines go to its own output, which macOS discards for an app opened the usual way. So no titles or file paths reach diagnostics shared with Apple. The detailed trace is written only with `TUNNEL_TRACE`, where told.
- [x] **The other open issues, against the 1.0 bar** (anything a viewer would hit):
  - #5 (Dolby Vision profile 7 as two tracks plays as HDR10): plays correctly, rare files; 1.x.
  - #6 (after a headphone change, refill only the sound): plays correctly, with a short restart of the picture as well when the sound moves to new headphones; 1.x.
  - #7 (Sync to the Speech with ad breaks cut, big films on slow drives): an extra, works on ordinary films; 1.x.
  - #8 (drive bookmarks inside the App Store's sandbox): Tunnel isn't in the App Store; later.
  - #9 (sound and picture over two hours): the long-run check below.
  - #10 (the checks on GitHub): for developers, not viewers; 1.x.
- [x] **Compiler warnings**: three left in the app (two in the self-tests, one in the player, where a background search for the intro kept the player alive longer than meant); all fixed. Rust's own linter, Clippy, finds nothing in the engine. What remains in a build is the linker noting that two of FFmpeg's parts share file names, which touches only debug symbols.
