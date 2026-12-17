# The check for 1.0

The full check before Tunnel leaves beta (D49): what's been looked at, what was found, and what was done. Fixed before 1.0: anything a viewer would hit. Smaller finds go to [GitHub Issues](https://github.com/siddharthrath1999/Tunnel/issues) for 1.x.

## Damaged and unusual files

- [x] **The engine's file-reading code**, read line by line where it slices or indexes what a file says (E-AC-3 and AC-3 headers, HEVC units, Dolby Vision, SRT tags, subtitle files, the C entry points): every spot checks its bounds first.
- [x] **A guard on every way in.** Rust stops the whole app when an engine error reaches the app, so one unexpected error anywhere in the engine would close Tunnel. All 43 entry points now turn such an error into an ordinary "can't play this" error (a test proves it).
- [x] **6,000 damaged copies** of 20 test films and subtitle files (bytes flipped, stretches overwritten, zeroed, repeated or cut out, files cut short), read through everything the app uses: opening, every packet, seeking, sound decoding, Dolby Vision, subtitles and Sync to the Speech's lines. None crashed or stopped the engine (`cargo test --release -p tunnel-capi --test damaged_files`; `TUNNEL_DAMAGE_ROUNDS` for more).
- [ ] Damaged films in the app itself: play as far as they can, end cleanly when cut short, never hang.
- [ ] Odd files in a watched folder: empty, not really a film, endless (a pipe), links that loop, very long or unusual names.

## Security and privacy

- [x] **Every way Tunnel reaches the internet**: TMDB, then TVmaze and AniList as backups, only once the viewer switches lookups on (D30, D43); Sparkle, only when asked or allowed (D46); links open in the browser only when clicked. FFmpeg is built without any network code, with only the file reader and five container readers, so a film can't make Tunnel reach anywhere.
- [x] **NFO files** are read as plain XML (no outside entities, at most 2 MB); artwork comes only from beside the film, never from a web address in a file.
- [x] **The library's database** takes every value as a bound parameter, never pasted into its commands.
- [ ] Pictures from TVmaze and AniList: limit them to those services' picture servers and to a sensible size.
- [ ] The TMDB key ships readable inside the app; decide what to do.
- [ ] Turn on macOS's hardened runtime (stops other software slipping code into Tunnel).
- [ ] The test switches inside the release app: kept on purpose (the shipped build is the tested build), but each checked to be harmless.
- [ ] Known flaws in FFmpeg, libass, FreeType, HarfBuzz, FriBidi, Sparkle and the Rust crates.

## Long runs

- [ ] Sound and picture in step over two hours (#9); all-night playback (memory, heat); sleep and wake mid-film; screens and headphones changing (#6).

## Accessibility

- [ ] VoiceOver through the library, the player and Settings; keyboard only; Reduce Motion; larger text.

## A viewer's whole path

- [ ] Download, install, first open, adding folders, posters, playing, every control, settings, an update.

## Open issues and code health

- [ ] Issues #3 to #10: fix or move to 1.x.
- [ ] Compiler warnings in the app, the self-tests and the engine.
