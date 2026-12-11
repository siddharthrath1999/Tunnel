# Mac apps for watching your own video files: library UX, player UX, sentiment, pricing and gaps (as of 11 December 2026)

Scope: Infuse (Firecore), Plex (incl. its 2025–2026 redesigns), Jellyfin clients (Swiftfin, Jellyfin Media Player / Jellyfin Desktop), Emby, IINA (incl. 1.5), VLC for Mac, QuickTime Player, Movist Pro, Elmedia Player, Kodi, and newer Apple-platform players (VidHub, SenPlayer, nPlayer, Outplayer, plus 2026 Mac entrants such as Stoic, Frame Player, MacLC, Kuro).

Method and caveats for the report writer:
- I used primary sources wherever I could: release notes, official blogs, GitHub issues and discussions, App Store listings, and the vendors' own forums (Plex, Firecore, Jellyfin).
- **The research tools could not reach Reddit.** Community sentiment therefore comes from vendor forums, GitHub, AlternativeTo, App Store reviews, and press coverage that summarises Reddit (XDA, How-To Geek, PiunikaWeb, daily.dev). Treat sentiment as directional, not measured.
- Many 2026 "best Mac video player" articles are written by **competing vendors**: Stoic (stoicplayer.com), Hazen Studio/MacLC, FavTray, Frame Player and JellyWatch. I flag them where used.
- **Ignore lifetips.alibaba.com.** It makes demonstrably false claims, including a stable VLC 4.0 in March 2024 and Apple-silicon Kodi builds in 2016.
- Dates are given as day, month, year. "Dated" marks material older than 2026 or superseded.

---

## 1. Library UX: adding sources, scanning, matching and fix-match, artwork/NFO, collections, TV and anime, multiple versions, extras, watched-state sync, unplugged drives

### Takeaway
Only four kinds of app give you a real library on the Mac (posters, seasons, matching, watched state): Infuse, the server ecosystems (Plex, Jellyfin, Emby), Kodi, and a few newer cross-platform players (VidHub; Stoic since September 2026). The player-first apps (IINA, VLC, QuickTime, Movist Pro, Elmedia) open files and offer at most playlists and history. Each library option has a documented Mac-specific weakness:
- **Infuse:** fix-match corrections live only inside the app, TV/episode NFO support is weak, and an offline drive's library gives no clue which drive holds a file.
- **Plex and Jellyfin:** both have a long record of deleting library entries when a drive drops out.
- **Plex and Jellyfin Mac clients:** stagnant (Plex desktop/HTPC), an iPad port (Swiftfin) or still pre-release (Jellyfin Desktop).

### Cited Findings

#### Infuse (Firecore): the most complete server-less library on the Mac
- **Platforms and requirements:** Apple TV, iPhone, iPad, Mac and Vision; requires macOS 15+. TMDB is the only metadata source named on the product page — [Firecore: Infuse](https://firecore.com/infuse)
- **Library features listed:** collections and playlists; filters by genre, rating, resolution and watched status; pinned favourites; Trakt scrobbling (free tier); iCloud library sync (the page lists it as both free and Pro, so the tier is unclear) — [Firecore: Infuse](https://firecore.com/infuse)
- **Fix-match flow:** "Edit Metadata" lets you search manually and pick the right title when automatic matching fails — [Firecore support: Fixing Mismatched Titles](https://support.firecore.com/hc/articles/4405035033495)
- **Fix-match weaknesses reported by users:**
  - Manual corrections are stored in Infuse's own data (synced via iCloud), not written to the file, and can be lost if the device clears its cache (staff reply) — [Firecore community](https://community.firecore.com/t/a-few-metadata-issues-with-corrected-movies/17794)
  - A user got the wrong film even with a TMDB or IMDb ID in the filename — [Firecore community](https://community.firecore.com/t/infuse-picking-metadata-for-wrong-movie-even-when-specifying-tmdb-or-imdb-id/54747)
  - Manually chosen matches reverted to the original match — [Firecore community](https://community.firecore.com/t/manually-selected-metadata-listing-gets-changed-back-to-initial-listing/42774)
  - Different films with similar names were grouped as "versions" of one movie — [Firecore community](https://community.firecore.com/t/when-movies-have-similar-names-they-can-be-misidentified-as-different-versions-of-the-same-movie/42473)
- **NFO support is partial.** These forum posts are mostly several years old (dated), so behaviour may have changed:
  - Infuse reads movie `.nfo` files automatically.
  - For TV, the series must first be recognised on TMDB before episode NFOs are read.
  - Episode-specific NFO/XML files are not supported.
  - Local-only metadata mode often fails for TV.
  - Sources: [Firecore community: custom TV via NFO](https://community.firecore.com/t/create-custom-tv-series-using-nfo-xml-files/18882); [Firecore community: TV not recognised with local metadata](https://community.firecore.com/t/tv-shows-are-not-recognized-using-local-metadata/42405)
- **Blu-ray (BDMV) folders** need the NFO placed beside the folder, then a manual "edit metadata" — [Firecore community](https://community.firecore.com/t/local-metadata-identification-issue-for-bdmv-folders/49211/4)
- **Third-party tooling** generates Kodi-format movie NFO files that work with Infuse, Kodi and Jellyfin — [PortraMeta (GitHub)](https://github.com/Lumos65535/PortraMeta)
- **Library features shipped 2025–2026** (all from [Firecore release notes](https://firecore.com/releases)):

  | Version | Date | Library change |
  |---|---|---|
  | 8.1.4 | 22 Apr 2025 | Edition info for multi-version files from Emby/Jellyfin |
  | 8.1.5 | 28 Apr 2025 | Automatic intro skipping (Emby/Jellyfin/Plex) |
  | 8.4 | 24 Mar 2026 | Extras, deleted scenes and trailers for movies and TV; skip intros/credits/recaps; pinned library and folder favourites; separate defaults for metadata language and artwork language; external audio tracks |
  | 8.4.1 | 31 Mar 2026 | Extras for Blu-ray/DVD folders |
  | 8.4.2 | 7 Apr 2026 | Extras for local files and folders |
  | 8.4.3 | 21 Apr 2026 | Bulk mark watched/unwatched |
  | 8.4.5 | 19 May 2026 | Original-language artwork option |
  | 8.5.1 | 11 Aug 2026 | Multi-version selection redesign |
  | 8.5.7 | 13 Oct 2026 | Background library scanning (iOS 26+); new rating sources |
  | 8.5.11 | 23 Nov 2026 | Danmaku subtitle support; better TheIntroDB.org integration |
  | 8.5.12 | 7 Dec 2026 | Latest release at time of research |

- **How Infuse 8.4 extras and skipping work:**
  - Extras come from Emby, Jellyfin and Plex, and also from directly connected folders, network shares and cloud services.
  - Intro/credit skipping uses the community databases IntroDB and TheIntroDB.
  - Pinned home-screen favourites came to Mac, iPhone, iPad and Vision (previously Apple TV only).
  - Source: [AlternativeTo, 26 Mar 2026](https://alternativeto.net/news/2026/3/infuse-8-4-introduces-extras-intro-skipping-home-screen-favorites-and-improved-playback)
- **Unplugged drives:** with disks disconnected from the Mac, the whole library stays browsable from Home. But the details page doesn't say which external drive holds the file, so the user can't tell which disk to connect. Users asked for the drive name to be shown — [Firecore community: show external device name on Mac](https://community.firecore.com/t/show-external-device-name-on-mac/44823). A related request (title only seen): [View library without being connected to storage](https://community.firecore.com/t/view-library-without-being-connected-to-storage/59721)
- **Adding Mac-attached drives as sources:** forum advice for "file not found on external drive" revolves around macOS File Sharing/SMB and per-folder sharing permissions. This may concern other devices reading a Mac's drive — [Firecore community](https://community.firecore.com/t/file-not-found-on-external-drive/50187)
- **macOS 27 beta issue:** an August 2026 thread reports a "network unavailable" problem affecting all apps on macOS 27 betas, not only Infuse — [Firecore community](https://community.firecore.com/t/network-is-unavailable-on-golden-gate-public-beta/60483)

#### Plex: server-based library; Mac desktop clients stagnating
- **Mac client history (dated, 2019):**
  - The Mac/Windows desktop app launched in August 2019 with offline downloads (needs Plex Pass) and dropped the TV/HTPC mode — [9to5Mac, 15 Aug 2019](https://9to5mac.com/2019/08/15/plex-desktop-app-mac/)
  - Plex HTPC is the separate big-screen app — [Plex blog: Way to Be HTPC](https://www.plex.tv/blog/way-to-be-htpc/)
- **Desktop stagnation** (forum thread "Are the Desktop Apps Dead?", 16 Jan 2026):
  - Plex HTPC had no update since July 2025.
  - The Mac/Windows/Linux app had one update since May 2025.
  - A poster said a Mac HDR fix had been next on their own list until the July 2025 layoffs ended that work.
  - A poster who appears to be Plex staff said plans for the desktop apps still exist but gave no details.
  - Source: [Plex forum](https://forums.plex.tv/t/are-the-desktop-apps-dead/935518)
- A third-party tracker lists Plex HTPC 1.71.1.346 as of 18 Oct 2026 (unverified; it conflicts with the forum's picture) — [Floodtide](https://bhopstudio.com/floodtide/coverage/plex-htpc)
- Plex's visible 2026 desktop investment went to music: a refreshed Plexamp desktop app in September 2026 — [The Desk](https://thedesk.net/2026/09/plexamp-new-app-desktop-windows-mac-linux/)
- **Unplugged drives (Plex):**
  - Missing media becomes "Unavailable" and is restored when the drive returns; emptying the trash removes it permanently — [Plex support](https://support.plex.tv/?p=38915)
  - The "Empty trash automatically after every scan" option has wiped whole libraries when storage dropped out mid-scan, and users advise turning it off — [Plex forum 766013](https://forums.plex.tv/t/plex-keeps-clearing-entire-tv-shows-library/766013); [Plex forum 174717](https://forums.plex.tv/t/understanding-empty-trash-automatically-after-each-scan/174717)
  - Plex normally protects a library when an entire drive is unreachable, but some mount setups make a missing drive look like an empty folder — [Plex forum 655964](https://forums.plex.tv/t/have-automatically-empty-trash-skip-libraries-with-unavailable-folders/655964); [Plex forum 793333](https://forums.plex.tv/t/prevent-plex-from-cleaning-metadata-if-usb-drive-goes-offline/793333)
  - Some users report items still being removed after disabling the option — [Plex forum 848082](https://forums.plex.tv/t/scheduled-tasks-randomly-deletes-items/848082); [Plex forum 937208](https://forums.plex.tv/t/plex-ignoring-autoemptytrash-0/937208)
- **Anime:**
  - The README of HAMA (the community AniDB-based anime agent, rebuilt as "Hama.provider") says Plex is phasing out legacy `.bundle` agents during 2026.
  - HAMA has been rebuilt as a "Custom Metadata Provider" for the new Plex agents (Plex Media Server 1.43+).
  - Source: [HAMA provider README](https://github.com/xEsurient/Hama.provider). This is a community source; I found no official Plex timeline.
- **Server on Mac:** a sponsored October 2026 post claims recent Plex Media Server Mac builds add hardware tone mapping, plus AV1 hardware decode on M3 and newer (vendor-sponsored, unverified) — [Lon.TV](https://blog.lon.tv/2026/10/02/mac-mini-m6-as-a-plex-server-plus-other-mac-transcoding-improvements-sponsored-post/)

#### Jellyfin server and its Mac clients
- **Swiftfin on Mac is the iPad app.**
  - The Mac App Store listing is "Designed for iPad" and needs macOS 15.6+ and an M1 or later — [App Store: Swiftfin](https://apps.apple.com/us/app/swiftfin/id1604098728?platform=mac)
  - Maintainers said dedicated macOS development isn't planned — [GitHub #965](https://github.com/jellyfin/Swiftfin/issues/965); [GitHub #732](https://github.com/jellyfin/Swiftfin/issues/732)
  - Swiftfin is built on VLCKit; a true Mac build would need the macOS VLCKit — [GitHub #965](https://github.com/jellyfin/Swiftfin/issues/965)
  - Version 1.6 redesigned the Apple TV app (Aug 2026), and listings show 1.7 (Nov 2026) — [computingforgeeks](https://computingforgeeks.com/best-jellyfin-client/); [App Store](https://apps.apple.com/us/app/swiftfin/id1604098728?platform=mac)
- **Jellyfin Media Player is being renamed Jellyfin Desktop.**
  - Last stable JMP: 1.12.0 (20 Mar 2025), with Apple-silicon and Intel builds; it dropped macOS 12.
  - Latest Jellyfin Desktop: 2.1.0-pre1 (3 Nov 2026), a pre-release for Apple silicon only.
  - Jellyfin Desktop doesn't migrate saved servers or settings from JMP.
  - Sources: [Jellyfin Desktop releases](https://github.com/jellyfin/jellyfin-desktop/releases); [Linuxiac](https://linuxiac.com/jellyfin-marks-7-years-with-major-desktop-app-changes/)
  - The January 2026 project update said stable Windows and macOS builds were not available — [State of the Fin, 6 Jan 2026](https://jellyfin.org/posts/state-of-the-fin-2026-01-06/)
  - An unofficial Intel build exists — [DyMeX/jellyfin-desktop-macos-intel](https://github.com/DyMeX/jellyfin-desktop-macos-intel/releases/tag/v2.1.0-pre2)
- **Other clients:** Moonfin is listed as a free GPL-3.0 Jellyfin client with macOS support (third-party roundup) — [computingforgeeks](https://computingforgeeks.com/best-jellyfin-client/)
- **Naming conventions** (Jellyfin docs) — [Jellyfin docs: Movies](https://jellyfin.org/docs/general/server/media/movies):
  - One folder per film named `Name (Year) [imdbid-tt…]`.
  - Multiple versions sit in the same folder, each file starting with the folder name, then a separator and a free-form label (e.g. `- 1080p`). Resolution labels sort highest first, and the first version is the default.
  - Extras go in named subfolders (`trailers`, `featurettes`, `behind the scenes`, `deleted scenes`, `interviews`, `shorts`, `extras`, …) or use suffixes such as `-trailer`.
  - 3D tags and multi-part files (`cd1`/`cd2`) are also supported.
- **Unplugged drives (Jellyfin):**
  - Scans remove media from disconnected drives; there is a feature request to stop this — [Jellyfin feature request](https://features.jellyfin.org/posts/399/dont-remove-missing-media-during-library-scan)
  - Version 10.9 stopped purging when an entire library is empty — [GitHub #1714](https://github.com/jellyfin/jellyfin/issues/1714)
  - A later report of all items deleted when a network mount went offline was closed "not planned" — [GitHub #13204](https://github.com/jellyfin/jellyfin/issues/13204)
  - Collections were wiped when a drive wasn't mounted at boot — [GitHub #12032](https://github.com/jellyfin/jellyfin/issues/12032)
  - Forum workaround: disable automatic scans for removable-drive libraries — [Jellyfin forum](https://forum.jellyfin.org/t-how-does-jellyfin-handle-offline-media-ie-external-usb-drive)

#### Emby
- The Mac App Store app requires macOS 12+. It offers Emby Premiere in-app at $6.99/month and a one-time "Unlock Playback" at $4.99 — [App Store: Emby](https://apps.apple.com/us/app/emby/id992180193?platform=mac)
- Third-party 2026 pricing is $4.99/month, $54/year or $119 lifetime for Premiere, with one licence per household — [JellyWatch](https://jellywatch.app/blog/emby-premiere-pricing-cost-2026); [emby.wiki](https://emby.wiki/en/home). These figures conflict with the App Store's in-app prices.

#### Kodi
- **Current stable:** 21.3 "Omega", with native Apple Silicon (ARM64) and Intel downloads; requires macOS 10.14+ — [kodi.tv: macOS download](https://kodi.tv/download/macos/)
- **Kodi 22 "Piers":** RC1 shipped 10 Oct 2026 (developers called it the state they intend to ship) and RC2 followed. I found no final release yet — [BetaNews](https://betanews.com/article/kodi-22-piers-rc-1-features/); [AndroidPCTV](https://androidpctv.com/kodi-22-piers-rc2/); [Kodi wiki: Releases](https://kodi.wiki/index.php?title=Releases)
- Kodi's NFO format is the de facto interchange standard for local metadata; third-party tools emit Kodi NFOs that Infuse and Jellyfin consume — [PortraMeta](https://github.com/Lumos65535/PortraMeta)

#### Player-first apps (no library)
- **IINA:**
  - A request for media-library support has been open since June 2020. It asks for indexing multiple local and network paths, with background rescans — [IINA #2993](https://github.com/iina/iina/issues/2993)
  - Related open requests: save favourite videos or streams for quick access ([#6121](https://github.com/iina/iina/issues/6121)), auto-save downloaded subtitles next to the video ([#5372](https://github.com/iina/iina/issues/5372)), and remember which subtitle file was loaded ([#5629](https://github.com/iina/iina/issues/5629)).
  - Version 1.5.0 only revamped the playback-history window (now shows media titles) and the welcome window — [IINA 1.5.0 release notes](https://github.com/iina/iina/releases/tag/v1.5.0)
  - The 1.5 blog post does not mention a library — [IINA blog](https://iina.io/blog/150-release/)
- **Movist Pro:** opening a file auto-builds a playlist from its folder, including series episodes and subtitle files. It also has named saved playlists, resume, and a recent-files list — [Movist Pro site](https://movistprime.com/)
- **Elmedia Player:** playlists, named bookmarks and A-B repeat; no media library is described — [Elmedia Player](https://elmediaplayer.com/)
- **VLC:** VLC 4.0 promises a new interface and media library but had no stable release as of Nov 2026 (vendor blog) — [Hazen Studio](https://www.hazenstudio.com/maclc/blog/vlc-4-release-date/). VideoLAN's own 4.0 milestone lists open macOS interface bugs, including crashes and library problems, with a due date of 31 Dec 2026 — [VideoLAN GitLab 4.0 milestone](https://code.videolan.org/videolan/vlc/-/milestones/103)

#### Newer Apple-platform players with libraries
- **VidHub** — [App Store: VidHub](https://apps.apple.com/us/app/vidhub-video-library-player/id1659622164?mt=12):
  - Runs on Mac (macOS 12+), with iCloud sync across devices.
  - Metadata and artwork come from TMDB.
  - Sources: SMB/CIFS, WebDAV, Dropbox, Google Drive, OneDrive, Baidu, Aliyun, 115, plus Emby, Jellyfin and Plex servers.
  - Library sorting by type, date and rating; file renaming for cloud files.
  - Rated 4.6/5 from 3.1K ratings; version 3.1.3 (3 Dec) fixed ISO playback, subtitle size and audio/video desync.
- **SenPlayer:** plays ISO Blu-ray discs with selection of the main feature, bonus content and other titles — [App Store: SenPlayer](https://apps.apple.com/us/app/senplayer-hdr-video-player/id6443975850)
- **Stoic** — [Stoic](https://www.stoicplayer.com/) (vendor claims; I found no independent reviews):
  - First released September 2026; Apple silicon and macOS 26+ only.
  - Local library with favourites and "review notes" kept on the Mac.
- **nPlayer:** the Mac App Store listing shows Apple-silicon support since 1.4.0 (18 Jun 2021). Its last listed update is 1.4.1 (12 Sep 2023), from a possibly cached page, so it looks stale — [App Store: nPlayer](https://apps.apple.com/us/app/nplayer/id1451273814?mt=12)
- **Outplayer:** iPhone, iPad and Vision only (mpv-based); not available for macOS — [MacAppHub](https://macapphub.com/apps/outplayer)

#### Watched-state sync (Trakt)
- In early 2025 Trakt tightened free-account limits and doubled VIP from $30 to $60/year — [AlternativeTo, Feb 2025](https://alternativeto.net/news/2025/2/trakt-tv-has-set-stricter-limits-for-free-users-and-raised-vip-subscription-prices-by-100-/); [DuckieTV #1447](https://github.com/SchizoDuckie/DuckieTV/issues/1447)
- **2026 free limits** (per a competing tracker app): a 250-item watchlist and 5 lists of 250 items; staff said in March 2026 the limits weren't yet enforced — [Cinopsys](https://cinopsysapp.com/compare/trakt-custom-lists-limits). Limits vary by account — [Crosswatch wiki](https://wiki.crosswatch.app/related-information/trakt-vs-simkl-free-plans)
- **July 2026:** free accounts may keep only one connected community app (e.g. Kodi or Stremio) — [TROYPOINT](https://troypoint.com/trakt-limits-users-to-one-connection/)
- Infuse 8.5 (30 Jul 2026) shipped Trakt sync fixes following Trakt API changes — [Firecore release notes](https://firecore.com/releases)

### Inferences
- **No product combines a server-less library, a native Mac interface and free use.** Infuse is server-less but subscription-gated for key features and is a cross-platform Apple app. Plex, Jellyfin and Emby need a server and have weak Mac clients. Kodi has a TV-style interface. Stoic is paid, new and macOS 26+ only.
- **Unplugged drives are a systemic weakness.** The two big free/freemium server libraries (Plex, Jellyfin) treat "file missing" as "file deleted" unless users change defaults or mount setups. Infuse keeps entries but can't tell you which drive to connect.
- **Fix-match is the trust bottleneck.** In Infuse, manual corrections live in an opaque database, can revert, and don't follow the file. Jellyfin's bracketed provider IDs (`[imdbid-…]`) and Kodi-format NFOs are the portable conventions that collectors already use.
- **Collector features have recently become table stakes in Infuse:** extras, multiple versions/editions, original-language artwork and intro skipping. A new library that lacks them will read as basic to collectors.
- **Trakt is now a fragile sync backbone** because of free-tier caps and the one-connected-app limit. Watched state should be local-first, with Trakt as an option.

### Gaps
- I found no quantitative scan-speed benchmarks (items per minute, first-scan time) for any app; Infuse only notes that background scanning arrived on iOS 26+.
- Not re-verified with primary pages this round:
  - Plex's "Fix Match" and "Play Version" flows.
  - Plex's collections and anime matching (absolute numbering).
  - The Plex account requirement for local playback.
- Not researched: Emby's Mac client library UX, and Jellyfin's anime plugins (AniDB, AniList, Shoko).
- How Infuse on Mac re-links a reconnected external drive (rescan vs instant restore): no source found.
- The Kodi wiki NFO page returned 403, so Kodi's NFO behaviour is cited only indirectly.

---

## 2. Player UX: controls, track selection, subtitles (search, sync, styling), HDR/Dolby Vision handling and indicators, Atmos/passthrough, picture-in-picture, keyboard shortcuts, settings complexity

### Takeaway
Correct HDR and Dolby Vision on the Mac is still the biggest unsolved playback problem:
- IINA shows Dolby Vision profile 5 green/purple.
- VLC tone-maps HDR flat unless users dig into advanced settings.
- Plex's desktop apps have never displayed HDR on macOS.
- Even Infuse has documented Dolby Vision profile 5 colour errors and XDR tone-mapping issues on Mac.

Subtitles are the second pain point: OpenSubtitles' API migration and quotas broke integrations, no mainstream Mac player advertises automatic sync, and anime-style ASS subtitles suffer whenever a server transcodes. In 2026, new paid entrants (Stoic, Kuro, Vista Player, SenPlayer) market HDR correctness specifically, which confirms the unmet need.

### Cited Findings

#### HDR and Dolby Vision on the Mac
- **Apple's platform limits:** the built-in XDR displays and the Pro Display XDR support Dolby Vision, HDR10 and HLG. On external displays, Dolby Vision and HLG are converted to HDR10 — [Apple support: Play HDR video on Mac](https://support.apple.com/en-md/102205)
- **IINA:**
  - Dolby Vision profile 5 plays with purple/green colours — [IINA #3573](https://github.com/iina/iina/issues/3573); [IINA #3313](https://github.com/iina/iina/issues/3313)
  - Upstream mpv supports profile 5 with `--vo=gpu-next` and recent FFmpeg/libplacebo, but IINA's bundled mpv renders green where a Homebrew mpv is correct. The issue sits under a "Fix vo=gpu-next limitations" milestone, and a libdovi request was closed as a duplicate — [IINA #6483](https://github.com/iina/iina/issues/6483)
  - A competitor's guide (marketing) says IINA 1.5.2 still shows profile 5 green/teal — [Frame Player guide](https://frameplayer.app/guides/dolby-vision-green-purple)
- **IINA 1.5.0 HDR changes** — [IINA 1.5.0 notes](https://github.com/iina/iina/releases/tag/v1.5.0):
  - Fixed HDR tone mapping on SDR displays.
  - Added `tone-mapping-param`.
  - Split target peak into two settings.
  - Hides the HDR switch when it isn't available.
- **IINA's plan:** the next major version targets rendering performance and the remaining HDR and colour-management issues — [IINA blog](https://iina.io/blog/150-release/)
- **VLC:**
  - A Mac user found HDR/Dolby Vision looked close to Infuse only after switching the tone-mapping operator to Reinhard in advanced preferences — [Firecore community](https://community.firecore.com/t/hdr-tone-mapping-apple-tv-issue/45739)
  - Another user's file looked fine in QuickTime but flat in VLC — [VideoLAN forum](https://forum.videolan.org/viewtopic.php?t=155163)
  - A third-party guide says true HDR passthrough on macOS is limited by the OS media pipeline, so tone mapping is the practical path — [vlc.cc tutorial](https://vlc.cc/tutorials/vlc-hdr-playback-guide/)
- **Plex desktop and HTPC:** a forum poster says HDR has never worked in the macOS desktop or HTPC app. Another poster, who said the fix had been on their own list, says a MoltenVK problem in Plex's mpv build blocked HDR and HDR-metadata passthrough on macOS — [Plex forum, Jan 2026](https://forums.plex.tv/t/are-the-desktop-apps-dead/935518)
- **Infuse:**
  - Official claims: Dolby Vision profiles 5 and 8, HDR10, HDR10+ and HLG on compatible hardware; Dolby Vision and Atmos are Pro features — [Firecore: Infuse](https://firecore.com/infuse)
  - Mac reports: Dolby Vision profile 5 wrong colours on macOS but correct on iOS and tvOS — [Firecore community](https://community.firecore.com/t/dolby-vision-profile-5-plays-with-wrong-colors-on-macos-but-ok-on-ios-ipados-tvos/34946)
  - A 2024 thread says HDR/Dolby Vision worked only on built-in displays (dated) — [Firecore community](https://community.firecore.com/t/does-infuse-support-dv-hdr-playback-on-minis-studios-with-external-displays-yet/50483)
  - A 2026 report concerns the adaptive 1600-nit XDR tone-mapping curve — [Firecore community](https://community.firecore.com/t/apple-hdr-color-mode-bug-on-macos/60432)
  - Users ask how to tell whether Dolby Vision is actually being used, i.e. they want an indicator — [Firecore community](https://community.firecore.com/t/can-infuse-tell-me-if-dolby-vision-is-being-utilized-on-a-dv-hdr-file/36889)
  - Infuse added a Playback Stats HUD overlay (8.3.6, 20 Jan 2026) and HDR subtitle brightness (8.2, 22 Jul 2025) — [Firecore release notes](https://firecore.com/releases)
- **QuickTime workaround:** Firecore forum users suggest remuxing MKV to MP4 (e.g. with Subler) and playing Dolby Vision profile 5 in QuickTime — [Firecore community: Dolby Vision on macOS](https://community.firecore.com/t/dolby-vision-on-macos/26064)
- **Movist Pro:** HDR tone mapping for non-HDR monitors, a choice of FFmpeg or QuickTime decoder, and 10-bit colour — [Movist Pro site](https://movistprime.com/). One reviewer preferred Movist after testing it against VLC, IINA and QuickTime (undated opinion) — [Kartick (Substack)](https://kartick.substack.com/p/movist-is-the-best-mac-hdr-player)
- **Historical sentiment (dated, 2023):** a 2023 MacRumors thread complained that no Mac player tested (IINA, Optimus, Movist) handled HDR correctly — [MacRumors](https://forums.macrumors.com/threads/its-2023-still-no-working-hdr-video-players-iina-optimus-movist-all-fail.2380543/page-2)
- **2026 entrants marketing HDR** (all claims by the vendors):
  - Stoic: Dolby Vision profiles 5 and 8.x on Apple silicon, macOS 26+ — [Stoic](https://www.stoicplayer.com/)
  - Kuro: tone-maps HDR to the display's real brightness headroom — [App Store: Kuro](https://apps.apple.com/app/id6782262572)
  - Vista Player: HDR auto-detection — [App Store: Vista Player](https://apps.apple.com/app/id6780533258)
  - SenPlayer: native Dolby Vision; its newer engine adds Dolby Vision + Atmos and profile 7 to 8.1 conversion (TV version) — [App Store: SenPlayer](https://apps.apple.com/us/app/senplayer-hdr-video-player/id6443975850)

#### Subtitles: online search, downloads, sync, styling, anime
- **OpenSubtitles API migration:**
  - The legacy .org XML-RPC API has been switched off.
  - The .com REST API needs an API key, searches by IMDb or TMDB ID, and uses two-letter language codes.
  - Free use is capped (e.g. 5 downloads per day per IP without an account).
  - Source (third-party write-up): [deniz.in](https://deniz.in/opensubtitles-org-xml-rpc-api-shut-down-pushing-third-party-apps-to-migrate)
  - The shutdown date is unclear: a player's issue cites a 31 Dec 2023 end-of-life — [Nova Video Player #852](https://github.com/nova-video-player/aos-AVP/issues/852)
  - Stremio's add-on broke and was rebuilt on the new API — [Stremio blog](https://blog.stremio.com/opensubtitles-addon-fixed/)
  - Elmedia and JustPlay migrated — [OpenSubtitles blog: Elmedia](https://blog.opensubtitles.com/opensubtitles/web/elmedia-player-uses-opensubtitles-api); [OpenSubtitles blog: JustPlay](https://blog.opensubtitles.com/programs/justplay-supports-the-newest-opensubtitles-api)
- **IINA:**
  - Has built-in online subtitle search. Version 1.5.1 fixed the Assrt provider's online search not working (issue #6564); the notes don't say when it broke — [IINA 1.5.1 notes](https://github.com/iina/iina/releases/tag/v1.5.1)
  - 1.5.0 added mpv's `--sub-border-style` and subtitle rendering for media without video — [IINA 1.5.0 notes](https://github.com/iina/iina/releases/tag/v1.5.0)
  - Open requests: save downloaded subtitles next to the video ([#5372](https://github.com/iina/iina/issues/5372)), remember the loaded subtitle file ([#5629](https://github.com/iina/iina/issues/5629)), change default audio/subtitle tracks ([#5891](https://github.com/iina/iina/issues/5891)), and AI real-time subtitle generation ([#5967](https://github.com/iina/iina/issues/5967))
- **Infuse:**
  - Free one-tap OpenSubtitles downloads; formats include SRT, SSA/ASS and PGS — [Firecore: Infuse](https://firecore.com/infuse)
  - Subtitle work in 2025–2026 — [Firecore release notes](https://firecore.com/releases):

    | Version | Date | Subtitle change |
    |---|---|---|
    | 8.1.4 | 22 Apr 2025 | External SUP/PGS |
    | 8.3 | 20 Oct 2025 | Improved SSA/ASS handling |
    | 8.3.3 | 2 Dec 2025 | Colour tags in SRT |
    | 8.4.3 | 21 Apr 2026 | Ruby tags (Japanese reading aids) |
    | 8.4.7 | 16 Jun 2026 | Lower memory use for embedded fonts |
    | 8.5.9 | 26 Oct 2026 | Separate settings for overriding styled subtitles |
    | 8.5.11 | 23 Nov 2026 | Danmaku (scrolling comment overlays popular with anime viewers) |

- **Elmedia:** SRT/ASS/SSA/SMIL; in-player OpenSubtitles search; font, colour, position and encoding controls; a subtitle delay control — [Elmedia Player](https://elmediaplayer.com/)
- **Movist Pro:** several subtitle languages on screen at once, each with its own position and style; a letterbox subtitle area; text-to-speech reading of subtitles; 3D subtitles — [Movist Pro site](https://movistprime.com/)
- **Plex and anime ASS:**
  - When a client can't render ASS, the server burns subtitles in, forcing a full transcode.
  - The "Only image formats" burn setting avoids this but loses positioning and colour, and some clients then show nothing.
  - Sources: [Plex forum](https://forums.plex.tv/t/ass-subtitles-sometimes-transcode-sometime-burn/653711); [Plex forum](https://forums.plex.tv/t/nvidia-shield-android-app-ssa-ass-format-anime-subtitles-transcoding-problems/446811)
- **Sync and AI subtitles are separate products today:**
  - SubShifter (Mac) fixes SRT timing, including progressive drift — [App Store: SubShifter](https://apps.apple.com/app/id1457012736)
  - Submarine Player: freemium, AI subtitles as you watch — [AlternativeTo](https://alternativeto.net/software/submarine-player/about)
  - SubX Player: on-device Whisper/Moonshine subtitles — [App Store: SubX](https://apps.apple.com/us/app/id6747609766)
  - ARI Player: on-device translated captions, macOS 26.4+ — [App Store: ARI Player](https://apps.apple.com/app/id6763679034)

#### Audio passthrough and Atmos
- **Infuse:** Dolby Atmos (E-AC3) passthrough to compatible receivers is Pro — [Firecore: Infuse](https://firecore.com/infuse). An option to disable Atmos arrived in 8.1.7 (27 May 2025), and Atmos tags for Jellyfin/Plex in 8.4.7 (16 Jun 2026) — [Firecore release notes](https://firecore.com/releases)
- **Movist Pro:** AC3/DTS digital passthrough over USB audio devices, with per-device settings for channel count, delay and digital output — [Movist Pro site](https://movistprime.com/)
- **Elmedia:** AC3/DTS output for surround setups — [Elmedia Player](https://elmediaplayer.com/)
- **IINA 1.5.0:** added S/PDIF setting warnings and fixed output going to the wrong audio device and unintended auto-play on Bluetooth changes — [IINA 1.5.0 notes](https://github.com/iina/iina/releases/tag/v1.5.0)
- **Plex desktop app:** users say passthrough, multichannel and refresh-rate matching exist there, and fear losing them in any rewrite — [Plex forum](https://forums.plex.tv/t/are-the-desktop-apps-dead/935518)

#### Controls, picture-in-picture, shortcuts, settings complexity
- **IINA:**
  - Gesture controls and picture-in-picture — [AlternativeTo: IINA](https://www.alternativeto.net/software/iina/)
  - Configurable key bindings (non-ASCII keys from 1.5.1) — [IINA 1.5.1 notes](https://github.com/iina/iina/releases/tag/v1.5.1)
  - 1.5's Settings show information directly on each page rather than in drop-downs; a Layout sidebar changes layout during playback; a "Compact Interface" option restores density — [IINA blog](https://iina.io/blog/150-release/)
- **Movist Pro:** auto-hiding controls, seek-bar thumbnails, customisable shortcuts and Touch Bar support. Its page doesn't mention picture-in-picture — [Movist Pro site](https://movistprime.com/)
- **Elmedia:** picture-in-picture, always-on-top, media keys, 10-band equaliser — [Elmedia Player](https://elmediaplayer.com/)
- **VLC:** fixing flat HDR required changing an operator buried in advanced preferences — [Firecore community](https://community.firecore.com/t/hdr-tone-mapping-apple-tv-issue/45739)
- **VidHub:** a reviewer complains it always resumes playing when returning from another app, with no option to stay paused. Another wants picture-in-picture on iPad — [App Store: VidHub](https://apps.apple.com/us/app/vidhub-video-library-player/id1659622164?mt=12)
- **Infuse:** skip intro/credits/recaps (8.4) and a Playback Stats HUD (8.3.6) — [Firecore release notes](https://firecore.com/releases). A toggle volume button for macOS arrived in 8.4.6 (5 Jun 2026), per a search summary of Firecore's release announcement that I did not open directly — [Firecore community: Infuse 8.4.6](https://community.firecore.com/t/infuse-8-4-6-now-available/60018)

### Inferences
- **"Washed-out HDR" is real and widespread on Macs**, not a perception issue. Every free option has a documented failure mode: IINA's Dolby Vision profile 5, VLC's tone mapping and Plex desktop's missing HDR.
  - mpv/libplacebo already has a technical path for profile 5, so this is solvable with the right renderer (`gpu-next`-class).
  - Apple's external-display rule (Dolby Vision and HLG become HDR10) must be explained in the interface, or users will blame the player.
- **Users want proof of what is happening:** Infuse's stats HUD and repeated "is Dolby Vision actually active?" questions show demand. A clear, always-available HDR/Dolby Vision indicator (format, profile, "tone-mapped" vs "native EDR", peak nits) is low-cost and differentiating.
- **Subtitle UX is fragmented across apps:**
  - Search lives in players (with API-quota friction).
  - Sync lives in separate utilities.
  - AI generation lives in new niche players.
  - ASS fidelity depends on client-side libass-class rendering.
  - A player that unifies these has a clear lane, especially for anime fans (ASS, ruby, dual subtitles, Danmaku).
- **Settings complexity correlates with "dated" perceptions:** VLC buries critical fixes in advanced settings, while IINA 1.5 deliberately moved to glanceable settings plus a compact mode.

### Gaps
- I couldn't verify, as of December 2026, whether VLC 3.0.x on Mac has built-in OpenSubtitles search or picture-in-picture.
- I couldn't verify QuickTime's subtitle limits on macOS 26/27, beyond its long-standing inability to open MKV.
- No source documented whether any Mac player can bitstream TrueHD/Atmos over HDMI; the macOS audio pipeline limits were not verified.
- No Mac player was found that advertises audio-based automatic subtitle sync (ffsubsync/alass style). This is absence of evidence, not proof.
- I couldn't attribute a roundup claim to a specific source (likely a third-party roundup), so I left it out of the findings. The claim: Movist Pro used about 10% CPU for 4K HDR10 HEVC on an M1 Pro versus 25–50% for other players.

---

## 3. IINA 1.5: what the redesign changed and how it was received

### Takeaway
IINA 1.5.0 is, in the release notes' words, the "biggest interface redesign since its launch". Release timing: official blog post 28 Sep 2026, GitHub/in-app release 3 Oct 2026, fix release 1.5.1 on 6 Nov 2026.

What changed:
- Free window resizing.
- Dockable, resizable dual sidebars.
- A new Layout pane.
- Rewritten Settings.
- A plugin store.
- Per-element Liquid Glass toggles.
- Live Text.
- Updates to mpv 0.41.0 and FFmpeg 9.0.1.

Reception was mostly positive but low-volume. The visible complaints were stutter regressions on some Apple-silicon Macs, a one-off analytics-script scare, and a detailed design critique that maintainers pushed back on with Apple Human Interface Guidelines (HIG) arguments. 1.5 did not add a library and did not fix Dolby Vision profile 5.

### Cited Findings
- **Dates:**
  - Blog post dated 28 Sep 2026 — [IINA blog](https://iina.io/blog/150-release/)
  - GitHub release 3 Oct 2026, in-app auto-update within 24 hours — [GitHub v1.5.0](https://github.com/iina/iina/releases/tag/v1.5.0); [whatsnew.fyi](https://whatsnew.fyi/product/iina/latest)
  - Press coverage 6 Oct 2026 — [AlternativeTo](https://alternativeto.net/news/2026/10/open-source-video-player-iina-1-5-launches-with-biggest-interface-redesign-in-decade/)
  - 1.5.1 on 6 Nov 2026 — [GitHub v1.5.1](https://github.com/iina/iina/releases/tag/v1.5.1)
  - A 1.5.2 is referenced by a download aggregator and a competitor's guide (unverified) — [free-codecs.com](https://www.free-codecs.com/download/iina-for-mac.htm); [Frame Player guide](https://frameplayer.app/guides/dolby-vision-green-purple)
- **Context:** the release marks ten years since IINA started in a university library, after nearly a year of work by a small team — [AlternativeTo](https://alternativeto.net/news/2026/10/open-source-video-player-iina-1-5-launches-with-biggest-interface-redesign-in-decade/). The team describes itself as very small with limited resources; much of the old interface was 7–8 years old — [IINA blog](https://iina.io/blog/150-release/)
- **Window and layout** — [GitHub v1.5.0](https://github.com/iina/iina/releases/tag/v1.5.0); [IINA blog](https://iina.io/blog/150-release/):
  - The aspect ratio can be unlocked for free resizing.
  - When switching videos, the window keeps its area rather than its width.
  - Left and right sidebars can show at once; all sidebars are resizable and no longer cover the controls.
  - Sidebars, title bar and on-screen controls can be docked.
  - A new Layout pane in Quick Settings; more generous spacing, with a "Compact Interface" option.
- **Settings and plugins** — [GitHub v1.5.0](https://github.com/iina/iina/releases/tag/v1.5.0); [IINA blog](https://iina.io/blog/150-release/):
  - Settings rewritten with Swift result builders rather than SwiftUI; the Video/Audio page is split into two.
  - Deleting key-binding configs now asks for confirmation.
  - A new plugin store; developers submit plugins via GitHub pull request.
- **Visual changes** — [GitHub v1.5.0](https://github.com/iina/iina/releases/tag/v1.5.0); [IINA blog](https://iina.io/blog/150-release/):
  - Liquid Glass (macOS 26 and 27), toggled separately for the on-screen display, the controls and the sidebars.
  - A new icon set; toolbar and mini-player buttons that show state.
  - A richer on-screen display with volume sliders; chapter names on the seek bar; a thumbnail-width option.
  - Live Text; redesigned inspector, playback history (with titles), welcome window and log viewer.
- **Engine and requirements** — [GitHub v1.5.0](https://github.com/iina/iina/releases/tag/v1.5.0); [IINA blog](https://iina.io/blog/150-release/):
  - mpv 0.41.0, FFmpeg 9.0.1, Sparkle 2.9.6.
  - Requires macOS 11+ on Intel and macOS 12+ on Apple silicon; 1.5.0 is expected to be the last version supporting macOS 11.
  - The next major version will focus on refactoring, rendering performance and remaining HDR/colour issues.
- **Website:** iina.io was rebuilt as a static site with minimal JavaScript, and no ads or tracking — [IINA blog](https://iina.io/blog/150-release/)
- **Reception: press and aggregators.** AlternativeTo's one visible comment praised IINA's clean design and continued development; there were no negative comments — [AlternativeTo](https://alternativeto.net/news/2026/10/open-source-video-player-iina-1-5-launches-with-biggest-interface-redesign-in-decade/). I found no independent in-depth review.
- **Reception: GitHub 1.5.0 discussion** (about 8 comments, 3–27 Oct 2026) — [GitHub discussion #6429](https://github.com/iina/iina/discussions/6429):
  - Short congratulatory praise for the team, plus a user sharing a Plex-sync plugin built for 1.5.
  - Two reports of obvious stutter or choppiness on Apple silicon (an M1 Pro) that 1.4.4 didn't show.
  - A user flagged a Cloudflare analytics beacon. The maintainer traced it to Cloudflare's CDN injection, disabled it, and invited reports of any other outbound connections. The same user then donated.
- **Reception: design critique** ("Reimagining IINA", opened 20 Oct 2026) — [GitHub #6540](https://github.com/iina/iina/issues/6540):
  - The author criticised:
    - The title bar shifting when sidebars open.
    - Controls appearing abruptly.
    - Slow toolbar icons.
    - Cramped controls at minimum window size.
    - Flicker in the timeline preview.
    - Rough edges in Settings.
  - The author submitted five large draft pull requests with AI-generated code.
  - Maintainers replied that overlapping Liquid Glass views don't conform to Apple's HIG, and that keeping controls uncovered by sidebars is intentional. They said a compact controls layout is planned, and asked for one focused pull request per feature.
- An earlier experiment found the floating controls didn't behave well with Liquid Glass — [GitHub discussion #5988](https://github.com/iina/iina/discussions/5988)
- **1.5.1 fixes, which show what users hit** — [GitHub v1.5.1](https://github.com/iina/iina/releases/tag/v1.5.1):
  - The player window opened taller than expected.
  - Thumbnails requested frames beyond the video's duration.
  - IINA didn't quit when legacy full screen was used.
  - The controls were the wrong size with Reduce Motion on.
  - Quick Settings controls didn't update correctly.
  - "Clear Playback History" didn't work.
  - The seek bar ran in the wrong direction for right-to-left languages.
  - Assrt online subtitle search didn't work.
  - Added: a `getTheme()` plugin API.
- **Not in 1.5:**
  - A media library: no mention in the blog; the request has been open since 2020 — [IINA blog](https://iina.io/blog/150-release/); [IINA #2993](https://github.com/iina/iina/issues/2993)
  - Dolby Vision profile 5 fixes: still tracked — [IINA #3573](https://github.com/iina/iina/issues/3573)
- **Funding:**
  - IINA takes donations via GitHub Sponsors; the lead developer says running costs (Apple developer certificate, domain, hosting) have been paid from personal funds — [GitHub Sponsors: IINA](https://github.com/sponsors/iina)
  - Also via Liberapay — [Liberapay: IINA](https://ga.liberapay.com/iina_app)
  - The 1.5 blog post simply links to a Donate page — [IINA blog](https://iina.io/blog/150-release/)

### Inferences
- **IINA 1.5 sets the 2026 bar for a "native, modern" Mac player interface:** dockable panels, free resizing, glanceable settings, Liquid Glass toggles and Live Text. A new player will be compared against it directly.
- **The redesign still leaves three gaps** that matter to the target users:
  - No library.
  - Dolby Vision profile 5 colours.
  - Subtitle conveniences (auto-save next to the file, remembering choices).
- **The stutter reports after a UI overhaul** show that visual redesigns can regress playback smoothness. Frame-pacing tests on Apple silicon should gate interface changes.
- **The beacon episode** shows that this audience notices unexpected outbound connections. A visible "no telemetry" stance has real trust value, and here trust converted into a donation.

### Gaps
- I couldn't access Reddit (r/macapps, r/mpv) or Hacker News reaction threads, so the scale of positive and negative sentiment is unknown.
- 1.5.2's contents and date are unverified from primary sources.

---

## 4. User sentiment: recurring praise and complaints (Plex redesign backlash, Infuse subscription, VLC's dated Mac interface, QuickTime's format limits, IINA's strengths and gaps)

### Takeaway
- **Plex** draws the strongest negative sentiment. Users objected to:
  - Mobile and TV redesigns that slowed navigation and buried personal libraries.
  - Features split into separate apps.
  - Remote streaming paywalled (April 2025).
  - The lifetime Plex Pass tripling to $749.99 (July 2026).
  - Plex partly reversed course by August 2026.
- **IINA** is the most-praised free Mac player; its gaps are no library and Dolby Vision profile 5.
- **VLC** is valued as the free catch-all, but its Mac interface remains on the 3.x line while 4.0 slips; an unofficial redesign project and paid competitors explicitly target that gap.
- **QuickTime** is trusted for Apple formats but still can't open MKV.
- **Infuse** is respected as the polished library app; its Pro price has risen since 2021, but I found no direct sentiment data on its subscription.

### Cited Findings

#### Plex: redesigns, paywalls, price shocks
- **Mobile redesign:**
  - The redesigned mobile app rolled out fully in spring 2025 — [AlternativeTo, Apr 2025](https://alternativeto.net/news/2025/4/plex-rolls-out-redesigned-mobile-app-with-enhanced-features-and-unified-media-integration)
  - Reviewers and forum posters reported slowness, harder navigation and crashes during playback. They also reported removed features (shared playlists, mobile DVR scheduling, watch parties) and disliked the new bottom tabs and user reviews — [XDA: classic app is better](https://www.xda-developers.com/plexs-classic-app-is-better-than-its-modern-redesign-so-i-went-back/); [PCWorld](https://www.pcworld.com/article/2654717/annoyed-by-the-new-plex-app-change-these-4-settings.html)
  - One Plex forum thread dismisses the new mobile app on Android and Apple devices in its title (opinion) — [Plex forum](https://forums.plex.tv/t/new-mobile-app-is-garbage/913695)
  - Some reviewers found the bottom navigation good for self-hosted content (opinion) — [XDA](https://www.xda-developers.com/plexs-classic-app-is-better-than-its-modern-redesign-so-i-went-back/)
- **Separate apps reversed:** Plex later moved music and photos back into the core app after splitting them into Plexamp and Photos — [How-To Geek](https://www.howtogeek.com/plex-photos-music-returning-to-core-app/)
- **TV-app redesign:**
  - Roku users pushed back in September 2025 — [PiunikaWeb, 17 Sep 2025](https://piunikaweb.com/2025/09/17/plex-roku-update-backlash/)
  - Fire TV users called it unusable in May 2026, citing the loss of the pinned sidebar and no opt-out — [PiunikaWeb, 4 May 2026](https://piunikaweb.com/2026/05/04/plex-fire-tv-redesign-unusable-users-slam-navigation/)
  - Users said the horizontal top navigation was slow and took extra steps to reach personal libraries — [Yahoo Tech](https://tech.yahoo.com/streaming/articles/plex-reversing-worst-part-controversial-161948998.html)
- **August 2026 rollback** — [XDA, 18 Aug 2026](https://www.xda-developers.com/after-months-backlash-plex-rolling-back-controversial-big-screen-app-redesign/); [Neowin](https://www.neowin.net/news/plex-reverts-tv-app-layout-after-intense-user-backlash/):
  - Restored the collapsible left-side menu on TV apps.
  - Added Live TV/DVR source reordering.
  - Made favourite libraries top-level sources.
  - Added more Apple TV TestFlight seats; Fire TV had no date.
  - Plex subreddit reaction to the rollback was reported as largely positive (secondary report) — [daily.dev](https://daily.dev/posts/after-months-of-backlash-plex-is-finally-rolling-back-its-controversial-big-screen-app-redesign-qmna0lyaa)
- **Remote streaming paywall:**
  - From 29 Apr 2025, remote streaming of personal media needs Plex Pass or a Remote Watch Pass; local playback is unaffected. It started with Roku — [Engadget](https://www.engadget.com/entertainment/streaming/plex-starts-paywalling-remote-streaming-to-tvs-beginning-with-its-roku-app-160535590.html)
  - Prices rose by up to 75% at the same time — [AlternativeTo, Mar 2025](https://alternativeto.net/news/2025/3/plex-raises-subscription-prices-up-to-75-and-locks-remote-streaming-behind-a-paywall)
  - The requirement extends to third-party apps such as Infuse (third-party source) — [JellyWatch](https://jellywatch.app/blog/plex-remote-streaming-paywall-infuse-third-party-apps-jellyfin-options-2026)
  - Users route around it with Tailscale/VPNs — [XDA](https://www.xda-developers.com/i-still-stream-my-plex-server-remotely-for-free-bypass-and-its-all-thanks-to-this-vpn/)
- **Lifetime Plex Pass:**
  - Rose from $249.99 to $749.99, effective 1 Jul 2026 (announced May 2026), with a new 5-year plan at $249.99. Monthly and annual prices were unchanged, and Plex said it had considered ending lifetime altogether — [Plex blog](https://www.plex.tv/blog/new-lifetime-plex-pass-pricing/); [9to5Mac, 19 May 2026](https://9to5mac.com/2026/05/19/plex-increasing-lifetime-plex-pass-cost-to-whopping-750/)
  - AppleInsider's headline called the increase absurd for a product used to watch media you already own (opinion) — [AppleInsider](https://appleinsider.com/articles/26/05/19/ludicrous-plex-lifetime-pass-increase-to-74999-is-too-expensive-for-watching-your-owned-media)
  - The previous jump, from $119.99 to $249.99 in April 2025, is dated and superseded — [How-To Geek](https://www.howtogeek.com/plex-is-tripling-the-price-of-its-lifetime-passand-hinting-it-might-disappear-forever/)
- **Desktop users** fear any new interface that removes features or adds clunky navigation. They point to Plex's Report system, ads in Discovery and reduced customisation as reasons to keep the old app — [Plex forum, Jan 2026](https://forums.plex.tv/t/are-the-desktop-apps-dead/935518)

#### Infuse
- **Pro price history:** $9.99/year and $74.99 lifetime in 2021 (dated) — [9to5Mac, 5 May 2021](https://9to5mac.com/2021/05/05/infuse-7/). By December 2026: $1.99/month, $16.99/year, $99.99 lifetime — [Firecore: Infuse](https://firecore.com/infuse)
- **Regional and storefront prices differ:** one App Store listing shows yearly at US$12.99 — [App Store listing](https://apps.apple.com/na/app/infuse/id1136220934?platform=mac). Australia lists lifetime at A$149.99 — [App Store AU](https://apps.apple.com/au/app/infuse/id1136220934)
- **Library app, not just a player:** an AlternativeTo commenter frames Infuse as a library manager like Plex or Kodi, unlike VLC — [AlternativeTo: Infuse](https://alternativeto.net/software/infuse)
- Mac-specific complaints appear in Section 2 (Dolby Vision profile 5 colours, XDR tone mapping, external displays) and Section 1 (fix-match reverting; no drive name for offline files).

#### IINA
- Praise:
  - An AlternativeTo commenter rates it the best free media player for macOS, often compared favourably with VLC and QuickTime (opinion) — [AlternativeTo: IINA](https://www.alternativeto.net/software/iina/)
  - Commenters say it pre-buffers files better than VLC — [AlternativeTo: IINA](https://www.alternativeto.net/software/iina/)
- **Gaps users file against IINA:**
  - A media library — [#2993](https://github.com/iina/iina/issues/2993)
  - Bookmarks and favourites — [#6121](https://github.com/iina/iina/issues/6121)
  - Multi-track video — [#4999](https://github.com/iina/iina/issues/4999)
  - Default-track control — [#5891](https://github.com/iina/iina/issues/5891)
  - Subtitle persistence — [#5372](https://github.com/iina/iina/issues/5372); [#5629](https://github.com/iina/iina/issues/5629)
  - AI subtitles — [#5967](https://github.com/iina/iina/issues/5967)
  - Dolby Vision profile 5 colours — [#3573](https://github.com/iina/iina/issues/3573)

#### VLC for Mac
- **Versions:** current stable is 3.0.24 (22 Sep 2026) — [Wikipedia: VLC](https://en.wikipedia.org/wiki/VLC_media_player). 3.0.22 (Nov 2025) fixed a macOS playlist drag-and-drop crash and Xvid VideoToolbox decoding — [Linuxiac](https://linuxiac.com/vlc-3-0-22-media-player-released/); [9to5Linux](https://9to5linux.com/vlc-3-0-22-released-with-amd-gpu-frame-rate-doubler-dav1d-all-layers-option)
- **VLC 4.0** (new interface and media library) has no stable release; the 4.0 milestone still lists macOS interface crashes and library bugs — [VideoLAN GitLab](https://code.videolan.org/videolan/vlc/-/milestones/103)
- **Demand for a redesigned VLC:**
  - An unofficial "VLC Redesign" based on 4.0-dev and a community design (CC BY 4.0) exists; its macOS build isn't signed by Apple — [GitHub: vlc-redesign](https://github.com/KuchiSofts/vlc-redesign)
  - A vendor ships "MacLC", an open-source VLC-4-engine player with a rebuilt native AppKit interface for Apple-silicon Macs on macOS 26+ (vendor claim) — [Hazen Studio](https://www.hazenstudio.com/maclc/blog/vlc-4-release-date/); [Hazen Studio](https://www.hazenstudio.com/maclc/blog/how-to-play-mkv-on-mac/)
- **Position:** AlternativeTo lists VLC (free, open source) as the top alternative to both IINA and Infuse — [AlternativeTo: IINA alternatives](https://www.alternativeto.net/software/iina/); [AlternativeTo: Infuse alternatives](https://alternativeto.net/software/infuse)

#### QuickTime Player
- Still can't open MKV on macOS Tahoe, because macOS has no Matroska demuxer. Perian is long obsolete (third-party, consistent sources) — [FavTray](https://favtray.com/blog/quicktime-player-mac); [Hazen Studio](https://www.hazenstudio.com/maclc/blog/how-to-play-mkv-on-mac/)
- Users still reach for it for Dolby Vision after remuxing to MP4 — [Firecore community](https://community.firecore.com/t/dolby-vision-on-macos/26064)

#### Jellyfin, Movist, Elmedia, VidHub
- **Jellyfin on Mac:** frustration centres on client availability (Swiftfin iPad-only on Mac; no stable Jellyfin Desktop) and offline-drive deletions — see Section 1 sources.
- **Movist Pro:** 98% rating from 1,016 Setapp ratings (platform metric); one Setapp reviewer said the app stopped opening after an update — [Setapp: Movist Pro](https://setapp.com/apps/movist-pro)
- **VidHub:** reviewers praise fast media-server browsing and a fair lifetime price. They criticise:
  - An interface that needs substantial polish to compete with Infuse (the developer replied they are working on it).
  - Forced auto-resume.
  - No playlist creation.
  - Source: [App Store: VidHub](https://apps.apple.com/us/app/vidhub-video-library-player/id1659622164?mt=12)

### Inferences
- **Users punish loss of agency more than lack of features.** Plex's backlash centres on forced navigation changes with no opt-out, buried personal libraries and price moves. Plex's partial reversal shows the community can force change, and that a "your library first" promise is a strong positioning line.
- **There is room for a free, open-source player with a library.** Paid lifetime options have moved upmarket (Plex $749.99; Infuse $99.99), and Trakt has tightened its free tier.
- **"Dated" is VLC's identity problem on Mac,** not capability. Third parties are already re-skinning the VLC engine for Mac, which confirms the appetite.

### Gaps
- No Reddit data (r/macapps, r/PleX, r/jellyfin, r/infuse, r/mpv) could be retrieved. MacRumors' Infuse-for-macOS thread returned 403.
- I found no direct sentiment data on Infuse's subscription model.
- I couldn't access the "Plex is rewriting its apps from scratch" story (Yahoo, 403); its scope and date are unknown.
- Plex's September 2025 security incident and its account-requirement complaints were not researched in this round.

---

## 5. Business models and prices (and how free apps ask for donations)

### Takeaway
The market splits three ways:
- **Free/open-source players funded by donations:** IINA, VLC, Kodi, Jellyfin.
- **Freemium with Pro tiers:** Infuse (subscription or lifetime, with Dolby Vision/Atmos/cloud behind Pro); Elmedia and Movist (one-time upgrades); VidHub and SenPlayer (cheap per-platform lifetime options).
- **Platform subscriptions:** Plex Pass (lifetime now $749.99); Emby Premiere.

Free projects ask for donations quietly, with a website donate page, GitHub Sponsors or Liberapay. IINA's lead developer openly states that he pays running costs personally.

### Cited Findings

| App | Model | Prices (as of Dec 2026 unless dated) | Source |
|---|---|---|---|
| Infuse | Freemium; Pro unlocks extra formats, lossless 24-bit audio, AirPlay/Google Cast, Dolby Vision and Atmos, trailers, cloud streaming, future major versions | $1.99/month, $16.99/year, $99.99 lifetime; 7-day trial (US$12.99/year on one storefront; A$149.99 lifetime in AU) | [Firecore](https://firecore.com/infuse); [App Store](https://apps.apple.com/na/app/infuse/id1136220934?platform=mac); [App Store AU](https://apps.apple.com/au/app/infuse/id1136220934) |
| Plex | Free server/clients; Plex Pass; Remote Watch Pass | Pass ~$6.99/month and ~$69.99/year since 29 Apr 2025; Remote Watch Pass $1.99/month or $19.99/year; lifetime $749.99 from 1 Jul 2026; 5-year plan $249.99 | [Plex blog](https://www.plex.tv/blog/new-lifetime-plex-pass-pricing/); [AlternativeTo](https://alternativeto.net/news/2025/3/plex-raises-subscription-prices-up-to-75-and-locks-remote-streaming-behind-a-paywall); [Sportskeeda](https://tech.sportskeeda.com/televisions-audio-systems/news-plex-ends-free-remote-movie-streaming-locks-behind-paywall) |
| Emby | Emby Premiere subscription/lifetime; per-platform unlock | Third-party: $4.99/month, $54/year, $119 lifetime. Mac App Store in-app: $6.99/month; "Unlock Playback" $4.99 | [JellyWatch](https://jellywatch.app/blog/emby-premiere-pricing-cost-2026); [App Store](https://apps.apple.com/us/app/emby/id992180193?platform=mac) |
| Jellyfin | Free, open source; donations | Free; Open Collective page | [Open Collective: Jellyfin](https://opencollective.com/jellyfin) |
| IINA | Free, open source; donations | GitHub Sponsors (tiers and custom monthly amounts); Liberapay | [GitHub Sponsors](https://github.com/sponsors/iina); [Liberapay](https://ga.liberapay.com/iina_app) |
| VLC | Free, open source; non-profit VideoLAN (French law) | Donations by card, Apple Pay, Google Pay, SEPA or PayPal, no minimum; `funding.json` added to the site in Mar 2026 | [VideoLAN contribute](https://images.videolan.org/contribute.html); [VideoLAN mailing list](https://mailman.videolan.org/pipermail/www-doc/2026-March/008766.html) |
| Kodi | Free, open source | Free | [kodi.tv](https://kodi.tv/download/macos/) |
| Movist Pro | One-time licence (plus Setapp) | $17.99 per person, after a price rise on 15 Aug 2026 (per a competitor's comparison); 7-day trial reported; App Store buyers get a discounted upgrade | [Stoic comparison (competitor)](https://www.stoicplayer.com/blog/movist-pro-vs-stoic-mac); [Movist Pro site](https://movistprime.com/); [Setapp](https://setapp.com/apps/movist-pro) |
| Elmedia Player | Free + one-time PRO (casting, downloader, frame capture, colour correction) | PRO from about $19.99 (older pages $19.95); editions differ between direct download and Mac App Store | [Elmedia Player](https://elmediaplayer.com/) |
| VidHub | Free with in-app purchases | Monthly VIP $1.49; Yearly VIP $9.99; Lifetime VIP $25.99; Lifetime $39.99; single-platform lifetime (e.g. Mac) $14.99 | [App Store](https://apps.apple.com/us/app/vidhub-video-library-player/id1659622164?mt=12) |
| SenPlayer | Free + Pro | Pro from $9.99 one-time per platform (third-party) | [Project Exia](https://projectexia.com/guides/video-players-iphone-apple-tv/) |
| Stoic (new, Sept 2026) | Paid one-time | $14.99, covers up to 3 Macs (vendor) | [Stoic](https://www.stoicplayer.com/) |
| Trakt (sync service) | Free tier + VIP | VIP doubled from $30 to $60/year in 2025 | [AlternativeTo](https://alternativeto.net/news/2025/2/trakt-tv-has-set-stricter-limits-for-free-users-and-raised-vip-subscription-prices-by-100-/) |

- **How free apps ask for donations:**
  - IINA's sponsor page explains concrete monthly costs (certificate, domain, hosting) paid personally by the developer — [GitHub Sponsors: IINA](https://github.com/sponsors/iina)
  - IINA's release blog ends with a Donate link and highlights that the site has no ads or tracking — [IINA blog](https://iina.io/blog/150-release/)
  - A user donated right after maintainers resolved a privacy concern — [GitHub #6429](https://github.com/iina/iina/discussions/6429)
  - VideoLAN offers many payment methods with no minimum, and publishes a machine-readable `funding.json` — [VideoLAN](https://images.videolan.org/contribute.html); [VideoLAN mailing list](https://mailman.videolan.org/pipermail/www-doc/2026-March/008766.html)

### Inferences
- **Price anchors a free player competes against:** Plex lifetime $749.99, Infuse $99.99 lifetime or $16.99/year, Movist about $18, Elmedia about $20, Stoic $15.
- **What paid apps gate is exactly what "plays right" means to users:** Infuse puts Dolby Vision and Atmos behind Pro. A free player that does these correctly removes the main reason to pay.
- **Donations work best when tied to transparency and trust:** stated costs, no tracking, quick responses to privacy concerns. Nagging was not observed in the successful models.

### Gaps
- nPlayer's current Mac price, Outplayer pricing, and Kodi's donation channels were not verified.
- Emby's first-party price page was not fetched, so there is a conflict between third-party and App Store prices.
- Movist Pro's price comes only from a competitor's page.

---

## 6. Gap analysis: what no Mac app does well today

### Takeaway
No Mac app combines all six of the following:
- A native, modern Mac interface.
- A server-less library built from local folders and external drives.
- Robust offline-drive behaviour.
- Correct HDR and Dolby Vision on Apple silicon, with honest indicators.
- A complete subtitle workflow (search, persistence, sync, ASS/anime fidelity, dual subtitles).
- Free use with no account.

Each incumbent covers at most two or three. 2026 entrants (Stoic, MacLC, Kuro, Vista, Frame Player) are attacking HDR and native-UI quality, so the library-plus-subtitles-plus-free combination is the least contested ground.

### Cited Findings
- **Library without a server is rare and imperfect on Mac:**
  - Infuse's Mac library hides which drive a file is on when offline — [Firecore community](https://community.firecore.com/t/show-external-device-name-on-mac/44823)
  - Its corrections aren't portable — [Firecore community](https://community.firecore.com/t/a-few-metadata-issues-with-corrected-movies/17794)
  - TV/episode NFOs are weak — [Firecore community](https://community.firecore.com/t/create-custom-tv-series-using-nfo-xml-files/18882)
  - IINA's library request has been open since 2020 — [IINA #2993](https://github.com/iina/iina/issues/2993)
  - VLC 4's library is unreleased — [VideoLAN GitLab](https://code.videolan.org/videolan/vlc/-/milestones/103)
  - Stoic's library is new, paid and macOS 26+ only — [Stoic](https://www.stoicplayer.com/)
- **Offline drives cause data loss** in server libraries — [Plex forum 766013](https://forums.plex.tv/t/plex-keeps-clearing-entire-tv-shows-library/766013); [Jellyfin #13204](https://github.com/jellyfin/jellyfin/issues/13204); [Jellyfin #12032](https://github.com/jellyfin/jellyfin/issues/12032)
- **Mac clients for server ecosystems are weak:** Swiftfin is "Designed for iPad" — [App Store](https://apps.apple.com/us/app/swiftfin/id1604098728?platform=mac); Jellyfin Desktop is pre-release only — [GitHub](https://github.com/jellyfin/jellyfin-desktop/releases); Plex desktop/HTPC is stagnant with no HDR — [Plex forum](https://forums.plex.tv/t/are-the-desktop-apps-dead/935518)
- **HDR and Dolby Vision failures across players:** IINA Dolby Vision profile 5 — [#3573](https://github.com/iina/iina/issues/3573); VLC tone mapping — [Firecore community](https://community.firecore.com/t/hdr-tone-mapping-apple-tv-issue/45739); Infuse on Mac — [Firecore community](https://community.firecore.com/t/dolby-vision-profile-5-plays-with-wrong-colors-on-macos-but-ok-on-ios-ipados-tvos/34946); external displays get HDR10 only — [Apple](https://support.apple.com/en-md/102205)
- **Subtitle workflow is fragmented:**
  - OpenSubtitles API migration and quotas — [deniz.in](https://deniz.in/opensubtitles-org-xml-rpc-api-shut-down-pushing-third-party-apps-to-migrate)
  - Sync is left to separate utilities — [SubShifter](https://apps.apple.com/app/id1457012736)
  - AI subtitles are left to niche players — [SubX](https://apps.apple.com/us/app/id6747609766)
  - ASS burn-in on Plex — [Plex forum](https://forums.plex.tv/t/ass-subtitles-sometimes-transcode-sometime-burn/653711)
  - IINA persistence requests — [#5372](https://github.com/iina/iina/issues/5372); [#5629](https://github.com/iina/iina/issues/5629)
- **Watched-state sync is fragile:** Trakt caps and the one-app limit — [TROYPOINT](https://troypoint.com/trakt-limits-users-to-one-connection/); [AlternativeTo](https://alternativeto.net/news/2025/2/trakt-tv-has-set-stricter-limits-for-free-users-and-raised-vip-subscription-prices-by-100-/)
- **New HDR-focused Mac players launched in 2026:**
  - Stoic (Sept 2026) — [Stoic](https://www.stoicplayer.com/)
  - Frame Player (GPL, libmpv-based, frame-accurate tools, HDR-preserving frame export; tiny project) — [AlternativeTo](https://alternativeto.net/software/frame-player/about/)
  - Kuro — [App Store](https://apps.apple.com/app/id6782262572)
  - Vidi — [App Store](https://apps.apple.com/us/app/vidi-universal-4k-player/id6755982989?mt=12)

### Inferences

**At-a-glance matrix** (synthesised from the cited findings in Sections 1–5; "n/v" = not verified):

| App (Dec 2026) | Personal library | Needs server/account | Mac-native interface | HDR/Dolby Vision on Mac (documented) | Online subtitles | Cost |
|---|---|---|---|---|---|---|
| Infuse 8.5.12 | Yes (TMDB; movie NFO; extras; versions; Trakt) | No | Shared Apple-platform app (macOS 15+) | Claims profiles 5/8; Mac profile 5 colour and XDR reports | OpenSubtitles (free) | Free core; Pro $16.99/yr or $99.99 lifetime |
| Plex desktop/HTPC | Yes (via server) | Server (account n/v) | Stagnant since 2025 | HDR reportedly never worked on macOS (forum) | Via server | Free locally; Pass for remote; $749.99 lifetime |
| Jellyfin (Swiftfin / Desktop) | Yes (via server) | Server | Swiftfin is an iPad app; Desktop pre-release | n/v | Via server | Free |
| Emby | Yes (via server) | Server | Mac App Store app | n/v | n/v | Premiere / Unlock |
| Kodi 21.3 | Yes (scrapers, NFO) | No | TV-style interface | n/v | Add-ons (n/v) | Free |
| IINA 1.5.1 | No (history only) | No | Yes (strongest in 2026) | HDR yes; profile 5 wrong colours | Built-in providers | Free, donations |
| VLC 3.0.24 | No (4.0 library unreleased) | No | Dated 3.x interface | Tone-mapping complaints | n/v | Free, donations |
| QuickTime | No | No | Yes | Strong for Apple formats; no MKV | No | Bundled |
| Movist Pro | Folder playlists | No | Yes | Tone mapping; praised by some | Not advertised | ~$17.99 |
| Elmedia | Playlists | No | Yes | Not advertised | OpenSubtitles + delay | Free / PRO ~$19.99 |
| VidHub | Yes (TMDB) | No | Shared Apple-platform app | HDR claimed | Online selection | $9.99/yr up to $39.99 lifetime |
| SenPlayer | n/v | No | Shared Apple-platform app | Native Dolby Vision claimed | n/v | Pro from $9.99 |
| Stoic (Sept 2026) | Yes (local) | No | Yes (macOS 26+) | Profiles 5/8 claimed | n/v | $14.99 |

**User-validated gaps no one owns:**
1. **A server-less, free, Mac-native library** that treats external drives as first-class. Users plug and unplug drives; the app should remember volume identity, show "on drive X (disconnected)", keep artwork and watch state, and never purge.
2. **"It just plays right" HDR**, including Dolby Vision profile 5, with an always-available indicator and plain-language external-display caveats.
3. **One place for subtitles:** search with the user's own OpenSubtitles account and visible quota, auto-save next to the file, per-file memory and language rules, manual and automatic sync, libass-quality ASS, dual subtitles, and optional on-device AI generation.
4. **Portable, honest metadata:** read Kodi NFOs and Jellyfin-style IDs and version labels; write corrections to sidecars so fixes survive reinstalls and app changes; never silently revert a manual match.
5. **Watched state you own:** local-first, exportable, optionally mirrored to Trakt or Simkl.
6. **Trust:** no account, no telemetry, no forced redesigns. These are exactly the axes on which Plex lost goodwill and IINA earned it.

### Gaps
- No user-research data (surveys, review mining at scale) quantifies how many users rank library vs HDR vs subtitles first; the ranking above is inferred from the volume and recency of complaints.
- Hands-on verification of each app's 2026 HDR behaviour on specific Macs and displays was outside scope; findings rely on forums and vendor claims.

---

## Implications for a new Mac player

### Takeaway
Combine IINA-grade native interface craft with an Infuse-grade (but portable, server-less, offline-aware) library. Then win on two things incumbents visibly fail at on the Mac: correct HDR/Dolby Vision with honest indicators, and an end-to-end subtitle workflow tuned for anime and foreign-language viewers. Keep it free, account-free and telemetry-free. Plex's backlash and IINA's goodwill show those trust properties are themselves features.

### Cited Findings (evidence behind each recommendation)
- **IINA 1.5 interface elements that were well received:** free resize, docking, compact mode, Liquid Glass toggles, glanceable settings, plugin store — [IINA blog](https://iina.io/blog/150-release/); [AlternativeTo](https://alternativeto.net/news/2026/10/open-source-video-player-iina-1-5-launches-with-biggest-interface-redesign-in-decade/)
- **Regressions after a redesign:** stutter vs 1.4.4 — [GitHub #6429](https://github.com/iina/iina/discussions/6429); interface polish issues — [GitHub #6540](https://github.com/iina/iina/issues/6540)
- **Infuse's 2026 collector features:** extras, intro/credit skip via community databases, original-language artwork, separate metadata/artwork language, multi-version picker, stats HUD, Danmaku, ruby tags — [Firecore release notes](https://firecore.com/releases); [AlternativeTo](https://alternativeto.net/news/2026/3/infuse-8-4-introduces-extras-intro-skipping-home-screen-favorites-and-improved-playback)
- **Portable naming conventions** — [Jellyfin docs](https://jellyfin.org/docs/general/server/media/movies); [PortraMeta](https://github.com/Lumos65535/PortraMeta)
- **Offline-drive failures** — [Plex forum](https://forums.plex.tv/t/plex-keeps-clearing-entire-tv-shows-library/766013); [Jellyfin #13204](https://github.com/jellyfin/jellyfin/issues/13204); [Firecore community](https://community.firecore.com/t/show-external-device-name-on-mac/44823)
- **Plex redesign backlash themes:** no opt-out, buried library, features split into separate apps — [PiunikaWeb](https://piunikaweb.com/2026/05/04/plex-fire-tv-redesign-unusable-users-slam-navigation/); [Yahoo Tech](https://tech.yahoo.com/streaming/articles/plex-reversing-worst-part-controversial-161948998.html); [How-To Geek](https://www.howtogeek.com/plex-photos-music-returning-to-core-app/)
- **Dolby Vision profile 5 fix path** — [IINA #6483](https://github.com/iina/iina/issues/6483)

### Inferences

**Borrow:**
- **From IINA 1.5:**
  - Lockable or free aspect-ratio window; dockable left and right panels; a "Compact Interface" switch; per-element Liquid Glass toggles.
  - Live Text on paused frames; glanceable, single-page settings sections.
  - A plugin store reviewed via pull requests.
  - A public no-ads, no-tracking stance.
- **From Infuse:**
  - Extras from local folders (Jellyfin-style subfolders and suffixes) and Blu-ray folders.
  - Intro/credit/recap skipping via open community databases (TheIntroDB).
  - Separate metadata-language and artwork-language settings, plus original-language artwork; important for anime and world cinema.
  - Bulk mark watched; a multi-version picker; a playback stats HUD; HDR subtitle brightness.
  - Danmaku and ruby-tag support for anime fans.
- **From Jellyfin and Kodi:** read Jellyfin naming (`[imdbid-…]`/`[tmdbid-…]`, `- 1080p` version labels, extras folders) and Kodi NFOs, so collectors who organised with tinyMediaManager-style tools get zero-effort import.
- **From Movist Pro and Elmedia:**
  - Two subtitle tracks on screen at once with independent styling and position (language learners, anime).
  - A subtitle delay control in the player.
  - Per-audio-device output settings.
  - Optional letterbox subtitle placement.
- **From Plex:** the "Unavailable" item state, as a non-destructive default.

**Adapt:**
- **Fix-match:**
  - Inline search across TMDB and TVDB (plus AniDB/AniList for anime).
  - Show why a match was chosen.
  - Honour IDs in names, and never auto-revert manual choices.
  - Write corrections to portable sidecars (NFO), not an opaque database.
  - Never merge different films into "versions" unless IDs match.
- **External drives:**
  - Index by volume identity.
  - Show drive name and status on every item.
  - Keep cached artwork and watch state while offline.
  - Offer "Connect 'Movies 4TB' to play".
  - Make purging an explicit, undoable user action.
- **HDR:**
  - Use a `gpu-next`/libplacebo-class renderer to reshape Dolby Vision profile 5.
  - Drive EDR output by display headroom.
  - Show a persistent badge (Dolby Vision P5/P8, HDR10, HLG, SDR; native EDR or tone-mapped; target nits).
  - Show a one-line explanation when an external display limits Dolby Vision to HDR10.
- **Subtitles:**
  - OpenSubtitles REST signed in with the user's own account, showing the remaining quota.
  - Auto-save downloads next to the video; remember per-file and per-series choices; language-preference rules.
  - Keyboard nudge-sync plus optional audio-based auto-sync.
  - libass rendering for ASS.
  - On-device AI subtitle generation as a plugin, not core.
- **Sync:** keep watched state local-first and exportable. Make Trakt and Simkl optional. Note that free Trakt users get only one connected app, so make the player a good candidate to be that app.
- **Donations:**
  - Place a "Support development" item in About and Settings, plus the website, using GitHub Sponsors, Liberapay or Open Collective.
  - State running costs transparently and publish `funding.json`.
  - No nag screens (inferred from the IINA/VideoLAN pattern).

**Avoid:**
- **Plex-style forced navigation overhauls without an opt-out.** Also avoid burying "my library" behind discovery or streaming content, splitting core features into separate apps, and adding ads or "Discover" clutter.
- **Destructive scans when media is offline** (Plex auto-empty trash, Jellyfin purges).
- **Requiring a server or an account for local files** (the Plex/Jellyfin/Emby model).
- **Gating "plays right" features** such as Dolby Vision and Atmos behind payment (Infuse Pro).
- **Shipping an iPad-port interface on the Mac** (Swiftfin) or a TV-style interface as the main Mac interface (Kodi).
- **Burying critical picture fixes in advanced settings** (VLC's tone-mapping operator).
- **Interface redesigns without frame-pacing regression tests** (IINA 1.5 stutter reports).
- **Any undisclosed outbound network calls,** including from the project website.

**Top opportunities (ranked):**
1. **A free, Mac-native, server-less personal library** for folders and external drives that is offline-aware and never loses metadata or watch state. Nobody owns this.
2. **"It just plays right" on Apple silicon:** correct Dolby Vision profiles 5 and 8 and HDR10/HLG via EDR, with an honest HDR indicator. Free incumbents have documented failures; paid newcomers prove demand.
3. **A complete subtitle workflow for anime and foreign-film fans:** libass ASS, dual subtitles, ruby/Danmaku, OpenSubtitles with the user's own account, persistence, sync tools and optional AI generation.
4. **Collector-grade, portable metadata:** NFO and ID conventions, versions and editions, extras, collections, and a trustworthy fix-match that writes to sidecars.
5. **Trust as a feature:** open source, no account, no telemetry, no forced redesigns, transparent donations. This positions the player against Plex's $749.99 lifetime pass and Infuse's subscription.
- **Competitive watch:** Stoic (paid, Sept 2026, macOS 26+, local library and Dolby Vision), MacLC (open-source VLC-4-engine Mac interface), Frame Player (GPL, libmpv-based), Kuro/Vista/Vidi (HDR-first App Store players), VidHub (cheap cross-platform library). Differentiate on library depth, subtitles, offline-drive robustness and free/open status, not on "HDR player" alone.

### Gaps
- None of these recommendations were validated with the target users (collectors, everyday viewers, anime fans). A short survey or review-mining pass on Reddit, which these tools couldn't reach, would confirm the ranking.
- The legal and API terms for TMDB, TVDB, AniDB and OpenSubtitles use in a free open-source app (API keys, rate limits, attribution) were not researched here.
