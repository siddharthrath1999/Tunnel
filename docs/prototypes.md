# Playback prototypes

Before any screens are designed, seven small prototypes prove the risky parts of playback (decision D18). Pass marks are targets from the research, not published benchmarks.

| # | Prototype | What it proves | Pass mark | Status |
| --- | --- | --- | --- | --- |
| 1 | Rust reads an MKV (10-bit HEVC HDR10 with E-AC-3) and feeds Apple's video and audio renderers under one synchronizer | The core architecture, sync and seeking | Sound and picture within about 40 ms over a two-hour run; seeks feel instant; Apple's metrics confirm power-efficient full-screen frames | Mostly passing (see below) |
| 2 | Dolby Vision profiles 5, 8.1, 8.4, and 7 converted to 8.1, on an XDR screen, an SDR monitor and an HDR10 monitor | The riskiest technical claim | Correct colours everywhere; Apple's Dolby mapping engaged where supported; the stats overlay says which mode is active | Mostly passing: profiles 5, 8.1 and 8.4, and 7 converted to 8.1, play as Dolby Vision on the SDR monitor, checked by eye; XDR and HDR10 screens to do (see below) |
| 3 | Styled subtitles over HDR10 and Dolby Vision video, in a window, full screen and picture in picture | Whether overlays break HDR, power saving or picture in picture | Subtitle white at normal brightness; captions in picture in picture for non-Dolby Vision files; power cost measured | Mostly passing: styled subtitles over HDR10, Dolby Vision and SDR in a window, full screen and picture in picture (captions burned in, except Dolby Vision); subtitle white measured at 204 nits in HDR10; power cost measured; an HDR-screen look to do (see below) |
| 4 | E-AC-3 Atmos through Apple's audio renderer; TrueHD and DTS decoded to 7.1; spatial audio on AirPods | Whether Tunnel can honestly claim Atmos | Spatial audio works on AirPods; channel layouts correct; any Atmos limit documented | Mostly passing: surround decoded and labelled with every channel in place (tested); real TrueHD Atmos, DTS-HD, DTS:X and Dolby Digital Plus Atmos files play; spatial audio on for multichannel; an AirPods listen to do (see below) |
| 5 | The same core loop on macOS 27's Receiver API | Where the Rust–Swift boundary must sit | Plays on macOS 27 with no deprecated calls | Passing: every test file plays on macOS 27 through the new receivers, with no deprecated calls and the same power use (see below) |
| 6 | The library on external drives: bookmarks, unplugging mid-scan and mid-playback, renaming a drive | The trust promise | Nothing is ever deleted; the app always names the drive to connect | Passing: 26 automated checks with disk-image drives (unplugged mid-scan and mid-film, renamed, files moved and deleted, two drives with one name); nothing deleted, the drive always named; one try with a real USB drive to do (see below) |
| 7 | Feature speed on an 8 GB M1: season intro matching, transcribing a two-hour film, auto-syncing a downloaded subtitle | Signature features run on the slowest supported Mac | Each finishes in minutes, not hours, while the Mac stays usable | Passing: on the 8 GB M1, a season's intros and credits in 9 s, a two-hour film's subtitles synced in 4 s plus half a second each, and the film transcribed in under 2 minutes, with no dropped frames while a film played; real shows and films to try (see below) |

## Prototype 9: AirPlay to a TV (31 December 2026)

Can Tunnel send a film to a TV, and how well does each kind of film do? (`prototypes/p9-airplay`, decision D128)

**What Apple allows.** On a Mac only `AVPlayer` plays on an AirPlay TV: `AVRoutePickerView` takes an `AVPlayer` and nothing else, and external playback is a property of that class. Tunnel shows films through `AVSampleBufferDisplayLayer`, so its own picture can only go as a mirrored screen, compressed again. The way round it is what the TV expects anyway: HTTP Live Streaming, which it fetches by itself from the Mac. Apple's rules for that allow H.264, HEVC, Dolby Vision and AV1, with AAC, Dolby Digital, Dolby Digital Plus, Apple Lossless and FLAC, and subtitles as WebVTT.

The prototype makes twelve seconds of a film into such a stream, copying what's allowed and converting the rest, serves it on this Mac alone and plays it in `AVPlayer`, without a sound or a window.

| Kind of film | Picture | Sound |
| --- | --- | --- |
| H.264 and HEVC, in any container | Untouched, HDR10 and HLG too | |
| Dolby Vision 5, 8.1 and 8.4 | Untouched; Apple's player sees it as Dolby Vision | |
| Dolby Vision 7 (Blu-ray) | Went as HDR10; Tunnel's engine can make it 8.1 | |
| AV1, VP9, VP8, MPEG-1, 2 and 4, DivX, Windows Media, Flash, ProRes, Motion JPEG, H.264 in 10 bits or 4:4:4 | Converted by the Mac's own encoder; halves of TV pictures joined first | |
| AAC (up to 7.1), Dolby Digital, Dolby Digital Plus | | Untouched |
| DTS, TrueHD, FLAC, PCM, Opus in surround | | Dolby Digital Plus 5.1, or Apple Lossless without loss |
| MP3, Windows Media, stereo PCM and the like | | AAC |

| Measured on the M1, films on the T7 | |
| --- | --- |
| Real films, from the thirtieth minute | 17 of 17 play; 17 pictures and 16 sounds untouched |
| Time to make twelve seconds without converting | 0.1 to 0.5 s; 2.3 s for a 4K film just opened |
| The same, converting 1080p; 4K AV1 with HDR10 | About 2 s; 6.2 s |
| The first picture, once made | Within half a second |
| Where a stream begins after a jump | On the right picture, in all three films compared |

**Worth knowing.**
- A picture that's copied can only begin at a whole one, so after a jump the stream starts up to a few seconds early. ffmpeg steps back a little further by itself: ask for a point 0.2 s later.
- Surround sound as FLAC in fragments of MP4 didn't start in `AVPlayer`, the way ffmpeg writes it; Apple Lossless did. ffmpeg folded 7.1 to 6.1 for it.
- H.264 in an AVI has no display times: they have to be worked out, as Tunnel's engine does already.
- The TV fetches from the Mac, so the Mac's firewall, if it's on, asks whether the program may take connections. Every address here begins with a long random word, so nothing else in the house can guess it.
- Subtitles kept as pictures can't go as they are: they'd have to be drawn into the film, which means converting it. Styled text loses its style.

**Not tried:** a real TV or Apple TV, from start to end; TVs by other makers, which take less than an Apple TV; Dolby Atmos inside Dolby Digital Plus, which goes over untouched but wasn't listened to.

```bash
swift build -c release --package-path prototypes/p9-airplay
prototypes/p9-airplay/.build/release/P9AirPlay --check build/airplay testdata/smooth/*.mkv   # P9_FROM=1800 begins there
scripts/make-airplay-trial.sh   # build/AirPlay Trial.app, for a real TV
```

Test media is generated by `scripts/make-test-clips.sh` into `testdata/` (never committed).

## Prototype 1 results (12 December 2026)

Measured on an M1 Mac with 8 GB, macOS 27.2.1, and a 1080p SDR monitor. The code is in `crates/` (Rust) and `prototypes/p1-player/` (Swift).

| Check | Result |
| --- | --- |
| 4K HDR10 10-bit HEVC with 5.1 E-AC-3, in MKV | Plays. Both Apple renderers accept the compressed packets as they are; the displayed frame is decoded by Apple (3840×2160) |
| 1080p SDR H.264 with stereo AAC, in MP4 | Plays |
| Dropped frames | 0–1 per run of 263–494 frames |
| Seek 20 s ahead | 130–170 ms on the engine side; the clock restarts at the target |
| Power-saving display path | SDR: 182 of 268 frames in a window, 380 of 488 in full screen. HDR10 on this SDR monitor: 0, most likely because Apple must tone-map HDR for an SDR screen; recheck on an HDR display |
| Sound and picture within 40 ms over two hours | Not measured yet: needs a long run and an external check (the test clips carry a flash and beep every 2 s for this) |

### Run it

```bash
scripts/build-ffmpeg.sh
scripts/make-test-clips.sh
cargo build --release -p tunnel-capi
swift build -c release --package-path prototypes/p1-player
prototypes/p1-player/.build/release/P1Player testdata/p1-hdr10-hevc-eac3-2160p24.mkv
```

Keys: space pauses, ←/→ seek 10 s, F toggles full screen. Add `--test` for the scripted check (muted, quits after 10 s), `--fullscreen` to include full screen, and `--snapshot <prefix>` to save the displayed frames as PNG.

## Prototype 2 so far (12 December 2026)

Synthetic clips from `scripts/make-dv-clips.sh` (profiles 8.1 and 8.4) and free sample files from `scripts/fetch-dv-samples.sh` (profiles 5 and 7). Same Mac and SDR monitor as prototype 1.

| Clip | Described to Apple as | What Apple attaches to each decoded frame | Picture mode reported |
| --- | --- | --- | --- |
| HDR10 reference | `hvc1` | Colour tags only | HDR10 |
| Dolby Vision 8.1, MKV and MP4 | `hvc1` + `dvvC` (also tried `dvh1` + `dvvC`) | Colour tags, the Dolby Vision RPU (163 bytes) and compatibility ID 1 | Dolby Vision active |
| Dolby Vision 8.1 with the record left out | `hvc1` | Colour tags only | HDR10 |
| Dolby Vision 8.4 (HLG base) | `hvc1` + `dvvC` (also tried `dvh1` + `dvvC`) | Colour tags and the Dolby Vision RPU (398 bytes) | Dolby Vision active |
| Profile 5, Jellyfin sample (1080p60, real encoder output) | `dvh1` + `dvcC` | The PQ transfer tag and the Dolby Vision RPU (200 bytes) | Dolby Vision active |
| Profile 5 with the record left out | `hvc1` | Default SDR tags; the picture, stored in Dolby's IPT colour format, would show in the wrong colours | SDR |
| Profile 7 FEL, single track (djnice, made with mkvmerge), as the file describes it | `hvc1` + `dvcC` (7.6) | Default SDR tags only: Apple ignores profile 7, and the container carries no colour tags | SDR |
| Profile 7, FFmpeg's samples (MKV and MP4, one 4K frame), as the files describe them | `hvc1` + `dvcC` (7.6) | Nothing: the decoder rejects the frame ("Cannot Decode"), even with the enhancement layer removed | No picture |
| Profile 7, all of the above, converted to 8.1 by the engine | `hvc1` + `dvvC` (8.1) | Colour tags (read from the video stream when the container has none), the Dolby Vision RPU (175–189 bytes) and compatibility ID 1 | Dolby Vision active |
| Profile 7 converted, with `--dv off` | `hvc1` | Colour tags | HDR10 |
| Profile 7, two tracks (FFmpeg sample) | The base-layer track alone, `hvc1` (not converted yet) | HDR10 colour tags | HDR10 |

**What this shows.** Given the configuration record, Apple's decoder recognises Dolby Vision 8.1 and 8.4 from both MKV and MP4 and passes the per-frame Dolby Vision metadata on with every frame; `hvc1` and `dvh1` both work for profile 8. The player reads that metadata back from the frame on screen to say which mode is active, which is what the stats overlay will show.

Profile 5 works natively too: with `dvh1` and the record, Apple decodes it and attaches the metadata. Without the record its picture would be wrong, because profile 5 is stored in Dolby's IPT colour format rather than ordinary video, so Tunnel must never drop Dolby Vision for a profile 5 file. Apple doesn't support profile 7 at all. Described as profile 7, the djnice files played only their base layer, and FFmpeg's samples didn't decode at all; why they fail isn't known, since removing the enhancement layer alone didn't help. So the engine now converts profile 7 to 8.1 as it reads the file: it drops the enhancement layer and rewrites each RPU for 8.1 (with the `dolby_vision` crate), and every single-track sample then reports Dolby Vision active. As expected, a full enhancement layer's extra precision is lost: djnice's 12-bit test text, which exists only in the enhancement layer, can't appear. The djnice files also exposed a separate gap, now fixed: their container has no colour tags, so Apple treated them as SDR. The engine now reads the tags from the video stream's own header (the HEVC SPS) when the container has none.

**Checked by eye (12 December).** The owner watched `p2-dv81-1080p24.mkv` twice side by side on the SDR monitor, with Dolby Vision on and off (`--side left|right`). The Dolby Vision window was clearly brighter, as its deliberately dim metadata predicts. So Apple applies Dolby Vision display mapping on an SDR screen too, not only on HDR ones.

**Still to do.**

- Profile 7 stored as two tracks (MP4) or two streams (a Blu-ray `.m2ts`) still plays only its HDR10 base layer: the converter has to fetch each frame's RPU from the second track.
- XDR and HDR10 screens: repeat the side-by-side check (with Dolby Vision on, the picture should again differ from `--dv off`) and check colours.

`make-dv-clips.sh` can't make profiles 5 and 7: dovi_tool writes profile 5 metadata, but the picture must be in Dolby's IPT colour format, and profile 7 needs an enhancement layer. Hence the downloaded samples. Credits: Jellyfin test videos by Gnattu (CC BY-SA 4.0); djnice, https://github.com/djnice/fel12bit (CC BY 4.0); FFmpeg's FATE samples.

```bash
scripts/make-dv-clips.sh                                                            # needs dovi_tool, see the script
scripts/fetch-dv-samples.sh                                                         # free profile 5 and 7 samples, about 119 MB
prototypes/p1-player/.build/release/P1Player "testdata/samples/jellyfin/Test Jellyfin 1080p DV P5.mp4"
prototypes/p1-player/.build/release/P1Player testdata/samples/djnice-fel12bit/set2/P7_FEL_12bit_gray2.mkv  # profile 7, converted
prototypes/p1-player/.build/release/P1Player testdata/p2-dv81-1080p24.mkv --side left &          # Dolby Vision on, left half
prototypes/p1-player/.build/release/P1Player testdata/p2-dv81-1080p24.mkv --dv off --side right   # same file, Dolby Vision ignored
```

## Prototype 3 so far (12 December 2026)

libass 0.17.5 with FreeType, HarfBuzz and FriBidi is built from source by `scripts/build-libass.sh` (no extra tools needed) and wrapped by the new `tunnel-subtitles` crate. The engine renders a subtitle track into one premultiplied image whenever it changes; the player shows it in its own layer above the video, sized to the video's rectangle on screen. Test clips come from `scripts/make-sub-clips.sh`: HDR10, Dolby Vision 8.1 and SDR video with a styled ASS track written for the test (a boxed note, a rotated and blurred sign, karaoke, fades, Japanese and Arabic lines), and SDR with an SRT track.

| Check | Result |
| --- | --- |
| ASS over HDR10, Dolby Vision 8.1 and SDR, in a window and full screen | Shown; Dolby Vision stays active underneath, because the frames are never touched |
| Styling | Fonts, outlines, shadows, the opaque box, rotation, blur, karaoke and fades all render as written |
| Japanese and Arabic dialogue | Shaped correctly (Hiragino and Geeza Pro found through Core Text); Arabic runs right to left |
| Chinese and Japanese characters inside a Latin font (the sign's 出口) | Boxes: Core Text suggests a reserved macOS 27 font (PingFang UI) that FreeType can't open |
| SRT | Shown in Tunnel's default style; italic, bold, underline and colour tags kept |
| Seeking | Lines reappear after a seek, except long ones that began before the seek's keyframe |

**Power cost** (`--measure 15`, 1080p SDR H.264, M1 on the 1080p SDR monitor; "power-saving path" is Apple's count of frames shown with optimised compositing):

| Full screen | Power-saving path | Player CPU |
| --- | --- | --- |
| No subtitles | 99% of frames | about 3% of one core |
| Plain SRT lines | 0% | about 4% |
| The busiest ASS track (karaoke and fades on screen throughout) | 0% | about 18% |

**What this shows.** The overlay design works over HDR10 and Dolby Vision without touching their frames. Its cost is real: while any subtitle is on screen in full screen, Apple stops using its power-saving display path, so the screen is composited every frame (in a window the counts swing with whatever else is on screen). The app's own CPU use is modest after two fixes made in this prototype: the engine skips libass entirely while the picture can't change, and the player checks at most once per video frame (the first version redrew 60 times a second and used about 40%). WindowServer's CPU didn't change measurably; GPU power can't be read without administrator tools. One test-clip lesson: ffmpeg had stored most subtitle packets about 10 seconds after their video, so they arrived late; the clip script now interleaves them properly (`-max_interleave_delta 0`), and real files muxed carelessly could have the same problem.

**Picture in picture** (`--test --pip`). Apple's API shows only the display layer, so the subtitle layer can't follow. While picture in picture is on, files that aren't Dolby Vision switch to a second path: VideoToolbox decodes the video in Tunnel, Core Image draws the captions into each frame at the video's own size, and the finished frames are enqueued instead of the compressed ones. Leaving picture in picture switches back. Each switch re-reads from the last keyframe.

| File | In picture in picture |
| --- | --- |
| SDR with the ASS track, and with the SRT track | Captions in every frame (77 of 77, 92 of 92); no dropped frames |
| HDR10 with the ASS track | Captions in every frame (89 of 89), decoded at 10 bits; subtitle white is PQ code 573 of 1023, about 204 nits |
| Dolby Vision 8.1 with the ASS track | No captions, as designed: the compressed frames keep their Dolby Vision metadata and it stays active |

**Subtitle white.** In HDR10 frames, Core Image puts sRGB white at about 203 nits, which is the reference white ITU-R BT.2408 recommends for graphics, far below the picture's highlights. The window's overlay is an sRGB layer, which macOS shows at the screen's normal white by design. Both still deserve a look on an HDR screen.

**Still to do.**

- Look at subtitle white over HDR on an HDR screen, in the window and in picture in picture.
- Chinese and Japanese characters inside Latin-font styles (above).
- Fonts carried inside the file (Matroska attachments) are passed to libass but not yet tested.
- Lines that began before a forward seek's keyframe.

```bash
scripts/build-libass.sh                                                            # libass, FreeType, HarfBuzz, FriBidi
scripts/make-sub-clips.sh                                                          # needs the prototype 1 and 2 clips
prototypes/p1-player/.build/release/P1Player testdata/p3-hdr10-ass.mkv             # --subs off|<stream> to choose
prototypes/p1-player/.build/release/P1Player testdata/p3-sdr-ass.mkv --measure 15 --fullscreen
prototypes/p1-player/.build/release/P1Player testdata/p3-hdr10-ass.mkv --test --pip            # P toggles it when playing normally
cargo run --release -p tunnel-capi --example subtitle_frames -- testdata/p3-hdr10-ass.mkv /tmp/subs 2.7 13   # subtitle frames as images
```

## Prototype 4 so far (12 December 2026)

FFmpeg now also decodes the audio Apple can't take from these containers: TrueHD (and MLP), DTS including DTS-HD, FLAC, Opus, Vorbis and PCM (`scripts/build-ffmpeg.sh`; still LGPL-only, no video decoders). The engine (`tunnel-media`'s `audio` module) turns each frame into interleaved 32-bit float with FFmpeg's channel positions, and the player labels the PCM for Apple with a Core Audio channel bitmap, which uses the same bits as FFmpeg. AAC, AC-3 and E-AC-3 still go compressed to Apple's renderer; from MP4, E-AC-3 brings its whole `dec3` box, which is where Dolby signals Atmos.

Test clips come from `scripts/make-audio-clips.sh`, made on the Mac with no downloads: in "voice" clips each speaker says its name in turn (macOS's built-in voice; the subwoofer plays a 60 Hz tone), and in "tones" clips every channel plays its own frequency at once. PCM, FLAC, Opus and AAC are 7.1; TrueHD, DTS, E-AC-3 and AC-3 are 5.1 (side), the most FFmpeg's encoders for those can make.

| Check | Result |
| --- | --- |
| Channel order, decoded formats (PCM, FLAC, Opus 7.1; TrueHD, DTS 5.1) | Every channel carries its own frequency, at the position FFmpeg reports (automated test, `tests/audio_clips.rs`) |
| Playback through Apple's renderer, all eight formats | Plays; renderer status "rendering" |
| Spatial audio | Apple's renderer allows it for multichannel sound (its default), so 5.1 and 7.1 should be spatialised on AirPods |
| Real samples (FFmpeg's test files, `scripts/fetch-audio-samples.sh`) | TrueHD with Atmos, DTS-HD Master Audio 7.1 (wide), DTS:X and 96 kHz DTS-HD all decode with their layouts (automated test) and play |
| Dolby Atmos in TrueHD | Detected, and played as its 7.1 bed, as on most players: only Dolby's own decoder renders the objects |
| DTS:X | Plays as its 7.1; FFmpeg doesn't decode the height channels or objects |
| Dolby Atmos in Dolby Digital Plus (FFmpeg's "7.1" file turned out to carry it) | Tunnel's FFmpeg has no E-AC-3 decoder and guessed 4.0, so a new header reader (`tunnel-media`'s `eac3` module) finds the true layout (7.1: an AC-3 5.1 core plus an E-AC-3 extension) and the Atmos flag, and builds a `dec3` box from them for Apple. Apple accepts it and plays it from MKV and MP4; whether it renders the objects needs AirPods and ears |

**Still to do.**

- Listen: the voice clips on AirPods (spatial audio) and on the Mac's speakers, to confirm each name comes from its direction.
- Whether Apple renders Atmos objects from Dolby Digital Plus: listen to `the_great_wall_7.1.mkv` on AirPods.
- ~~Batch TrueHD's 1/1200 s frames~~ Done: decoded sound now goes to Apple in buffers of about 21 ms, so TrueHD makes about 47 a second instead of 1,200.

```bash
scripts/build-ffmpeg.sh                                                            # now with the audio decoders
scripts/make-audio-clips.sh                                                        # voice and tone clips in eight formats
scripts/fetch-audio-samples.sh                                                     # FFmpeg's Atmos and 7.1 test files, about 7.4 MB
prototypes/p1-player/.build/release/P1Player testdata/p4-truehd-51-voice.mkv --sound
```

## Prototype 5 results (12 December 2026)

macOS 27 replaces the way players hand video and sound to Apple's renderers. Instead of answering "ready for more" callbacks, the player gets a receiver per renderer from the synchronizer and awaits each `enqueue`, which returns when the renderer wants more. The player now does this on macOS 27 (`Receivers.swift`: one Swift task per renderer) and keeps the old callbacks for macOS 26; `--legacy-feeding` forces the old way on macOS 27, for comparison.

| Check | Result |
| --- | --- |
| Every test file on the new path: 4K HDR10 with Dolby Digital Plus, SDR H.264 with AAC, Dolby Vision 5, 8.1 and 7 (converted), styled subtitles, picture in picture with captions burned in, decoded TrueHD, Dolby Digital Plus Atmos | Plays, renderers "rendering", no problems reported; seeking works |
| Deprecated calls on macOS 27 | None on the path macOS 27 runs. A build aimed at macOS 27 alone flags 15 old calls, all in the macOS 26 branch |
| Power | Unchanged: 4K HDR10 with sound, full screen, about 3% of one core and no dropped frames on both paths; SDR full screen still 99% power-efficient frames |
| Where the Rust–Swift boundary sits | The receivers exist only in Swift (async functions and Swift-only types such as `CMReadySampleBuffer`), so feeding Apple must be Swift. The Rust engine keeps reading, parsing and decoding behind its C interface, as the architecture planned |
| Something new | Apple now says when audio already queued should be redone, for example after a change of headphones; the player starts again from the current time |

**For the app.** After such a change, refill only the audio instead of both streams, and remove the receivers when a file closes.

```bash
prototypes/p1-player/.build/release/P1Player testdata/p1-hdr10-hevc-eac3-2160p24.mkv --test                    # macOS 27 receivers
prototypes/p1-player/.build/release/P1Player testdata/p1-hdr10-hevc-eac3-2160p24.mkv --test --legacy-feeding   # the macOS 26 way
```

## Prototype 6 results (12 December 2026)

A small library (`prototypes/p6-library`) and the test player were put through what external drives do to a collection. The drives are disk images, so the test needs no hardware: `P6Library test` makes four (APFS, exFAT, FAT32, and a second drive with the same name as the first), and "unplugging" is a forced detach, which is what a pulled cable looks like to an app. 26 checks, all passing:

| What happened | What Tunnel did |
| --- | --- |
| A drive is unplugged mid-scan | The scan stops and says why; nothing is removed or marked missing |
| The whole library is refreshed while a drive is away | That drive is left alone: "'Tunnel A' isn't connected, so its 5 items stay as they are" |
| A drive is renamed while away | Recognised by its ID, which survived renaming and re-plugging on every format tested; the new name is shown and the old one remembered |
| A film is moved to another folder (APFS) | Found again; its resume point kept |
| An episode is renamed and moved (exFAT) | Found again by its content, because bookmarks can't follow files on exFAT or FAT32; its resume point kept |
| A file is deleted (FAT32) | Kept, marked missing: "'Holiday' isn't on 'TUNNELC' any more. It was at Home/Holiday.mkv." |
| Two drives with the same name are both away | The messages tell them apart: "Connect 'Films 2026' (APFS, 209.7 MB, last connected 12 Dec 2026 at 6:32 PM, formerly 'Tunnel A') to play 'Film One'." |
| A drive is renamed while the library runs | Noticed at once |
| A drive is pulled out mid-film | The engine reports a read error within 0.25 s, no hang. The player pauses with "drive 'Tunnel B2' was disconnected at 0:04.3; connect 'Tunnel B2' to keep watching", and carries on from that moment when the drive is back |
| A drive is ejected normally mid-film | The player lets go of the file first, so the eject works (without that, macOS refuses: "Resource busy"), and carries on when the drive is back |
| Every step | The item count never went down. The library has no code that deletes: "remove from library" only hides, undoably |

**Found along the way.**

- When a read was cut short, the engine could hand over half a frame before the error. It now reports the read error instead, and the player no longer mistakes it for the end of the film.
- Google Drive for desktop backs up this disk, and its uploader kept changing the library's database file underneath SQLite, which then refused to write ("disk I/O error"). The library now reopens the database and tries again. The app's database belongs in Application Support, which such tools don't usually back up; the throwaway test database goes in the Mac's temporary folder.

**Still to do.**

- One try with a real USB drive: add a folder on it with `P6Library add`, pull it out, then `list` and `where`.
- A sandboxed app needs security-scoped bookmarks. They worked here, outside the sandbox; the app must check them inside it.

```bash
swift build -c release --package-path prototypes/p6-library
prototypes/p6-library/.build/release/P6Library test                                  # about two minutes; makes and detaches disk images
prototypes/p6-library/.build/release/P6Library add "/Volumes/<your drive>/Movies"    # then unplug it and try list and where <file name>
```

## Prototype 7 results (12 December 2026)

The three signature features were built as engine code and timed on the 8 GB M1. The engine code is `tunnel-analysis`, written for Tunnel from published methods: an audio fingerprint, a season matcher, a speech finder and a subtitle aligner. The test tool, `prototypes/p7-features`, decodes sound through Apple (AAC, AC-3, E-AC-3) or the engine (the rest), and runs Apple's on-device speech engine.

The test media is made on the Mac with no downloads (`P7Features make-clips`, about 4 minutes, 613 MB):

- six 22-minute episodes, with a shared 60-second theme in a different place in each (none in one "special"), dialogue over the end of one theme, and a shared end song;
- a two-hour "film" of dialogue with music between scenes, its true subtitles, and two badly timed "downloads".

Each feature ran while the test player played a 1080p film:

| Feature | Result | Time | The Mac |
| --- | --- | --- | --- |
| Skip Intro and Up Next, six episodes | Every intro found within 0.2 s; where dialogue runs over the theme, the intro ends 3.4 s early, just after the talking starts; the special correctly has none; every end song found within 0.3 s | 9 s for the season | No dropped frames; 35 MB |
| Automatic sync, a two-hour film | A subtitle 2.4 s early, and one timed for a 25 fps release that drifted up to nearly 5 minutes, both end within 0.02 s of the truth; the frame-rate change is found by itself | 4 s to listen to the whole soundtrack once, then half a second per subtitle | No dropped frames; 55 MB |
| Generated subtitles, a two-hour film | 11,838 words with a 7.7% word error rate against the script (the synthetic voices are partly to blame) | 96 s on its own, 118 s while the film played (61–75 times real time) | No dropped frames; the work happens in Apple's speech service, and the tool itself needs 9 MB |

**Worth knowing.**

- For real films, reading the file is the slow part. The soundtrack is woven through the picture, so syncing or transcribing reads the whole file, at the drive's speed. This Mac's T7 reads at 38 MB/s because it is connected at USB 2 speed; there a 10 GB film takes about 4½ minutes to read, and a fast drive needs seconds. Skip Intro reads only the first quarter and the last fifth of each episode.
- Apple's speech engine supports 45 languages on macOS 27.2, Japanese, Korean and Chinese included; the research found about 10 in mid-2025. English needed no download.
- The test media is synthetic. How well intro matching and transcription work on real shows and films needs your own files.

**For the app.** Sync from samples of a big film instead of all of it; a split-aware step for subtitles cut around ad breaks; fingerprints kept per episode, so a new episode only compares itself.

```bash
swift build -c release --package-path prototypes/p7-features
prototypes/p7-features/.build/release/P7Features make-clips   # about 4 minutes; Homebrew FFmpeg, as a tool
prototypes/p7-features/.build/release/P7Features bench        # about 3 minutes; opens the test player alongside
```

## Prototype 8 so far (30 December 2026)

Dialogue Boost and Night Mode on decoded sound, a block at a time (`prototypes/p8-sound`), with samples for the owner to hear before either goes into the app.

- **Dialogue Boost** finds the voices with Apple's voice separator (`AUSoundIsolation`, part of macOS): in the centre speaker's sound in 5.1 and 7.1, and in the middle of stereo. It holds the rest back only while somebody speaks, and only as far as the voices need: up to 9 dB on Medium, 15 dB on High.
- **Night Mode** learns how loud a film usually is, brings quiet talk up and loud moments down, and takes back the deepest bass.
- Every channel stays where it was. The sound comes out 104 ms later with the boost, 12 ms with Night Mode alone: always the same, so the app can line it up.

| Measured on the M1 | Off | Medium | High |
| --- | --- | --- | --- |
| Words the Mac's own speech recognition made out: 14 noisy scenes of a 5.1 film, 516 words | 69% | 77% | 79% |
| The same scenes mixed down to stereo first | 69% | 73% | 72% |
| 14 scenes of a 5.1 film whose talk is clear already, 401 words | 92% | 93% | 93% |

In a scene that goes from hushed talk to shouting, Night Mode makes the gap 11 dB instead of 24. Both together take about 3% of one core.

**Worth knowing.** Speech recognition stands in for ears here. The owner listened to the samples the same day and chose both; they're in the player since 31 December, with the same numbers (decision D120). In stereo the gain is small. Holding the sides back whole, and what the separator leaves in the middle only half as far, is what kept High from doing harm there.

```bash
swiftc -O -o build/sound/shape prototypes/p8-sound/*.swift
build/sound/shape in.f32 6 60F medium 1 out.f32   # raw 48 kHz floats; channels, their mask, the boost, Night Mode
```
