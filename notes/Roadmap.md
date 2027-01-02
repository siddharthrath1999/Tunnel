# Roadmap

Tunnel 1.11.3 is out (2 January 2027): what it does, and what's coming. Bugs and requests live in [GitHub Issues](https://github.com/siddharthrath1999/Tunnel/issues).

## In Tunnel 1.0

| Feature | What it means |
|---|---|
| Glass controls that get out of the way | Liquid Glass controls float over the film and fade after a moment; full keyboard and trackpad control |
| Home | Continue Watching, Up Next and Recently Added answer "what shall I watch?" at a glance |
| Start Over and watched ticks | Resume and Start Over side by side everywhere; ticks on what you've finished; the next episode waits on Home (D50) |
| A timeline that shows the way | Preview pictures while scrubbing, intros and credits marked on the bar, and when the film ends |
| Drives that come and go | Unplugged drives stay browsable and say which drive to connect; plugging back in just works |
| A new look | Full-width backdrops behind the glass sidebar, depth and gentle motion, rows that fit the window (D44) |
| Automatic posters and info | Your own artwork and NFO files first, then TMDB, with TVmaze and AniList as backups; untidy file names match (D43) |
| Your library, your way | Remove or change any drive or folder, and hide a film and put it back; files are never touched (D40) |
| Settings | Pages down the side for watching, the library and Tunnel itself; every choice reaches a playing film at once (D40, D116) |
| Now Playing and media keys | Control Center, keyboard media keys and headphone buttons |
| Sync to the Speech | Lines up subtitles that run early or late, or were made for another frame rate |
| Make Subtitles in your language | Writes subtitles by listening, or translates a film's own, all on the Mac (D35) |
| Private by design | No tracking and no accounts; any internet lookup is visible and can be switched off |
| Folders on the Mac and drives | Add, change or remove any; a drive is looked through again when it's plugged in, any folder when you ask |
| Film and show pages | Scores, story and cast, seasons, episodes, watched ticks, Resume and Start Over, and where each file is (D75) |
| The library by keyboard | Arrow keys from poster to poster, Return to open or play, Escape to go back (D76) |
| Posters that open up | Rest the pointer on one for a silent preview, Play, the facts and the story; a click flies it to its page (D86) |
| Silent previews | A few scenes on Home and on film and show pages, made on the Mac from the viewer's own file, never from the later part of it (D85) |
| The opening card and the pause screen | The age rating and a few facts as a film starts; the story and cast while it's paused (D84, D85) |
| Search | Titles, stories, genres and people, across the whole library |
| Resume where you left off | Every film keeps its place, Start Over sits beside every Resume, and your subtitle habit is learned |
| Skip Intro and Skip Recap | Found by comparing a season's episodes; chapter names help, and IntroDB's list if the viewer wants it |
| Skip Credits and Up Next | Spots the end credits and counts down to the next episode |
| Speed, and picture by picture | Half speed to twice as fast with voices at their own pitch; on and back one picture at a time (D60) |
| Chapters | Gaps on the timeline, names under the pointer, by key and in the menu (D61) |
| TV recordings and DVDs without the comb | Each half becomes a whole picture, as smooth as on television (D62) |
| Fix the Match | A wrong poster and story put right by hand, and remembered (D63) |
| Audio and Subtitles panel | One clear panel with plainly labelled tracks, by pointer or keyboard |
| Subtitles the way you like | Font, size, colour, edge, a box behind them and their height, for plain subtitles (D84) |
| Subtitles shown as authored | Styled ASS/SSA exactly as made, SRT and WebVTT, and the picture subtitles of Blu-rays, DVDs and TV, inside the film or beside it |
| Every audio track and format | AAC, HE-AAC, AC-3, E-AC-3, TrueHD, DTS and DTS-HD, FLAC, Opus, MP3, Apple Lossless and more, with a correct stereo mix |
| Plays the files people keep | MKV, MP4, MOV, AVI, TS, M2TS, WebM, WMV, MPG and FLV files, in every picture format people are likely to have (D53, D56); damaged files play as far as they can; a picture Tunnel can't play yet says so |
| Hardware decoding | The Mac's media engine decodes H.264 and HEVC |
| HDR10, HLG and Dolby Vision | Bright, accurate HDR, natural tone mapping on normal screens, Dolby Vision from MKV |
| Instant open and seek | First frame in a blink; scrubbing feels immediate, even on external drives |
| Picture in Picture | Native macOS Picture in Picture, subtitles included |
| Updates itself | With your yes, each version downloads quietly and a line in the sidebar says when to relaunch; only updates signed by Tunnel install (D46, D73) |
| What's New | Each version's news in moving pictures, in Tunnel and on the website (D74) |
| Checked end to end | Thousands of damaged files, security and privacy, a long playback run (30 minutes, no drift) and accessibility, before leaving beta ([the check](Check%20for%201.0.md), D49) |

## Next, in this order

1. **1.0.1**: pictures in TS, M2TS and AVI files, and a plain message when a picture can't play (D53). Out.
2. **1.1**: the pictures still missing (VP9 and VP8 in WebM, AV1 on every Mac, MPEG-2, Xvid and DivX, ProRes, Windows Media), Blu-ray's uncompressed sound (LPCM), .mpg, .wmv and .flv files, and Skip Credits for films (D56). Out.
3. **1.1.1**: subtitles from Blu-rays, DVDs, TV recordings and DivX, and subtitle files that show in the player window (D58, D59). Out.
4. **1.2**: speed and picture by picture, chapters on the timeline, TV recordings and DVDs without the comb, and fixing a wrong match (D60 to D64). Out.
5. **1.3**: new films noticed by themselves, sound and subtitle choices remembered for each film and show, "What did they say?", films on network drives, and speed and power measured against VLC (D65 to D72). Out.
6. **1.4**, the polish release: updates that look after themselves, What's New in pictures, Home and film pages with scores and cast, the library by keyboard, and every screen of the app and website polished (D73 to D77). Out, and 1.4.1 after it, which opens films with a click again (D78, D79), and 1.4.2, which gets every picture of a film on screen (D80, D81). 1.4.3 keeps subtitles in place through full screen, and a click beside a panel only closes it (D83).
7. **1.5**, the library comes alive: an opening card with the age rating and a few facts, silent previews on Home and on film and show pages, posters that open up, subtitle look and position ([#16](https://github.com/siddharthrath1999/Tunnel/issues/16)), a richer pause screen, and colour from the film's artwork (D84 to D87). Out.

8. **1.6**, films from anywhere: folders in Google Drive, OneDrive, Dropbox and iCloud Drive (D88), a small icon that says where a film is (D89), web links to a film (D90), and connecting to a NAS from inside Tunnel (D91). Tried with a real Google Drive (D92). Out (D93). 1.6.1 puts the library's cards back in their places (D94, D96).
9. **1.7**: films on SFTP and FTP servers (D95, D97, D98). Tried with pretend servers and a real open one; not yet with a real NAS. Out (D99).
10. **1.7.1**: untidy file names find their films and shows (D100). Out (D101).
11. **1.8**: "Needs a Look", one list of the titles Tunnel couldn't place, with its best guess; each film's real quality on its page and in the player, and whether the internet is fast enough for it (both built, D102); and a page that lists every cloud service, with how to add the ones that aren't there, OneDrive and Dropbox tried with real accounts (built, D103). Out on 29 December 2026 (D104).
12. **1.8.1**: a film's quality as one plain line, for cloud films before they're played too, and nothing about the network's speed (D105). Out (D106)
13. **The website, made new**: what Tunnel does at a glance, seen rather than read, and every place films can come from. Drawn first (`design/round-4`), then built. Live since 29 Dec (D107). Since 30 Dec with films that are ready in time, better demos, real icons and picture guides (D108).
14. **1.8.2**: artwork on the cards of films in the cloud (D109). Out (D114).
15. **1.9**, a fuller library: a calmer sidebar with My List and Genres, wide cards with the title's lettering on Home, more rows (each only once it has enough films), sorting and filters over all films, tags such as Dolby Vision and audio description in plain words, and previews for films in the cloud. Drawn in two looks first (`design/round-5`); the owner chose the framed one with larger cards (D110). Its new Home, opened card and sidebar are built, and so are sorting and filters (D111), My List, Genres and Home's rows (D112), and tags and previews for films in the cloud (D113). Out (D115).
16. **1.9.1**: Settings made anew, with pages that scroll in a window of any size (D116). Out (D117).
17. **1.10**, the sound: Dialogue Boost and Night Mode (built after the owner heard samples, D120); Lip Sync, moving the sound earlier or later (built, D121); Skip Intro on time on a busy drive too ([#15](https://github.com/siddharthrath1999/Tunnel/issues/15)), with IntroDB's list for the gaps (both built, D122), updates that download at once ([#17](https://github.com/siddharthrath1999/Tunnel/issues/17)), a headphone change without a hiccup ([#6](https://github.com/siddharthrath1999/Tunnel/issues/6)) and checks that run on GitHub ([#10](https://github.com/siddharthrath1999/Tunnel/issues/10)) (D119; all built, D123). Out (D124).
18. **After it**: several versions of a film as one title, and extras (both built, D125); a page for every film series (built, D126); choosing artwork (built, D127); and AirPlay to a TV (tried in D128, built in D129). All of it is 1.11. Out (D130).
19. **One thorough check** of everything: does it work, look and feel right, run fast and stay safe, with the fixes (D118, D131). Its fixes are 1.11.1. Out.
20. **The website's Help**: everything Tunnel does, guided and with pictures, each page with the details at its end. Live since 31 Dec (D132). With it, a home page with fewer words and the newest features, and honest comparisons with VLC, IINA and Infuse (D133). Famous films in the library's pictures, with a page of credits (D134).
21. **1.11.2**: titles with a year in them, and Help inside the app (D137). Out.
    - **1.11.3**: one click is enough, buttons that answer, and headphones kept awake through a pause (D138). Out.
22. **Being found**: search engines know the website; GitHub has a new front page, Discussions and a one-line install with Homebrew (D135). Next: app lists and reviewers.

## Later in 1.x

Screenshots · Default player for video files · Stats for nerds · Buy us a coffee · Quick Look and Finder thumbnails · Shortcuts and Spotlight · AI upscaling for old files · Optional smoother motion · Smart crop and fill · Ambient glow · Dolby Atmos and spatial audio on AirPods (started)

## Later

iPad, iPhone, Apple TV and Vision Pro · Plex, Jellyfin and Emby · Blu-ray and DVD folders · Sync progress across devices · Live streams

## Dropped

Find subtitles online: subtitle sites became paid or need an account per viewer, so Tunnel makes and translates subtitles on the Mac instead (D35).
