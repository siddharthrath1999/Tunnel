# Architecture

Status: draft, written for prototype 1 (December 2026). Background: [research report](research/2026-12-design-and-engine-research.md), sections B1–B3.

## The shape

```
┌──────────────────────────────────────────────────────┐
│ Tunnel.app — Swift, SwiftUI + AppKit                 │
│   Library · Player UI · Settings                     │
├──────────────────────────────────────────────────────┤
│ Render layer — Swift, deliberately thin              │
│   AVSampleBufferDisplayLayer / VideoRenderer         │
│   AVSampleBufferAudioRenderer                        │
│   AVSampleBufferRenderSynchronizer  (the clock)      │
│   Picture in Picture · Now Playing · subtitle layer  │
├──────────────────── C ABI (tunnel.h) ────────────────┤
│ Engine — Rust, platform-neutral                      │
│   tunnel-media   open files (FFmpeg): streams,       │
│                  packets, HDR and Dolby Vision data  │
│   tunnel-capi    the C interface the app calls       │
│   later: session/buffer policy, subtitles (libass),  │
│          library (SQLite), intro and credit finding  │
├──────────────────────────────────────────────────────┤
│ FFmpeg 9.1 — LGPL-only build in third_party/         │
└──────────────────────────────────────────────────────┘
```

## The app (phase 1)

The app lives in `app/` as one Swift program, built into `build/Tunnel.app` by `scripts/build-app.sh`.

- **`Playback/`** is the render layer the prototypes proved: the session (engine packets into Apple's renderers under one synchronizer, macOS 27 receivers or macOS 26 callbacks), formats, drives, picture in picture and caption burn-in. The app adds track choice, starting from any moment, and seeks that collapse into the newest when pressed quickly.
- **Sound runs on Tunnel's own exact clock.** Apple's audio renderer plays each sample buffer exactly at its timestamp, and containers round their times (Matroska to the millisecond). Stamping every packet with the file's time leaves a sliver of silence or a cut between almost every pair, heard as buzzing and crackle (an AAC packet is 21.33 ms). So the session counts time in samples, for compressed sound and the engine's decoded PCM alike, and follows the file again only when it moves more than 15 ms away (a seek or a real gap). AAC's setup bytes are read to describe high-efficiency AAC truthfully; MP3 and MP2 go to Apple; Apple Lossless is decoded by the engine. A film whose sound can't play says so.
- **`Player/`** is the player window (decision D26). The video view hosts Apple's display layer, with subtitles in their own layer above it that lifts clear of the controls while they show. Click the picture to pause, double-click for full screen, drag to move the window; the first click on the picture of a window in the background only brings it forward, while the controls act on a first click. Nothing sits at the top: the window's buttons fade with the controls, and macOS's frosted titlebar strip is hidden. macOS adds that strip about a tenth of a second after the window opens, after the window has become key, and may add it again, so every window update checks for it (`windowDidUpdate`). On movement, one floating bar of Liquid Glass appears with the title above it: morphing icons, a timeline with a preview picture, a volume level that pops up above the speaker without moving anything, a pulse for skips and volume keys, "Carrying on from…" with Start over, a pause screen after 6 seconds paused, and an end screen. When the picture takes more than half a second to arrive (opening, or a seek on a slow drive), Tunnel's mark appears in the middle with its light breathing; quicker waits show nothing. Skip Intro and Up Next (decision D20) share one fixed spot, above the bar where it ends, and that spot keeps its clicks while the controls are hidden. The recap, intro and credits come first from the file's chapter names (`Player/Episodes.swift`; the engine reads chapters with `tn_demuxer_chapter`). When the chapters don't say, Tunnel listens (`Player/IntroFinder.swift`, prototype 7's matcher): it fingerprints the first quarter and the last fifth of the episode and of up to four neighbours from its season (`Playback/AudioSampler.swift` reads the sound), and the stretches they share are the intro and the credits. It runs in the background with its disk reads throttled so playback's come first, and keeps each episode's fingerprints and result in the caches folder, so the next episode of a season reads only itself and reopening one is instant. Community databases are the layer still to come. The timeline shows them as lighter stretches. Up Next appears at the credits (or ten seconds from the end when the file doesn't say), counts down ten seconds while the episode plays, then plays the next episode from the same folder in the same window, keeping full screen and the sound as it was; Watch credits lets the episode play to its very end. Return presses whichever of the two is showing.
- **Clicks and the pointer.** One SwiftUI overlay draws everything over the picture. While the controls show, the strip along the bottom of the window (190 points, taller while "Carrying on from…" or the volume level is up) belongs to them by plain geometry: the overlay takes every click in it, and the picture refuses any click there however it arrives, so only a click on the picture itself pauses the film. (An earlier version had SwiftUI report where its controls were, measured from below the 32-point title bar, so its click areas sat 32 points too high: clicks on the lower half of the bar and its buttons went to the picture and paused the film, and hover flickered there.) A button's click area keeps its full size while its icon shrinks under a press, so a click near the rim isn't lost. Whether the controls show is decided from the pointer's real position on every movement: over the window shows them, over the strip keeps them up, and only a pointer really outside the window counts as leaving. The buttons' help labels stay: without them SwiftUI's hover effects in this overlay received no pointer moves.
- **The recording** (`TUNNEL_TRACE=<file>`, off by default, nothing leaves the Mac) logs every click (where it landed, which view took it, whether it paused or played the film), every play and pause with its source, the controls showing and hiding and why, and the window's state. It also logs skips and the audio and subtitles menu opening and closing. It found the misplaced click areas from a viewer's own session, when simulated clicks all landed above them.
- **A seek doesn't count as a pause.** The session stops its clock for a moment while it repositions; while it does, it reports whether the film was playing before, so the play button doesn't flicker on every skip.
- **Preview pictures** come from a second reader on the file (`Thumbnails`), so playback never waits: it seeks, decodes the nearest keyframe with VideoToolbox, tone-maps HDR to standard range with Core Image, and keeps one picture per 4 seconds. Dolby Vision 5 has no standard picture underneath, so it shows the time alone. The reader lets go of the file when its drive is ejected.
- **Tunnel remembers** (`ViewerMemory`, in the app's preferences): where each film stopped (by name and size, so a renamed drive keeps it), the volume, the viewer's subtitle habit and the look. Subtitles start with forced lines, then the viewer's habit, then the file's own choice, then the viewer's language when the sound is in another; otherwise off. The film in the front window is in Now Playing, and the keyboard's media keys and headphone buttons control it.
- **Switching tracks** opens the file again at the same moment, simple and reliable for now.
- **`App/`** holds the menus, opening films (Finder, File > Open, or dropping on the welcome window) and the welcome window with Continue watching, where Tunnel's mark (decision D29) draws itself. The app icon is an Icon Composer file (`app/Resources/AppIcon.icon`) that the build compiles; the mark's lines come from `design/round-2/source`.
- **The self-test** drives the player as a viewer would, silently and with its own preferences, and needs no screen recording. `TUNNEL_SELFTEST=1` checks clicks (every point of the controls' strip, a real click on an empty part of the bar, and the first click on a background window), the top's frosted strip staying hidden, seeking, quick skips, pausing, media keys, full screen, tracks, resuming and the controls fading; `sound` checks every piece of sound starts where the last ended (with `TUNNEL_TEST_VOLUME0=1` it plays at volume zero, since a muted renderer skips sound); `qa` measures; checks clicks and hover (`TUNNEL_PROBE=clicks`: the strip point by point, then clicks like a person's on the bar's empty parts and edges and at the edges and middles of the skip and subtitles buttons, where only the play button may pause the film, then the volume level opening, staying open and closing, then a first click on the picture while another window has the focus (it only brings the player forward) and a second one (it pauses); the events go through the app's own queue with the pointer arriving first, because events handed straight to the window miss hover and lose some presses); dumps the titlebar's views (`TUNNEL_PROBE=titlebar`); checks listening (`TUNNEL_PROBE=matching`, on prototype 7's season linked as `testdata/season`: the intro and credits found within 0.3 s while the episode plays seamlessly, reopening instant, a new episode matched from kept fingerprints in under two seconds, and no intro in the special); checks Skip Intro and Up Next (`TUNNEL_PROBE=episodes`, on the episodes `scripts/make-episode-clips.sh` makes: the chapters, real clicks on Skip Intro with the controls up and hidden, Up Next, Watch credits, and the countdown playing the next episode in the same window); checks the loading light (`TUNNEL_PROBE=loading`: with the picture taken away while paused, it comes on after half a second, not before, and a seek puts it out); saves preview pictures (`TUNNEL_THUMBS_DIR`), or draws every state over a film still (`TUNNEL_SNAPSHOT_DIR`), with a drawn stand-in for Liquid Glass. `TUNNEL_START_MUTED=1` opens films muted, for checking the player on screen. `scripts/make-sound-format-clips.sh` makes the extra sound test films.

## Why this split

- **Apple presents, Tunnel reads.** Apple's sample-buffer pipeline does hardware decoding, HDR and Dolby Vision mapping, audio/video sync, picture in picture and power-efficient full screen. It is the only public route to native Dolby Vision and picture in picture. Tunnel's job is to read every file people own and hand Apple correctly described packets.
- **Renderer calls live in Swift.** macOS 27 deprecated the classic enqueue API in favour of a Swift-concurrency Receiver API. Keeping renderer calls in a thin Swift layer means one place to support both generations. Prototype 5 confirmed it: the receivers are Swift-only (async functions and Swift-only types), so the feeding loop has to be Swift.
- **The engine stays portable.** Plain Rust with a C interface, so iPad, iPhone, Apple TV and Vision Pro versions can reuse it.
- **Video crosses the boundary once.** Packets are copied once into a `CMBlockBuffer`; no per-frame calls into UI code.

## Data flow: compressed passthrough (prototype 1)

1. The engine opens the file and reports each stream: codec, time base, codec configuration (for example `hvcC`), colour tags, mastering display and content light level, and Dolby Vision configuration. Colour tags come from the container, or from the video stream's own header (the HEVC SPS) when the container has none; without them Apple treats HDR video as SDR.
2. The render layer builds a `CMFormatDescription` per stream.
   - Video: codec type (`hvc1`, `avc1`, `av01`), the configuration record as a sample-description extension atom, colour extensions (primaries, transfer function, matrix) and HDR extensions (mastering display colour volume, content light level).
   - Dolby Vision: the engine also serialises the container's Dolby Vision configuration as a 24-byte `dvcC`/`dvvC` record, added as a second atom. Profile 5 uses the `dvh1` codec type; profiles 8.x work as `hvc1` or `dvh1` (prototype 2). Apple then attaches the per-frame Dolby Vision metadata to each decoded frame, which is how the player tells that Dolby Vision is active. Apple doesn't support profile 7 (some files play only their base layer, others don't decode at all), so the engine converts it to 8.1 as it reads: it drops the enhancement layer and rewrites each RPU with the `dolby_vision` crate. Profile 7 stored as two tracks isn't converted yet.
   - Audio: compressed AAC, AC-3 and E-AC-3 go to Apple's renderer with their channel layout. For E-AC-3 the engine reads the frame headers (its FFmpeg has no E-AC-3 decoder to ask), finds the true layout and the Atmos flag, and gives Apple a `dec3` box built from them as magic cookie. Everything Apple can't take from these containers (TrueHD, DTS, FLAC, Opus, Vorbis, PCM) is decoded by FFmpeg to interleaved 32-bit float, gathered into buffers of about 21 ms, and labelled with a Core Audio channel bitmap, which matches FFmpeg's channel bits, so spatial audio places each channel correctly (prototype 4). Atmos in TrueHD plays as its 7.1 bed.
3. The engine hands over packets with presentation and decode times, duration and a keyframe flag. The render layer wraps each in a `CMSampleBuffer` and hands it to its renderer: on macOS 27 through the synchronizer's receivers, awaiting each enqueue; on macOS 26 when the renderer's callback asks for more data.
4. The synchronizer is the master clock; the audio renderer drives its timebase.

Fallback path (later): the engine decodes with FFmpeg and hands over `CVPixelBuffer`s in the renderer's recommended format.

## Seeking

Pause the synchronizer, flush both renderers (through their receivers on macOS 27), seek the file to the keyframe at or before the target, enqueue from there with frames before the target marked "do not display", then restart the synchronizer at the target time.

## Threads

Each playback session has one serial queue in the render layer that pulls packets from the engine. On macOS 27 one Swift task per renderer asks that queue for its next sample and awaits the receiver's enqueue, which returns when the renderer wants more; on macOS 26 the renderers' callbacks run on the queue. Packets for a renderer that is full wait in a small per-stream queue; reading pauses when any queue is full. Each seek starts a new run, so samples read before it are never shown. When Apple reports that queued audio should be redone (for example after a change of headphones), playback restarts from the current time.

## Drives and the library (prototype 6)

- **Drives are known by their volume ID** (`volumeUUIDString`), which survived renaming and re-plugging on APFS, Mac OS Extended, exFAT and FAT32; for the last two macOS makes it from the drive's serial number. Each file is stored as drive ID plus its path inside the drive, with a bookmark and a quick content hash (size and the first and last 64 KB).
- **Moved files keep their history.** Bookmarks follow moved files on APFS and Mac OS Extended but not on exFAT or FAT32; there the content hash finds them.
- **Nothing is deleted.** Files count as missing only after a complete scan of a drive that is still connected at the end; an interrupted scan changes nothing. Missing items stay with their last location; "remove from library" hides them, undoably.
- **The drive is always named.** Messages use its last known name; if another known drive has the same name they add format, size and when it was last connected, and an earlier name if it was renamed.
- **Playing from a drive that disappears.** The engine reports a cut-short read as an I/O error, never as the end of the file. The player watches drives through Disk Arbitration: before an unmount it closes the file, so ejecting mid-film works; after a read error from a drive that has gone it pauses and names the drive; when a drive with the same ID is mounted it reopens the file (by bookmark or by path inside the drive) and carries on.
- **The database** (SQLite) lives in Application Support. If SQLite reports that its file changed underneath (backup tools cause this), it reopens and retries.

## Signature features (prototype 7)

The heavy work is engine code in `tunnel-analysis`; the render layer decodes the audio and runs Apple's speech engine.

- **Audio for analysis** is decoded by Apple where it can (AAC, AC-3, E-AC-3) and by the engine otherwise, then downmixed and resampled by one `AVAudioConverter`.
- **Skip Intro and Up Next.** Each episode's opening (its first quarter, at most 10 minutes) and ending (its last fifth, at most 10 minutes) are fingerprinted at 8 kHz, one 32-bit print per 50 ms. Each episode is compared with the next three. A stretch counts as shared when the prints differ in fewer than 11 bits on average over half a second; intros and credits last 15 seconds to 2 minutes. Each episode keeps the stretch most of its matches agree on.
- **Automatic sync.** The soundtrack becomes a speech mask (10 ms steps) once per film: energy where voices carry, against a noise floor measured every 30 seconds. Each subtitle is lined up with it by cross-correlation (FFT), trying seven frame-rate ratios. The fit and the best other ratio are kept, so the app can tell when a fit is doubtful.
- **Generated subtitles.** Apple's `SpeechAnalyzer` with `SpeechTranscriber` and time ranges, fed decoded audio as it asks for more, at utility priority. It runs in Apple's own service, outside the app's memory.

## Subtitles (prototype 3)

Rendered by libass into a separate overlay layer above the video. Never composited into Dolby Vision frames.

- The `tunnel-subtitles` crate wraps libass (built by `scripts/build-libass.sh` with Core Text fonts) and converts SRT to ASS. Each track renders, whenever its picture changes, into one premultiplied BGRA image placed in the video's rectangle; the app shows it in an sRGB layer, so white stays at normal (SDR) brightness over HDR.
- Redraws are cheap by design: the engine doesn't call libass while no event starts, ends or animates, and the app checks at most once per video frame.
- Cost: while subtitles are on screen in full screen, Apple can't use its power-saving display path (measured in prototype 3).
- Picture in picture shows only the video layer. While it's on, video that isn't Dolby Vision is decoded by VideoToolbox in the app and Core Image draws the captions into each frame (sRGB white lands at about 203 nits in HDR10, BT.2408's reference white); Dolby Vision plays there without captions, because its frames can't be drawn into. Switching re-reads from the last keyframe.
