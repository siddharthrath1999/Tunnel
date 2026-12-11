# In-playback UX of the major streaming services (Netflix, Prime Video, Apple TV app, Disney+/Hulu, HBO Max, YouTube): state as of 11 December 2026

Reading notes:
- Dates in brackets are when a fact was published or reported. Anything from before 2024, or replaced since, is flagged **(older)** or **(superseded)**.
- **[snippet]** means the claim comes from a search engine's summary of the cited page. The page itself could not be fetched or was not fetched. HBO Max help pages redirect to a geo page, and some publishers returned 403. Treat these claims as lower confidence.
- The web-search budget ran out near the end of the research. Remaining unknowns are listed under each section's Gaps.
- Apple TV+ was renamed "Apple TV" in October 2025 (per the brief). Older Apple sources say "Apple TV+".

---

## 1. Playback controls: layout, what shows on mouse move vs pause, auto-hide, title info, keyboard shortcuts, gestures, full screen and windows

### Takeaway
On web and Mac the common pattern is:
- a bottom transport bar;
- 10-second skip buttons;
- one-letter shortcuts (Space or K, F, M, the arrow keys);
- controls that appear when the pointer moves.

On TV, the 2025–26 trends are:
- fewer on-screen buttons that duplicate remote buttons;
- translucent "Liquid Glass" overlays;
- Netflix moving away from Apple's native tvOS player.

No service publishes its auto-hide delay.

### Cited Findings
**Apple TV app on Mac**
- **When controls appear:** when the pointer moves over the video. — [Apple TV app User Guide for Mac: control playback (guide goes up to macOS Tahoe 26)](https://support.apple.com/guide/tvapp-mac/atv31d6caa7/mac)
- **Controls and their positions** (same guide):
  - Skip Back and Skip Forward move 10 seconds per click.
  - Click the timeline to jump, or drag the playhead.
  - Subtitles and Audio Options buttons are in the lower-right.
  - The Picture in Picture button is in the upper-left.
  - AirPlay and Share buttons are in the control set.
  - Full screen is under View > Enter Full Screen.
  - The page does not mention playback speed, chapters, Up Next, Skip Intro, thumbnail previews or trackpad gestures.
- **Keyboard shortcuts:** — [Apple TV app keyboard shortcuts (Mac)](https://support.apple.com/guide/tvapp-mac/atvc572afcf3/mac)
  - Space plays and pauses.
  - Command-Up and Command-Down change volume.
  - Control-Command-F enters and exits full screen.
  - Option-clicking the green window button switches between a custom and the maximum window size.
  - Command-dragging the resize control shows the window resizing live.
- **(older)** An earlier version of the guide lists Shift-Command-Right and Shift-Command-Left to skip forward and back. **[snippet]** — [Apple TV app shortcuts, guide v1.2](https://support.apple.com/en-asia/guide/tvapp-mac/atvc572afcf3/1.2/mac)

**Apple TV (tvOS 27, Siri Remote)**
- **Basic remote behaviour** — [Apple TV 4K User Guide (tvOS 27): control what's playing](https://support.apple.com/guide/tv/atvb120650e1/tvos):
  - Show controls by resting a finger on the clickpad or pressing up on the ring. Back or Menu hides them.
  - Clicking the centre, or the Play/Pause button, plays and pauses.
  - Pressing left or right on the ring skips 10 seconds per press.
  - Holding left or right starts continuous rewind or fast-forward. Pressing again cycles 2x → 3x → 4x.
- **tvOS 15 rebuild of the standard AVKit player (2021)** — [WWDC21 session 10191](https://developer.apple.com/videos/play/wwdc2021/10191/):
  - Subtitles and audio language moved into the transport bar to make them easier to find.
  - A Title View above the transport bar shows the title and subtitle from the asset's metadata. It can be hidden with `transportBarIncludesTitleView = false`.
  - An Info tab appears automatically when metadata exists.
  - Apps can add transport-bar items with `transportBarCustomMenuItems`. These accept `UIAction` and `UIMenu`, with one level of nesting.
  - Apps can add content tabs with `customInfoViewControllers`.
  - Apple's first best practice is not to add extra gestures to the player.
- **tvOS 26 Liquid Glass controls** (announced 9 Jun 2025, shipped autumn 2025):
  - Playback controls float translucently over the video. Apple says the design keeps the content central while fast-forwarding or rewinding, and while using Control Center actions such as the sleep timer or audio settings. — [Apple Newsroom, 9 Jun 2025](https://www.apple.com/newsroom/2025/06/apple-tv-brings-a-beautiful-redesign-and-enhanced-home-entertainment-experience/); [9to5Mac, 16 Jul 2025](https://9to5mac.com/2025/07/16/apples-tv-app-gets-fresh-design-in-ios-26-and-tvos-26-heres-whats-new/)
  - The look requires Apple TV 4K (2nd generation) or later. — [Apple Newsroom, 9 Jun 2025](https://www.apple.com/newsroom/2025/06/apple-tv-brings-a-beautiful-redesign-and-enhanced-home-entertainment-experience/)
- **Critic's view of the tvOS 26 controls (opinion):** Joe Rosensteel of Six Colors (18 Jun 2025) argues: — [Six Colors](https://sixcolors.com/post/2025/06/tvos-26-brings-minor-additions-and-weird-priorities/)
  - The timeline and playhead are hard to make out when there is motion behind them.
  - Apple dims everything around the controls but not the video seen through them.
  - The timeline should be flat.
  - The release reduces information density.

**Netflix**
- **Official web shortcuts:** — [Netflix Help: keyboard shortcuts](https://help.netflix.com/en/node/24855)
  - Enter or Space: play/pause
  - F: full screen; Esc: exit full screen
  - Left/Right arrow: back/forward 10 s
  - Up/Down arrow: volume
  - M: mute
  - S: Skip Intro
- **Opening the menu:** click or tap the screen on computers and phones; press up or down on TVs; on Apple TV, swipe up or press up. Then choose "Audio & Subtitles" at the top or bottom of the screen. — [Netflix Help: subtitles, captions and audio](https://help.netflix.com/en/node/372)
- **Apple TV app history:**
  - **(older)** In April 2022 Netflix adopted Apple's redesigned tvOS 15 player. — [MacRumors, 14 Apr 2022](https://www.macrumors.com/2022/04/14/netflix-tvos-15-video-player/)
  - In April 2026 Netflix's Apple TV app stopped using tvOS's native player experience. Netflix gave no reason. — [BGR, 13 Apr 2026](https://www.bgr.com/2146676/apple-tv-netflix-app-updated-controversial/)
  - Users lost (same BGR source):
    - the quick "go back and re-hear a line with subtitles" behaviour;
    - Skip Intro and skip buttons in the iPhone remote;
    - the progress bar in the iPhone and Apple Watch Now Playing views.
  - TechRadar covered it under the headline "'Time to unsubscribe'" (only the headline could be fetched). — [TechRadar](https://www.techradar.com/streaming/netflix/time-to-unsubscribe-netflix-made-a-big-change-to-its-apple-tv-app-removing-a-ton-of-useful-functions)
- **TV player test** (from 29 Jul 2026, select users; Netflix will use the data to decide on wider changes) — [What's on Netflix, 29 Jul 2026](https://www.whats-on-netflix.com/news/first-look-netflix-new-tv-video-player-redesign/):
  - On-screen play/pause and back buttons are removed; viewers use the remote's buttons.
  - Icons move to the bottom-left. They were previously split between the top-left, bottom-left and bottom-right.
  - Skip Recap becomes the most prominent icon.
  - Next Episode and settings sit just above a slightly larger scrubber.
  - A single audio / subtitles / subtitle-appearance menu appears as an overlay at the bottom, so it can be used without pausing.
  - For live events already in progress, a prompt offers "start from the beginning" or "jump to live".

**YouTube**
- **Web shortcuts:** — [YouTube Help: keyboard shortcuts](https://support.google.com/youtube/answer/7631406)
  - Play/pause: k, or Space when the seek bar is selected.
  - Seek: Left/Right arrow ±5 s; j/l ±10 s.
  - Frame step while paused: `,` back, `.` forward.
  - Jumps: 0 to the start; 1–9 to 10–90%; Home/End.
  - Speed: `<` and `>`.
  - Volume: Up/Down arrow, ±5%.
  - m mute, f full screen, c captions, i Miniplayer.
  - Shift+N next video, Shift+P previous video.
  - Chapters: Ctrl+←/→ on Windows, ⌥+←/→ on Mac.
  - Shift+? shows the list.
  - On the "new computer experience" you must click the player before shortcuts work.
- **October 2025 redesign** (Android, iOS, web and TV; rolling out globally from the week of 14 Oct 2025) — [9to5Google, 14 Oct 2025](https://9to5google.com/2025/10/14/youtube-video-player-redesign/):
  - Stated goals: a cleaner, more immersive player that covers less of the video.
  - TV layout:
    - video details move to the top-left;
    - channel icon, Description and Subscribe sit at the left, below the progress bar;
    - Like, Dislike, Comments and Save are grouped in a pill;
    - Captions and Settings are at the right;
    - play/pause is a central button.
  - Mobile landscape: most controls move into a pill at the left.
  - A new icon set.
  - A redesigned, less intrusive double-tap-seek animation.
  - Content-specific Like animations.
- **Tests before the rollout:** **[snippet]** — [9to5Google, 10 Jul 2025](https://9to5google.com/2025/07/10/youtube-video-player-redesign-test)
  - first seen in April 2025;
  - the July 2025 web test put each control in its own bubble;
  - a September version put the volume slider back next to play/pause.
- **TV player** (rolling out from 12 Dec 2025) — [9to5Google, 12 Dec 2025](https://9to5google.com/2025/12/12/youtube-redesigned-video-player-for-tvs-20th-birthday/):
  - the title moves to the top-left and a Description button replaces the old details overlay;
  - real on-screen play/pause and skip controls are added;
  - Subscribe is always visible;
  - live sports offer multiview.
  - The author's complaint: pressing left or right on the remote now opens the controls instead of skipping, a habit users have to unlearn.

**Disney+**
- **Player layout:** — [Disney+ Help: player controls and settings](https://help.disneyplus.com/article/disneyplus-player-controls)
  - On mobile and web, ±10 s buttons sit either side of Play/Pause. They may be missing for live content.
  - On desktop and TV devices, Restart and Next Episode sit either side of Play.
  - An Audio & Subtitles control sets audio language and subtitles.
  - The gear icon opens Audio Description.
  - Mobile and web have a full-screen icon.

**HBO Max** (branded "Max" from May 2023 — [9to5Mac, 23 May 2023](https://9to5mac.com/2023/05/23/hbo-max-app-tvos-apple-tv/))
- The Skip Intro button fades after a short time. Tapping or clicking the screen brings it back. **[snippet; help page geo-redirected]** — [HBO Max Help: playback options and controls](https://help.hbomax.com/video-options)

**Prime Video**
- X-Ray is at the top-right of the player on web and mobile. On smart TVs it is opened by pressing down on the remote. **[snippet; third-party]** — [Alphr](https://www.alphr.com/manage-subtitles-amazon-prime-video-all-major-devices/)

**How long people pause**
- Disney+ Hotstar (India) said users pause 4–5 times a day and more than 90% of pauses last under 10 seconds. It gave this as its reason for pause ads. **[snippet]** — [Inc42](https://inc42.com/buzz/disney-hotstar-brings-in-pause-ads-feature-for-its-connected-tv-feed)

### Inferences
- 10 seconds is the standard skip (Netflix, Apple, Disney+). YouTube's two levels (5 s on the arrows, 10 s on J/L) work well on a keyboard. Netflix's Skip Intro also began as a proposal for general 10-second skip buttons (Section 3).
- TV redesigns disagree:
  - Netflix's 2026 test removes on-screen play/pause because the remote has one.
  - YouTube's December 2025 TV redesign adds one.
  - A pointer-driven Mac player needs visible targets either way.
- The "invisible controls" direction (Liquid Glass) trades legibility for immersion. Critics focused on timeline legibility, not on the buttons.
- Most pauses are short (Hotstar data). Heavy overlays shown the instant someone pauses, whether ads or info cards, interrupt quick pause-and-resume.

### Gaps
- No service documents its auto-hide delay. That needs hands-on measurement.
- Netflix's web player layout is not in Netflix's help pages and was not verified here. This includes where the title and episode label sit, and the dimmed title/synopsis overlay many users see after a long pause.
- No official keyboard-shortcut list was found for the Prime Video, Disney+ or HBO Max web players.
- Services don't document trackpad or mouse gestures (double-click for full screen, scroll for volume, swipe to seek). The only evidence is negative: YouTube's new web player removed scroll-wheel volume (Section 8).
- No source covers whether the Mac TV app on macOS 26/27 adopted Liquid Glass playback controls. 9to5Mac's TV-app design article covers only iOS and tvOS.

---

## 2. Scrubbing: trick-play thumbnails, chapters, "Most replayed", seek increments, fine scrubbing, tvOS and Mac TV app

### Takeaway
Scrub thumbnails are rendered ahead of time at fixed intervals. They are delivered in one of four ways:
- a single binary index file per title (Roku's BIF);
- HLS I-frame or Image playlists;
- DASH thumbnail tiles;
- on the web, sprite sheets indexed by WebVTT.

Apple's HLS authoring spec requires I-frame playlists for trick play. Beyond thumbnails:
- YouTube adds a "Most replayed" heatmap, chapters and AI "Jump ahead".
- Apple adds jog-wheel fine scrubbing and "Back cancels the scrub".
- Netflix's own trick-play pipeline is not publicly documented.

### Cited Findings
**Formats and how they are generated**
- **BIF (Base Index Frames) basics:** Roku documents the format and supplies a command-line tool for Mac, Linux and Windows. Values are little-endian, and the current format version is 0. **[snippet]** — [Roku: BIF file creation](https://developer.roku.com/dev/docs/bif-file-creation)
- **Roku's sizing guidance:** **[snippet]** — [Roku: HLS and DASH](https://developer.roku.com/dev/docs/hls-and-dash); [Roku: BIF file creation](https://developer.roku.com/dev/docs/bif-file-creation)
  - Its example uses ffmpeg to grab one frame every 10 s at 320×240.
  - Roku recommends source thumbnails about 308 px wide as the best quality/performance balance.
- **Roku certification and current preferences:** **[snippet]** — [Roku: Trick mode](https://developer.roku.com/dev/docs/trick-mode); [Roku: HLS and DASH](https://developer.roku.com/dev/docs/hls-and-dash)
  - Apps must show trick-play thumbnails for on-demand content longer than 15 minutes.
  - Since Roku OS 9.3, standard DASH and HLS thumbnail tiles are accepted and now recommended.
  - Apps with server-side ad insertion should use only standard tiles, because BIF thumbnails can fall out of sync.
  - If both BIF and standard tiles are supplied, BIF wins.
  - Time-based trick mode is used only when there is no scene information at all.
- **Apple's I-frame rule:** the HLS spec itself doesn't require I-frame playlists, but Apple's authoring spec does, because they improve the experience (WWDC 2016). **[snippet]** — [WWDC16 session 510](https://developer.apple.com/videos/play/wwdc2016/510)
- **Apple's trick-play rate:** the spec's appendix gives a bitrate formula for I-frame renditions and says the player aims to deliver about 8 frames per second during trick play. **[snippet]** — [HLS Authoring Spec appendixes](https://developer.apple.com/documentation/http-live-streaming/hls-authoring-specification-for-apple-devices-appendixes)
- **HLS Image Media Playlists:** a Roku-originated spec, supported as trick-play tracks by AWS Elemental MediaLive. **[snippet]** — [AWS MediaLive docs](https://docs.aws.amazon.com/medialive/latest/ug/trick-play-roku.html)
- **Web approach:** a sprite sheet plus WebVTT cues that point to `#xywh` rectangles inside it. **[snippet]** — [Video.js docs](https://videojs.org/docs/framework/html/how-to/show-timeline-thumbnail-previews); [Mux docs](https://www.mux.com/docs/guides/create-timeline-hover-previews)
- **YouTube storyboards:**
  - YouTube serves "storyboards": sprites holding x×y preview thumbnails. **[snippet]** — [Invidious commit](https://git.linux.ucla.edu/lug/invidious/commit/6d92775ab546969230366b5bddbe51d36f73e7c7)
  - **(older, possibly outdated)** One account says 100 thumbnails per video in a 10×10 grid. **[snippet]** — [Labnol](https://labnol.org/internet/youtube-video-thumbnails/20708)
- **Netflix:** no Netflix source on its trick-play format was found. An unofficial study note claims sprite sheets turn about 720 requests (a 2-hour film at 10-s spacing) into one. **[snippet; not authoritative]** — [study notes page](https://im-rajat.github.io/Notes/Interviews/Interview-Questions/System-Design/html/netflix-hover-explained.html)

**YouTube timeline features**
- **Most Replayed, and related player updates (May 2022)** — [TechCrunch, 18 May 2022](https://techcrunch.com/2022/05/18/youtubes-player-gains-new-features-including-most-replayed-video-chapters-single-loop-and-more):
  - Most Replayed is a subtle grey graph over the red progress bar while scrubbing. Higher means replayed more often.
  - The scrub thumbnail labels "Most replayed" sections.
  - It was opened to all users on desktop, iOS and Android.
  - Chapters (launched May 2020) were extended to smart TVs and consoles.
  - Auto-generated chapters had been added to about 20 million videos.
  - Single-video loop was added.
  - An experiment for seeking to an exact moment was promised.
- **Jump Ahead (Premium):** **[snippet]** — [9to5Google, 5 May 2024](https://9to5google.com/2024/05/05/youtube-premium-jump-ahead/); [Android Headlines, Jul 2025](https://www.androidheadlines.com/2025/07/youtube-on-tv-now-lets-you-instantly-skip-to-the-good-stuff.html)
  - It combines watch data and AI to find where viewers usually skip to, drawing on the Most Replayed data.
  - After a double-tap +10 s, a pill appears at the bottom-right for a few seconds.
  - It reached TV in July 2025.
  - Users say it often lands a second or two before a sponsor segment ends. **[snippet]** — [Android Authority](https://www.androidauthority.com/youtube-premium-hidden-way-skip-in-video-sponsors-how-to-use-it-3650815/)
- **Seek and frame-step keys:** ±5 s arrows, ±10 s J/L, frame step with `,` and `.`, 10% jumps on 1–9, and chapter jumps with ⌥←/→ on Mac. — [YouTube Help](https://support.google.com/youtube/answer/7631406)

**Apple tvOS and Mac**
- **Scrubbing on tvOS:** pause, swipe left or right on the clickpad, then press Play at the new spot. Back or Menu cancels and returns to the original position. — [Apple TV 4K User Guide (tvOS 27)](https://support.apple.com/guide/tv/atvb120650e1/tvos)
- **Fine scrubbing (2nd-gen Siri Remote):** circling a finger around the clickpad ring gives finer control. **[snippet]** — [Apple Support HT210525](https://support.apple.com/HT210525); [MacRumors how-to](https://www.macrumors.com/how-to/scrub-through-video-new-siri-remote-2nd-gen/)
- **(older, 2021)** The circular gesture didn't work everywhere; MacRumors singled out Disney+. — [MacRumors how-to](https://www.macrumors.com/how-to/scrub-through-video-new-siri-remote-2nd-gen/); [AppleInsider, 23 May 2021](https://appleinsider.com/articles/21/05/23/new-siri-remote-touch-behavior-inconsistent-cause-unknown) **[snippet]**
- **Clickpad setting:** "Click and Touch" or "Click Only". **[snippet]** — [MacRumors](https://www.macrumors.com/how-to/apple-tv-customize-clickpad-new-siri-remote/)
- **Chapters in AVKit:** the tvOS player shows a Chapters tab when the item supplies `navigationMarkerGroups`. — [WWDC21 session 10191](https://developer.apple.com/videos/play/wwdc2021/10191/)
- **Mac TV app:** you scrub by clicking the timeline or dragging the playhead. The help page doesn't mention thumbnail previews. — [Apple Mac TV app guide](https://support.apple.com/guide/tvapp-mac/atv31d6caa7/mac)

**Other services**
- Netflix's 2026 TV test has a slightly larger scrubber, and shows chapters for podcasts on TVs. — [What's on Netflix, 29 Jul 2026](https://www.whats-on-netflix.com/news/first-look-netflix-new-tv-video-player-redesign/)
- Prime Video's live NBA coverage brings back Key Moments and Rapid Recap for its second season (Oct 2026). **[snippet]** — [Sports Video Group, 23 Oct 2026](https://www.sportsvideo.org/2026/10/23/prime-video-tips-off-second-nba-season-with-ai-driven-prime-360-photorealistic-virtual-camera-system/)

### Inferences
- BIF's core idea is still the simplest design for local files: one file per title with an index plus JPEGs at a fixed interval. Roku's move to standard tiles is driven by streaming and ad-insertion problems that don't apply to local files.
- Apple's target of about 8 frames per second while scrubbing suggests: show cached keyframes or thumbnails during fast scrubs, and decode the real frame when scrubbing slowly or paused.
- Three precision features fit together:
  - "Back cancels the scrub and returns you" (tvOS);
  - frame stepping (YouTube);
  - chapter jumping (YouTube ⌥←/→, AVKit Chapters tab).
- Most Replayed and Jump Ahead rely on crowd data. A single-user local library has none, so the timeline would show detected segments instead (intro, recap, credits, chapters).

### Gaps
- Netflix's trick-play format, interval and resolution on web, Mac Safari or TV are not publicly documented. The claim that Netflix invented BIF is unverified.
- Not verified: whether the Mac TV app shows hover or scrub thumbnails, and whether it shows chapter marks for iTunes Store films.
- Not verified in this session: YouTube's mobile "precise seeking" gesture details; how Prime Video, Disney+ and HBO Max lay out their scrub thumbnails on web.

---

## 3. Skip Intro, Skip Recap, Skip Credits: when the button appears, for how long, auto-skip, and how the timestamps are made

### Takeaway
Every major service offers Skip Intro and usually Skip Recap. Skip Credits is less consistent. The common design:
- the button appears only during the segment;
- one click;
- it fades after about 5–10 s but can be called back.

No first-party auto-skip setting was found for any of the six services. Amazon is the only service with published research on detecting these segments. It treats detection as an ML problem: audio and visual features, sequence labelling. Netflix has not said how its timestamps are made.

### Cited Findings
**Netflix (primary source)** — [Netflix: "Looking back on the origin of Skip Intro five years later" (published 2022)](https://about.netflix.com/en/news/looking-back-on-the-origin-of-skip-intro-five-years-later)
- The idea began as general skip-forward and skip-back buttons in 10-second steps. The team found few good reasons to skip forward other than opening credits, so they built a single-purpose button.
- Research found members manually skipped ahead in the first five minutes about 15% of the time.
- Names tested: "Jump Past Credits", "Skip Credits", "Jump Ahead", "Skip Intro" and "Skip". "Skip Intro" performed best.
- Rollout:
  - first tested on 250 series (no films) in the US, UK and Canada, on web first;
  - TVs in August 2017;
  - mobile in May 2018.
- Design rules: the button appears only when needed, works with one click, and the "S" key skips while it is visible.
- Usage: about 136 million presses a day, saving members a combined 195 years of time.

**HBO Max** **[snippet; help pages geo-redirected]** — [HBO Max Help: playback options and controls](https://help.hbomax.com/video-options)
- Skip Intro jumps to the last second of the intro.
- How long the button stays visible conflicts between help pages: one says 10 s, another says 5–7 s.
- Tapping or clicking the screen brings the button back.
- Skip Intro and Skip Recap don't work on Chromecast, and not every title has them.

**Disney+**
- Skip Credits is inconsistent: it depends on how new the film is and how many post-credit scenes it has. **[snippet]** — [Tom's Guide](https://www.tomsguide.com/uk/opinion/disney-plus-post-credit-scenes-in-movies)

**Netflix 2026 TV test**
- Skip Recap was promoted to the most prominent icon. — [What's on Netflix, 29 Jul 2026](https://www.whats-on-netflix.com/news/first-look-netflix-new-tv-video-player-redesign/)

**Apple platform API**
- tvOS 15 added "contextual actions" to `AVPlayerViewController` for things like Skip Intro or Recap. — [WWDC21 session 10191](https://developer.apple.com/videos/play/wwdc2021/10191/)
  - Apps pass one or more `UIAction`s to `contextualActions`.
  - Apps decide when to show them using periodic or boundary time observers.
  - Setting the property to an empty array hides them.
  - Using them works with the focus system and keeps the app's Now Playing status.
- Apple describes contextual actions as buttons like "Skip intro" or "Play next episode", with a title and optional image. **[snippet]** — [WWDC23 session 10070](https://developer.apple.com/videos/play/wwdc2023/10070)

**YouTube**
- The nearest equivalent is the Jump Ahead pill, shown for a few seconds after a double-tap skip (Section 2).

**How timestamps are made**
- **Netflix:** it has not published its method. The available accounts are community speculation, mostly suggesting manual tagging. **[snippet; speculation, not fact]** — [Blind thread](https://www.teamblind.com/post/how-does-netflix-know-when-to-render-the-skip-opening-and-play-next-episode-buttons-what-is-the-logic-behind-it-ktbsvbjj); [Medium teardown](https://medium.com/swlh/feature-teardown-netflixs-skip-intro-15cac114a136)
- **Prime Video / Amazon research (WACV 2021)** by Hao, Chettiar, Cheung, Germano and Hamid — [Amazon Science: "Intro and recap detection for movies and TV series"](https://www.amazon.science/publications/intro-and-recap-detection-for-movies-and-tv-series):
  - Argues that offering skip across a whole catalogue requires automating detection.
  - Treats intro and recap detection as supervised sequence labelling.
  - Uses CNNs to extract visual and audio features, fuses them with a bidirectional LSTM, and labels intro and recap jointly with a CRF.
  - The paper's supplementary material reports that recaps cluster around 40 s, while intro lengths vary much more. **[snippet]** — [WACV 2021 supplementary PDF](https://openaccess.thecvf.com/content/WACV2021/supplemental/Hao_Intro_and_Recap_WACV_2021_supplemental.pdf)
- **Off-the-shelf tools:**
  - AWS Rekognition's segment detection (shots, black frames, end credits and similar) is promoted for "Next Episode" and "Skip Intro" markers. **[snippet]** — [AWS Rekognition: segment detection](https://docs.aws.amazon.com/rekognition/latest/dg/segments.html)
  - A 2025 academic approach detects intros and credits using CLIP image features with multi-head attention. **[only title and abstract seen]** — [arXiv 2504.09738](https://arxiv.org/html/2504.09738v1)
- **Plex, the closest analogue for a personal local library:** **[snippet]**
  - Intro markers are stored as intro-type entries with start and end offsets. Intros that end more than halfway into an episode are not detected. — [Plex: Skip content](https://support.plex.tv/articles/skip-content/)
  - Credits detection uses ML that combines text detection, black frames and other undisclosed signals. — [Plex: Credits detection](https://support.plex.tv/articles/credits-detection/)
  - One user reports credits detection was wrong on every film they had. — [Plex forum](https://forums.plex.tv/t/extremely-disappointed-by-credits-detection/833217)
  - Users ask to adjust markers by hand. — [Plex forum](https://forums.plex.tv/t/manually-adjust-intro-markers/764306)

**Auto-skip**
- Several third-party Chrome extensions auto-skip Netflix intros, for example "Skip Netflix Intro Auto" and "NflxIntroSkip". — [Chrome Web Store listing](https://chrome.google.com/webstore/detail/skip-netflix-intro-auto/ebikgnhocjlfaookhjbgcpipjglacbaa?hl=en)

### Inferences
- Third-party auto-skip extensions exist, and none of the six services offers a first-party auto-skip setting in the sources found. That points to unmet demand: an opt-in "always skip intro for this show" setting would set a new player apart.
- On a remote, the right place for Skip Intro is the contextual-action slot (tvOS). On a Mac, the equivalent is a large pill at the bottom-right with a shortcut key.
- Detection errors are the main risk, especially for credits (Plex complaints). Good UX needs:
  - a confidence threshold;
  - easy manual adjustment;
  - never cutting off scenes that come after the credits.

### Gaps
- Netflix's method for timestamps (manual, automated or hybrid) is not public. No Netflix TechBlog post on intro or credits detection was found.
- How long the button stays visible on Netflix, Prime Video, Disney+ and the Apple TV app is not documented.
- Whether Apple's own TV app shows Skip Intro on Apple TV originals, and for how long, was not verified.

---

## 4. Up Next and post-play: countdown length, handling credits, autoplay settings, "Are you still watching?", binge flows, recaps

### Takeaway
The standard binge flow is:
1. When the credits start, the video shrinks or a "Next Episode" card appears with a countdown. HBO Max documents 10 s; Netflix used 15 s at its 2012 launch.
2. A "Watch Credits" or dismiss option lets you keep watching.
3. Autoplay can be turned off per profile.
4. An idle check interrupts long unattended sessions (Netflix: 3 episodes and 90 minutes on TV).

Prime Video has added AI recaps (text in 2024, video in 2025) as a "previously on" aid for returning viewers.

### Cited Findings
**Netflix**
- **(older, 2012)** Post-Play: when credits roll, the video shrinks and the next episode is previewed. It played automatically after 15 s at launch. Films showed three related titles. **[snippet]** — [TechCrunch, 15 Aug 2012](https://techcrunch.com/2012/08/15/netflix-post-play/)
- Automatic jumping to the next episode later became optional, though the Post-Play screen remains. **[snippet]** — [TechRadar opinion: "Netflix's auto-play feature is the absolute worst"](https://www.techradar.com/opinion/netflixs-auto-play-feature-is-the-absolute-worst)
- **Watch Credits** — [Netflix Help: watch credits](https://help.netflix.com/en/node/114058):
  - Multi-episode shows offer a Watch Credits option at the end of an episode.
  - After a film or a series finale, the credits shrink into a small window next to suggestions; clicking it expands them.
  - Choosing any other option removes Watch Credits. Getting back to the credits then means reopening the title and seeking to the end.
- **Autoplay settings** are per profile, with separate switches:
  - "Autoplay next episode in a series on all devices" on web, "Autoplay next episode" on mobile; it is set on the profile's Playback settings page. — [Netflix Help: autoplay next episode](https://help.netflix.com/en/node/121518)
  - "Autoplay Previews". — [Netflix Help: preview autoplay](https://help.netflix.com/en/node/2102)
  - The next episode doesn't autoplay on mobile networks. **[snippet]** — [Netflix Help: next episode not playing](https://help.netflix.com/en/node/100365)
- **"Are you still watching?"** — [Netflix Help: "Are you still watching?"](https://help.netflix.com/en/node/114059)
  - On TVs and streaming devices it appears after 3 episodes and 90 minutes without interaction.
  - On other devices it appears after 3 episodes in a row without using the player controls.
  - Netflix's reasons: you don't lose your place and don't waste data.
  - The only way to avoid it is turning off next-episode autoplay.
- **Countdown length today:** a 2026 page claims about 5 s. **[snippet; low-quality source, conflicts with the 2012 figure]** — [gcn.com](https://gcn.com/netflix-s-countdown-button-needs-about/22969/)
- The 2026 TV test puts Next Episode just above the scrubber. — [What's on Netflix, 29 Jul 2026](https://www.whats-on-netflix.com/news/first-look-netflix-new-tv-video-player-redesign/)

**HBO Max** **[snippet; help page geo-redirected]** — [HBO Max Help: "How does autoplay work?"](https://help.hbomax.com/dk-en/Answer/Detail/000001251)
- When the credits begin, "Next Episode" appears at the lower right with a 10-second countdown.
- If you dismiss the countdown to watch the credits, the next episode won't start until the current one has completely finished, including any scenes from the next episode.
- **(older, 2021–22)** Autoplay bugs: replaying the same episode, or jumping back to the start. **[snippet]** — [PiunikaWeb bug tracker](https://piunikaweb.com/2022/02/07/hbo-max-bug-tracker-reported-or-officially-acknowledged-issues-pending-improvements-and-development-status/)

**Disney+**
- Autoplay is a per-profile toggle in the profile editor, next to a "background video" toggle. **[snippet; third-party]** — [Android Central](https://androidcentral.com/how-disable-autoplay-and-background-video-disney-plus)
- Autoplay can cut into post-credit scenes, which are common in Marvel and Pixar films. **[snippet]** — [Tom's Guide](https://www.tomsguide.com/uk/opinion/disney-plus-post-credit-scenes-in-movies)

**Prime Video recaps**
- **X-Ray Recaps** (beta from 4 Nov 2024; Fire TV in the US first) — [About Amazon, 4 Nov 2024](https://www.aboutamazon.com/news/entertainment/amazon-prime-video-x-ray-recaps):
  - Generative-AI text summaries of the current episode, the season so far, or the previous season.
  - Personalised up to the exact minute you have reached.
  - Guardrails are applied to avoid spoilers.
  - Opened from the detail page, or from X-Ray during playback.
- **Video Recaps** (beta from 19 Nov 2025; select English-language Prime Originals in the US) — [About Amazon, 19 Nov 2025](https://aboutamazon.com/news/entertainment/ai-plot-summary-video-recaps-prime-video):
  - AI picks key plot points and clips, then adds dialogue snippets, music and an AI voice-over.
  - A recap button appears on the detail page when you move to the next season.

**Apple**
- tvOS 26 added a sleep timer in Control Center; playback stays in view while using it. — [Apple Newsroom, 9 Jun 2025](https://www.apple.com/newsroom/2025/06/apple-tv-brings-a-beautiful-redesign-and-enhanced-home-entertainment-experience/)

### Inferences
- HBO Max's "dismiss means play to the very end" rule is the safest handling of post-credit and next-episode scenes. Netflix's "Watch Credits disappears once you pick something else" is a known trap.
- Netflix's idle-check reasons (place and data) mostly don't apply to local files. A sleep timer or "stop after this episode" is the better fit for a personal player.
- Prime Video's recap features are the high end of binge support. A local player could make a lighter "recap so far" from subtitle text up to the current point (Section 6).

### Gaps
- Countdown lengths are not confirmed for Netflix in 2026, Prime Video, Disney+, YouTube autoplay or the Apple TV app's Up Next.
- How the Apple TV app handles end-of-episode Up Next was not verified.
- Whether Disney+ now holds back Up Next for titles with post-credit scenes: no official source.

---

## 5. Audio and subtitle pickers: combined vs separate, labels, forced subtitles, language memory, where appearance settings live

### Takeaway
Most services now use one combined "Audio & Subtitles" picker:
- Netflix; Disney+; Prime Video;
- Netflix's 2026 TV test also folds subtitle appearance in, as a non-pausing overlay.

Apple's Mac TV app uses two separate buttons (Subtitles, Audio Options). Subtitle appearance settings are scattered:
- on the web account page (Netflix), and only for web (HBO Max);
- in the TV OS's system settings (Apple TV, Roku, Android TV);
- or in the player itself (Disney+ web and TV, Prime Video).

Apple's 2026 answer is a live subtitle-style preview inside the subtitle menu. Netflix's 2025 split of "English" (dialogue only) from "English (CC)" set a new labelling convention.

### Cited Findings
**Netflix**
- **The picker** — [Netflix Help: subtitles, captions and audio](https://help.netflix.com/en/node/372):
  - One entry point, "Audio & Subtitles".
  - "Other" shows all languages.
  - Downloads show the 2 most relevant languages.
  - Titles with SDH (Subtitles for the Deaf and Hard of Hearing) get an SDH badge on the details page.
  - You may see subtitles for foreign-language dialogue even with subtitles off. These are forced narratives.
  - To set your audio-language preference, play a Teens-or-above title for 2–3 minutes and it is saved.
  - Preferences aren't saved for most Kids titles watched from an adult profile.
- **Dialogue-only subtitles** (24 Apr 2025) — [Netflix: "Introducing a new way to experience subtitles"](https://about.netflix.com/en/news/introducing-a-new-way-to-experience-subtitles):
  - Nearly half of all US viewing hours on Netflix have subtitles or captions on.
  - The picker labels "English" (spoken dialogue only) and "English (CC)" (dialogue plus cues like a door slam).
  - The option started with *YOU* season 5 and is planned for all new Netflix originals in every language Netflix offers.
- **(older, 2019–2020)** Over 80% of members used subtitles or captions at least monthly. — [Netflix: player control tests](https://about.netflix.com/en/news/player-control-tests)
- **Subtitle appearance** **[snippet]** — [Netflix Help: change subtitle appearance](https://help.netflix.com/en/node/100267):
  - Web: Account → profile → Subtitle appearance. You can change font, size, shadow and background.
  - TV devices: limited size and style changes from the player during playback, and fewer options than the web.
  - Android: changes apply to that device only.
  - Apple devices: Netflix points to Apple's own subtitle settings.
  - Not available in countries whose primary language is Arabic or Hebrew.
  - TV changes may need a "Reload" before they take effect. **[snippet]** — [Netflix Help: appearance doesn't change](https://help.netflix.com/en/node/116806)
- **2026 TV test:** one menu covers audio, subtitles and subtitle appearance. It appears at the bottom of the screen and works without pausing. — [What's on Netflix, 29 Jul 2026](https://www.whats-on-netflix.com/news/first-look-netflix-new-tv-video-player-redesign/)

**Disney+** — [Disney+ Help: formatting captions and subtitles](https://help.disneyplus.com/article/disneyplus-en-ca-format-captions); [Disney+ Help: player controls](https://help.disneyplus.com/article/disneyplus-player-controls)
- Web: the Audio & Subtitles menu is at the top-right; its gear icon opens Subtitle Styling. Some browsers don't support styling.
- Smart TVs: Audio & Subtitles at the top-right, then Subtitle Styling. Changes save automatically.
- Apple TV, iOS, Android, Fire TV, Xbox and PlayStation: Disney+ uses each device's system caption settings.
- Audio Description is under the gear icon during playback.

**HBO Max** **[snippet; help pages geo-redirected]** — [HBO Max Help: subtitles, captions and audio](https://help.hbomax.com/captions)
- Web: profile → Settings → Subtitle Style sets font, colour, size and opacity. These changes don't carry over to other devices.
- Apple TV, iPhone, Roku and Android TV: system accessibility caption settings.
- Other TVs: the settings cog in the lower left, then Subtitle Style.

**Prime Video**
- **Dialogue Boost labelling:** it appears as audio tracks named "English Dialogue Boost: Medium" and "English Dialogue Boost: High" in the audio and subtitles menu. The detail page shows whether a title has it. — [About Amazon, 18 Apr 2023](https://aboutamazon.com/news/entertainment/prime-video-dialogue-boost)
- **Subtitle styling:** **[snippet; third-party or Amazon help mirror]** — [Beebom](https://beebom.com/enable-customize-subtitles-amazon-prime-video); [Amazon help mirror](https://digprjsurvey.amazon.com/csad/help/node/GMX8J2W8RZSFT7RF)
  - A Subtitles Settings menu, reached from the speech-bubble icon in the player, sets colour, font, size, edges and opacity.
  - Presets (Default plus three others) are edited at amazon.com/cc.
  - Amazon says Roku doesn't support presets; a Roku user disputes this.

**Apple**
- **tvOS Audio Options menu during playback:** Enhance Dialogue (Enhance or Enhance More), Reduce Loud Sounds, and Audio Track. Audio Track lets you turn on audio description (AD) or change language. Dolby Atmos is used by default when supported and can be switched off under Audio Format. — [Apple TV 4K User Guide (tvOS 27): change audio settings](https://support.apple.com/guide/tv/atvba773c3c9/tvos)
- **Mac TV app:** separate Subtitles and Audio Options buttons in the lower-right. For live sports, Audio Options lists tracks such as "TV", "Local Radio [away team, language]" and "Local Radio [home team, language]". — [Apple Mac TV app guide](https://support.apple.com/guide/tvapp-mac/atv31d6caa7/mac)
- **Generated subtitles (WWDC26, iOS 27 and macOS 27)** — [WWDC26 session 256: "Discover generated subtitles and subtitle styles"](https://developer.apple.com/videos/play/wwdc2026/256):
  - They appear in the same Language list as authored subtitles, marked with a sparkle symbol and the word "Translated".
  - Viewers can change subtitle style from that menu, with a live preview of each system style, built-in or custom.
  - APIs: `MACaptionAppearanceCopyProfileIDs`, `AVPlayerLayer.setCaptionPreviewProfileID(_:position:text:)`, `stopShowingCaptionPreview()` and `MACaptionAppearanceSetActiveProfileID`.
  - `AVLegibleMediaOptionsMenuController` adds subtitle selection and style preview to an existing player.
- **Toggling captions is clumsy (opinion):** John Gruber (2024) found toggling captions on Apple TV awkward. He suggests the Control Center remote's CC button, or a triple-click accessibility shortcut. — [Daring Fireball, Mar 2024](https://daringfireball.net/2024/03/quickly_toggling_closed_captions_on_apple_tv) (via [Michael Tsai, 22 Jul 2025](https://mjtsai.com/blog/2025/07/22/apple-tv-captions/))
- **Commenters' requests:** more font and style options, and a dedicated hardware captions button. — [Michael Tsai, 22 Jul 2025](https://mjtsai.com/blog/2025/07/22/apple-tv-captions/)

**YouTube**
- `c` toggles captions. — [YouTube Help](https://support.google.com/youtube/answer/7631406)

### Inferences
- The industry is moving toward one panel that holds audio, subtitles and subtitle style, usable without pausing. Netflix's 2026 test does this, and Apple's 2026 style preview puts styling inside the subtitle menu.
- Appearance settings that live only in the web account page (Netflix) or only on one device (HBO Max web) are a well-known pain point. They confirm that styling belongs in the player.
- "SDH/CC" versus "dialogue only" is now a user-facing distinction, not jargon.
- Apple's sparkle-plus-"Translated" label is a precedent for marking machine-made subtitles: generated, translated, downloaded or auto-synced.

### Gaps
- How audio formats (Atmos, 5.1, stereo) and commentary tracks are labelled in Netflix, Disney+, HBO Max and Prime Video pickers was not verified.
- Forced-subtitle handling is documented only for Netflix's off-state behaviour.
- Cross-title language memory is undocumented for Disney+, HBO Max, Prime Video and YouTube.

---

## 6. Assistive and "smart" features

### Takeaway
Apple leads on passive, automatic help:
- Enhance Dialogue and Reduce Loud Sounds;
- subtitles that switch on when you mute or skip back;
- Siri's "What did she just say?", which rewinds 10 s and turns captions on temporarily;
- InSight;
- in 2026, on-device generated subtitles and sign-language overlays.

Amazon leads on generative AI: Dialogue Boost, X-Ray, AI text and video recaps, and Alexa+ "jump to the scene". Netflix's contributions are dialogue-only subtitles, pitch-corrected speed control and Moments clips (phones and tablets only).

### Cited Findings
**Apple: "What did they say?" and automatic subtitles**
- **Siri:** "What did she just say?" rewinds 10 seconds and temporarily turns on subtitles. Other examples: "Skip forward 90 seconds", "Jump back 10 minutes", "Turn on French subtitles". — [Apple TV 4K User Guide (tvOS 27): Siri playback](https://support.apple.com/guide/tv/atvbd4af2c21/tvos)
  - **(superseded)** Older guides and launch coverage (tvOS 9–12 era) said it rewound 15 seconds. **[snippet]** — [Apple TV User Guide tvOS 12: other things to ask Siri](https://support.apple.com/en-am/guide/tv/atvbb96a3e3f/12.0/tvos)
- **tvOS 18 (released 16 Sep 2024):** subtitles appear automatically when you mute, when you skip back, or when the content's language differs from the device language. — [Apple Newsroom, 16 Sep 2024](https://www.apple.com/newsroom/2024/09/tvos-18-is-now-available/); [Apple Newsroom, 10 Jun 2024](https://www.apple.com/newsroom/2024/06/updates-to-the-home-experience-elevate-entertainment-and-bring-more-convenience/)
  - A reviewer found rewinding keeps subtitles on until playback passes the original point. **[snippet]** — [TechRadar](https://techradar.com/televisions/streaming-devices/apple-gave-subtitles-on-the-apple-tv-a-major-upgrade-with-tvos-18-heres-how)
  - Users praised the skip-back subtitles. — [Reddit r/appletv, via Michael Tsai](https://www.reddit.com/r/appletv/comments/1fovqx2/love_the_subtitles_on_skip_back_feature/)
- **Mac TV app equivalent** — [Apple Mac TV app guide](https://support.apple.com/guide/tvapp-mac/atv31d6caa7/mac):
  - Clicking Skip Back up to three times (10–30 s) turns on subtitles for the part you rewound.
  - Pressing the keyboard Mute key, or dragging volume to zero, mutes and turns subtitles on.

**Apple: audio**
- **Enhance Dialogue:**
  - tvOS 18 (2024) uses machine learning and computational audio for clearer voices. It now works on built-in TV speakers, HDMI speakers, AirPods and Bluetooth devices as well as HomePod. — [Apple Newsroom, 10 Jun 2024](https://www.apple.com/newsroom/2024/06/updates-to-the-home-experience-elevate-entertainment-and-bring-more-convenience/)
  - Levels: Enhance (minimal change to the mix) and Enhance More (may change the original mix). — [Apple TV 4K User Guide (tvOS 27)](https://support.apple.com/guide/tv/atvba773c3c9/tvos)
- **Reduce Loud Sounds:** narrows the dynamic range so loud effects are less jarring. It sits in the same Audio Options menu during playback. — [Apple TV 4K User Guide (tvOS 27)](https://support.apple.com/guide/tv/atvba773c3c9/tvos)
- **Complaint (Nov 2025):** a community thread on tvOS 26 reports Enhance Dialogue missing, with only Reduce Loud Sounds offered. No Apple fix was found. **[snippet]** — [Apple Community](https://discussions.apple.com/thread/256190004)

**Apple: InSight (tvOS 18, 2024)**
- Shows the actors, characters and music on screen in real time for every live-action Apple TV original. — [Apple Newsroom, 10 Jun 2024](https://www.apple.com/newsroom/2024/06/updates-to-the-home-experience-elevate-entertainment-and-bring-more-convenience/)
- Selecting an actor opens their filmography.
- The current song can be added to an Apple Music playlist.
- The same information appears on an iPhone used as a remote.

**Apple: 2026 additions**
- **tvOS 27** (released 14 Sep 2026; release notes 25 Sep) — [MacRumors, 25 Sep 2026](https://www.macrumors.com/2026/09/25/tvos-27-release-notes/):
  - "brings captions to more content";
  - "Transcribed audio" helps viewers follow along when no captions or subtitles are provided;
  - adds systemwide Dynamic Type.
- **Generated subtitles (WWDC26 session 256)** — [WWDC26 session 256](https://developer.apple.com/videos/play/wwdc2026/256):
  - Made live and on-device during playback.
  - Speech transcription: English subtitles from English audio on iOS 27 and macOS 27, also on tvOS and visionOS 27.
  - Translation from existing subtitles: iOS and macOS.
  - Authored subtitles always take priority.
  - Works for HLS live, HLS on-demand and file-based media, including downloads and personal videos.
  - Apps don't need to implement anything: it is automatic in AVKit playback.
  - The session gives no details on timing and sync, and no opt-out.
- **Complaints about auto-subtitles:** iOS 27 auto-captions personal videos. — [MacRumors, 20 May 2026](https://macrumors.com/2026/05/20/ios-27-automatic-captions-for-personal-videos/). Tom's Guide published a guide to turning off iOS 27's auto-subtitles, which it says pop up when clips play in Photos or Safari. **[snippet]** — [Tom's Guide](https://www.tomsguide.com/phones/iphones/how-to-turn-off-ios-27s-automatic-subtitles-that-no-one-asked-for)
- **Sign-language interpretation (from 13 Nov 2026):** — [Apple Newsroom, Nov 2026](https://www.apple.com/newsroom/2026/11/apple-tv-introduces-new-sign-language-interpretation-feature/)
  - Covers ASL (American) and BSL (British Sign Language) on iOS, iPadOS, macOS, tvOS and visionOS 27.2.
  - You enable it in the TV app's settings, then press a Sign Language button while watching.
  - Launch titles: *Being Heumann* and *F1*.
- **Siri AI on Apple TV:** tvOS 27.2.1 (13 Nov 2026) brings it to the 2nd- and 3rd-gen Apple TV 4K. **[seen only as a related item on the MacRumors page; unverified]** — [MacRumors](https://www.macrumors.com/2026/09/25/tvos-27-release-notes/)

**Prime Video**
- **Dialogue Boost** (launched 18 Apr 2023) — [About Amazon, 18 Apr 2023](https://aboutamazon.com/news/entertainment/prime-video-dialogue-boost):
  - AI analyses the original audio, finds where dialogue is hard to hear over music and effects, and isolates and enhances the speech.
  - Two levels, Medium and High, delivered as separate audio tracks.
  - Since expanded to English, Spanish, French, Italian, German, Portuguese and Hindi. **[snippet]** — [About Amazon: AI on Prime Video](https://aboutamazon.com/news/entertainment/artificial-intelligence-prime-video-streaming)
- **X-Ray:** cast, trivia, soundtrack and production details. X-Ray Recaps (2024) are built on it. — [About Amazon, 4 Nov 2024](https://www.aboutamazon.com/news/entertainment/amazon-prime-video-x-ray-recaps)
  - X-Ray Recaps analyse video segments together with subtitles or dialogue.
  - They run on Amazon Bedrock with custom SageMaker models.
- **Alexa+ "Jump to the scene"** (Fire TV, Dec 2025) **[snippet]** — [About Amazon: Fire TV Alexa+ jump to the scene](https://www.aboutamazon.com/news/devices/fire-tv-alexa-plus-jump-to-the-scene); [TechCrunch, 3 Dec 2025](https://techcrunch.com/2025/12/03/amazon-fire-tvs-new-ai-feature-lets-you-jump-to-scenes-by-describing-them-to-alexa/):
  - You describe a moment, an actor or character, or a quote, and Prime Video starts playing there.
  - It covers thousands of films with tens of thousands of indexed scenes; TV shows are planned.
  - It uses visual understanding plus film captions processed through X-Ray.
  - It is built on Bedrock, using models including Amazon Nova and Anthropic Claude.

**Netflix**
- **Dialogue-only subtitles** (Section 5).
- **Playback speed** (Section 7): pitch-corrected, and welcomed by the National Association of the Deaf and the National Federation of the Blind. — [Netflix: player control tests](https://about.netflix.com/en/news/player-control-tests)
- **Moments** — [TechCrunch, 28 Oct 2024](https://techcrunch.com/2024/10/28/netflix-moments-feature-lets-you-save-and-share-clips-from-your-favorite-series); [Netflix Help: Moments](https://help.netflix.com/en/node/210664027435620):
  - Launched 28 Oct 2024 on iOS. Saved scenes go to My Netflix.
  - Phones and tablets only (Android, iPhone, iPad).
  - A 2025 update lets you set start and end points. **[snippet]** — [Netflix Tudum](https://www.netflix.com/tudum/articles/netflix-moments)
  - Up to 2 minutes; not available for live events, trailers or downloads. **[snippet]**

**Audio description**
- Disney+: under the gear icon. — [Disney+ Help](https://help.disneyplus.com/article/disneyplus-player-controls)
- Apple: Audio Track → AD. — [Apple TV 4K User Guide](https://support.apple.com/guide/tv/atvba773c3c9/tvos)

**Why people use subtitles: a reported cause (opinion)**
- Ars Technica attributes hard-to-hear dialogue to more naturalistic, softer performances, and suggests streaming audio compression may contribute; Michael Tsai doubts the compression explanation. — [Michael Tsai, 22 Jul 2025](https://mjtsai.com/blog/2025/07/22/apple-tv-captions/)
- Commenters say streams often carry only a 5.1 mix, so dialogue is faint without a centre speaker. — same source

### Inferences
- The project's planned "What did they say?" feature has close precedents: Siri's command, tvOS skip-back subtitles, and the Mac TV app's skip-back subtitles. What is new is guaranteeing a caption source when none exists, by generating subtitles on-device (Apple is doing this for AVKit in 2026).
- Apple's generated subtitles are "free" only for AVKit/AVPlayer playback. A player with its own engine has to supply its own speech-to-text and caption rendering, and should follow the system caption style profiles (MediaAccessibility) so it looks consistent.
- Amazon's "jump to the scene" works by searching captions plus visual understanding. Searching the dialogue in a local subtitle or transcript track is a cheap version of the same idea.
- Auto-subtitles that switch on uninvited attracted "how to turn this off" articles. Automatic help should be predictable and easy to switch off.

### Gaps
- How InSight is opened during playback (for example, swiping down) was not confirmed in Apple sources fetched here.
- Whether macOS 27's generated subtitles also apply in the Apple TV app on Mac, and how they are labelled there, was not verified.
- Netflix's audio-description labelling and Netflix subtitle-styling options on TV beyond "size and style" were not verified.

---

## 7. Picture-in-picture, mini-players, multiview, playback speed, hidden stats overlays

### Takeaway
- **Picture-in-picture:** first-class in Apple's Mac TV app; via Safari on Mac for Netflix (Chrome is inconsistent); YouTube's equivalent is the Miniplayer (`i`).
- **Multiview:** limited to live sports (Prime Video NBA, YouTube TV app).
- **Speed control:** Netflix offers 0.5–1.5x on web and mobile only (not TV), with pitch correction and a reset for each new title.
- **Stats overlays:** hidden but well known (Netflix Ctrl+Alt+Shift+D; YouTube "Stats for nerds").

### Cited Findings
**Picture-in-picture and mini-players**
- **Mac TV app** — [Apple Mac TV app guide](https://support.apple.com/guide/tvapp-mac/atv31d6caa7/mac):
  - The PiP button is upper-left.
  - The video shrinks to the upper-right corner and can be dragged to another corner or resized from an edge.
  - Hovering shows play/pause, a button to return to the app, and Close.
- **YouTube:** `i` opens the Miniplayer. — [YouTube Help](https://support.google.com/youtube/answer/7631406)
- **Netflix on Mac** runs in the browser. Netflix lists macOS 10.15.5 or later, Safari 14 or later, and Chrome 117 or later. **[snippet]** — [Netflix Help: supported browsers](https://help.netflix.com/en/node/23742)
  - Safari's PiP works with Netflix. One guide reaches it through the playback-speed control. Chrome's PiP support for Netflix is inconsistent. **[snippet]** — [How-To Geek](https://www.howtogeek.com/759804/how-to-watch-picture-in-picture-video-on-mac/)
  - **(older, 2019)** Netflix tested a pop-out player. **[snippet]** — [MacRumors, 21 Jun 2019](https://www.macrumors.com/2019/06/21/netflix-testing-pop-out-player/)
- **(older, 2023)** Max's tvOS app launched with a custom player that had no PiP (detail in Section 8). — [9to5Mac, 23 May 2023](https://9to5mac.com/2023/05/23/hbo-max-app-tvos-apple-tv/)

**Multiview**
- **Prime Video (NBA 2025–26 and 2026–27):** **[snippet]** — [The Streamable](https://thestreamable.com/prime-video-features-ai-2025-nba-season); [Sports Video Group, 30 Sep 2025](https://www.sportsvideo.org/2025/09/30/prime-video-to-open-nba-coverage-with-interactive-broadcast-features)
  - Combines NBA on Prime and League Pass games on most devices, with one main game in a larger window.
  - Requires both Prime Video and NBA League Pass through Prime Video Subscriptions.
- **YouTube TV app:** multiview for live sports, mentioned in the December 2025 TV player coverage. — [9to5Google, 12 Dec 2025](https://9to5google.com/2025/12/12/youtube-redesigned-video-player-for-tvs-20th-birthday/)

**Playback speed**
- **Netflix** — [Netflix: player control tests (2019, updated Jul and Oct 2020)](https://about.netflix.com/en/news/player-control-tests); [Netflix Help: change playback speed](https://help.netflix.com/node/116584):
  - Speeds: 0.5x, 0.75x, 1x, 1.25x and 1.5x.
  - Android from July 2020, iOS from October 2020, plus web. Help pages list web browsers, Android, iPhone and iPad.
  - TVs are deliberately excluded.
  - Pitch is corrected automatically.
  - Speed resets for every new title; Netflix's response to creators' objections.
  - Netflix says surveys found speed control did not change how people perceived content quality.
- **YouTube:** `<` and `>` keys change speed. — [YouTube Help](https://support.google.com/youtube/answer/7631406)

**Hidden stats overlays**
- **Netflix:**
  - Ctrl+Alt+Shift+D on a playback page in a Mac or Windows browser shows session stats: playing bitrate and resolution, frame rate, dropped frames and throughput. **[snippet]** — [Engadget](https://engadget.com/2190982/how-to-see-if-netflix-is-downgrading-your-picture-quality); [Laptop Mag](https://www.laptopmag.com/au/articles/how-to-fix-netflix-lag)
  - **(older)** Ctrl+Alt+Shift+S opens a menu to override bitrate or switch CDN. **[snippet]** — [Laptop Mag](https://www.laptopmag.com/au/articles/how-to-fix-netflix-lag)
- **YouTube "Stats for nerds":** — [YouTube Help: debug info and Stats for nerds](https://support.google.com/youtube/answer/7519898)
  - Desktop: right-click the player. Mobile: a toggle in settings. It also works while casting.
  - YouTube describes it as a troubleshooting aid: device details, video ID, CPN (a playback ID) and bandwidth.
  - Third-party guides list resolution and viewport, codecs, connection speed, buffer health and dropped frames. **[snippet]** — [alanspicer.com](https://alanspicer.com/youtube-stats-for-nerds-explained/)

### Inferences
- A Mac player is expected to provide PiP at the level of Apple's TV app: a button, snapping to corners, resizing, and controls on hover.
- Netflix's speed limits (no TV, reset per title) come from creator politics, not user needs. A personal player can offer wider ranges and remember the speed.
- Power-user stats overlays are a long-standing, well-liked hidden feature. For a player with its own engine, they double as a support and debugging tool.

### Gaps
- Playback-speed availability for Disney+, HBO Max, Prime Video and the Apple TV app on Mac was not verified.
- Multiview in the Apple TV app (sports) was not re-verified in this session.
- No stats overlay was found for Prime Video, Disney+, HBO Max or the Apple TV app.

---

## 8. Redesigns in 2024–2026 and widely criticised patterns

### Takeaway
2024–2026 player changes fall into three groups:
- **Spreading ad formats:** pause ads on every ad-supported tier.
- **Visual refreshes:** Apple's Liquid Glass; YouTube's pill and translucent controls; Netflix's TV homepage and player tests.
- **AI help:** Apple's generated subtitles; Amazon's recaps and scene search.

The most criticised changes:
- custom players that drop OS integrations (HBO Max 2021, Max 2023, Netflix on tvOS 2026);
- pause ads;
- controls that are harder to read or busier (tvOS 26, YouTube 2025);
- settings scattered across devices;
- autoplay and post-play behaviour that steps on content.

### Cited Findings
**Timeline (player-relevant)**
- **2024-04:** YouTube's sidebar layout test (title and comments beside the video) is pulled after a backlash. — [9to5Google, 25 Apr 2024](https://9to5google.com/2024/04/25/youtube-redesign-reverted-backlash/)
- **2024-06 / 2024-09:** tvOS 18: InSight, automatic subtitles, ML Enhance Dialogue on more outputs. — [Apple Newsroom, 16 Sep 2024](https://www.apple.com/newsroom/2024/09/tvos-18-is-now-available/)
- **2024-09:** YouTube rolls out pause ads on TVs. The video shrinks and the ad sits beside it; Premium is exempt. — [9to5Google, 11 Sep 2024](https://9to5google.com/2024/09/11/youtube-pause-ad-tv-update); [Tom's Guide](https://www.tomsguide.com/computing/youtube-pause-ads-now-rolling-out-to-all-devices-after-strong-viewer-response)
- **2024-10:** Netflix Moments. **2024-11:** Prime Video X-Ray Recaps (sources in Section 6).
- **2025-04:** Netflix dialogue-only subtitles (Section 5).
- **2025-05:** Netflix TV homepage redesign, rolling out from 19 May. — [Netflix Help: TV experience update](https://help.netflix.com/en/node/321880164349028); [Netflix Tudum](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)
  - Complaints continued afterwards, under the headline "the new UI is borderline unusable". — [TechRadar](https://techradar.com/streaming/the-new-ui-is-borderline-unusable-netflix-subscribers-are-still-complaining-about-the-app-re-design-and-im-100-percent-with-them)
- **2025-05:** At its upfront, Netflix announces interactive mid-roll ads and pause ads using generative AI. — [heise](https://heise.de/-10384266); [Engadget](https://engadget.com/entertainment/streaming/netflix-has-figured-out-a-way-to-make-ads-even-worse-using-ai-180623064.html)
- **2025-06 → autumn 2025:** tvOS 26 Liquid Glass player, and the Six Colors legibility critique (Section 1).
- **2025-07:** YouTube's bubble-style player test. Jump Ahead reaches TV.
- **2025-08:** Disney announces the standalone Hulu app will be phased out, with Hulu fully integrated into Disney+. — [MacRumors, 6 Aug 2025](https://www.macrumors.com/2025/08/06/disney-merging-disney-plus-hulu/)
- **2025-09-30:** Prime Video interactive pause ads in the US, with options such as "add to cart" or "send to phone". **[snippet]** — [Amazon Ads launch note](https://advertising.amazon.com/resources/whats-new/engage-viewers-with-interactive-pause-ads)
- **2025-10:** Disney+ pause ads launch; Pause+ (billboard, trivia, carousel formats) follows in winter 2025. — [Disney, 4 Jun 2026](https://thewaltdisneycompany.com/news/viewer-first-premium-advertising/)
- **2025-10-14:** YouTube's player redesign rolls out globally.
  - Polls and users said it looks busier.
  - Scrolling on the volume bar to change volume no longer works. **[snippet]** — [Android Authority](https://www.androidauthority.com/youtube-video-player-ui-poll-3607231/)
  - 9to5Google likened the translucency to Liquid Glass.
  - Neowin's headline: "Pointless and bad". — [Neowin](https://www.neowin.net/news/pointless-and-bad-youtubes-new-player-ui-draws-criticism-from-users/)
- **2025-11-19:** Prime Video AI Video Recaps.
- **2025-12:** Alexa+ "jump to the scene" on Fire TV. YouTube's TV player redesign, where left/right now opens the controls instead of skipping.
- **Early 2026:** Disney+ "Ad Selector" (viewers choose which ad to watch). — [Disney, 4 Jun 2026](https://thewaltdisneycompany.com/news/viewer-first-premium-advertising/)
- **2026-04:** Netflix's tvOS app drops Apple's native player controls (Section 1).
- **2026-06:** WWDC26 generated subtitles and subtitle style preview (Sections 5–6).
- **2026-07-29:** Netflix starts its TV player test (Section 1). Wider rollout is unconfirmed as of December 2026.
- **2026-09:**
  - tvOS 27 released.
  - At its first UK upfront, Netflix says pause ads will be sold programmatically through partner ad platforms from October. **[snippet; page returned 403]** — [Advanced Television, 25 Sep 2026](https://www.advanced-television.com/2026/09/25/netflix-rolling-out-pause-ads-expanding-ad-plan-availability/)
- **2026-10:** A new YouTube desktop test moves comments and details into a right-hand sidebar. Reaction is overwhelmingly negative, and some users write uBlock filters to restore the old layout. **[snippet]** — [Android Authority](https://androidauthority.com/youtube-desktop-comments-sidebar-redesign-3720193)
- **2026-11-13:** Apple TV sign-language interpretation (Section 6). Separately, iOS 27.3 beta 2 adds vertical clips and video podcasts to the TV app. **[snippet]** — [9to5Mac, 16 Nov 2026](https://9to5mac.com/2026/11/16/ios-27-3-brings-vertical-video-and-video-podcasts-to-apple-tv-app/)
- **2026-12-01:** Hulu + Live TV (channels, DVR, on-demand) becomes available inside the Disney+ app. The standalone Hulu app is still running. — [Android Authority, 1 Dec 2026](https://www.androidauthority.com/disney-plus-and-hulu-officially-merge-3741894/)

**Criticised patterns**
- **Pause ads everywhere on ad tiers:**
  - HBO Max has shown them since 2022. TechRadar's column on Hulu, Max and Peacock pause ads is headlined "I'm not a fan". **[snippet]** — [TechRadar](https://www.techradar.com/streaming/hulu-max-and-peacock-are-introducing-a-pause-ads-feature-and-im-not-a-fan)
  - HBO Max's Basic with Ads plan runs about 6 minutes of ads per hour. Ad breaks can be paused but not skipped, and are marked on the progress bar when paused. **[snippet]** — [HBO Max Help: ads](https://help.hbomax.com/Answer/Detail/000002520)
  - An ad-blocker vendor (biased source) reports complaints about low-quality casino ads on HBO Max in 2026. **[snippet]** — [AdGuard blog](https://adguard.com/fc/en/blog/ai-casino-ads-hbo-streaming.html)
- **Custom players that lose system integration:**
  - **(older, 2021)** HBO Max went back to the native tvOS player after complaints about its custom one. — [MacRumors, 9 Jun 2021](https://macrumors.com/2021/06/09/hbo-max-app-update-apple-tv-native-video-player)
  - **(older, 2023)** Max's launch on tvOS used a custom player again. — [9to5Mac, 23 May 2023](https://9to5mac.com/2023/05/23/hbo-max-app-tvos-apple-tv/); [Daring Fireball, 23 May 2023](https://daringfireball.net/linked/2023/05/23/max-tvos)
    - Missing: jog scrubbing, "What did they say?", Reduce Loud Sounds, Dim Flashing Lights, system audio and subtitle preferences, PiP, and working Up Next.
    - Users reported HDR and Dolby Vision broken, and no frame-rate matching.
  - **2026:** Netflix dropped the native tvOS controls (Section 1).
- **Liquid Glass legibility (opinion):** see-through timelines and lower information density. — [Six Colors](https://sixcolors.com/post/2025/06/tvos-26-brings-minor-additions-and-weird-priorities/)
- **Autoplaying previews and background video:**
  - Netflix added an "Autoplay Previews" off switch; some older TVs, devices and iPads don't support preview autoplay. — [Netflix Help](https://help.netflix.com/en/node/2102); headline: "Netflix finally lets you turn off autoplay previews" — [Tom's Guide](https://www.tomsguide.com/news/how-to-turn-off-autoplay-on-netflix)
  - Disney+ has a "background video" toggle. **[snippet]** — [Android Central](https://androidcentral.com/how-disable-autoplay-and-background-video-disney-plus)
- **Post-play or autoplay stepping on content:** Disney+ cutting into post-credit scenes **[snippet]** — [Tom's Guide](https://www.tomsguide.com/uk/opinion/disney-plus-post-credit-scenes-in-movies); "Netflix's auto-play feature is the absolute worst" — [TechRadar opinion](https://www.techradar.com/opinion/netflixs-auto-play-feature-is-the-absolute-worst)
- **Subtitle settings hard to find or fragmented:**
  - Netflix appearance settings are on the web account page and need a reload on TVs. — [Netflix Help](https://help.netflix.com/en/node/100267)
  - HBO Max web styling doesn't carry over to other devices. — [HBO Max Help](https://help.hbomax.com/captions) **[snippet]**
  - Disney+, HBO Max and Netflix all send Apple TV users to system settings.
  - Toggling captions on Apple TV is clumsy. — [Daring Fireball, 2024](https://daringfireball.net/2024/03/quickly_toggling_closed_captions_on_apple_tv)
- **Remote and keyboard behaviour changing under users:** YouTube's TV left/right now opens the UI. — [9to5Google, 12 Dec 2025](https://9to5google.com/2025/12/12/youtube-redesigned-video-player-for-tvs-20th-birthday/)
- **Uninvited automation:** iOS 27 auto-subtitles prompted "how to turn off" guides. — [Tom's Guide](https://www.tomsguide.com/phones/iphones/how-to-turn-off-ios-27s-automatic-subtitles-that-no-one-asked-for) **[snippet]**

### Inferences
- The redesigns users accepted (tvOS 18 auto-subtitles, Netflix dialogue-only subtitles) added help without taking anything away. The ones they rejected removed something familiar: native controls, scroll-to-volume, the skip-on-arrow habit, or readable timelines.
- Pause screens are now ad space across the industry. An ad-free personal player can make "pausing is calm" an explicit selling point.

### Gaps
- No user-sentiment data (surveys, app-store reviews) was quantified. Sentiment here comes from press and forum coverage.
- A claimed Reddit quote about Netflix's 2026 Apple TV player ("pretty bad… 4K doesn't look like 4K") appears only in a search summary and was not verified.
- HBO Max and Disney+ had no player-specific redesign in 2025–26 in the sources found. The Disney+/Hulu change in December 2026 is about navigation, DVR and channels, not the player.

---

## Implications for a new Mac player

These are recommendations, mostly drawn from the findings above. Each points back to the evidence it rests on.

### Borrow
1. **Make "What did they say?" combine Apple's three precedents.**
   - Precedents:
     - Siri: rewind 10 s with temporary captions (Section 6);
     - tvOS 18: subtitles stay on after a skip-back until playback passes the original point;
     - Mac TV app: up to three Skip Backs, 10–30 s, with subtitles.
   - Suggested behaviour:
     - one key or command rewinds 10 s; pressing it again extends to 20 s and then 30 s;
     - captions are forced on from the best available source: authored, then downloaded, then generated on-device;
     - captions turn off automatically when playback passes the original position.
   - Also borrow **mute → captions on** (tvOS 18 and the Mac TV app).
2. **Copy Netflix's Skip Intro rules.**
   - Show the button only during the segment.
   - One click, plus the `S` key.
   - Use the tested wording "Skip Intro" and "Skip Recap".
   - Land at the last second of the intro (HBO Max).
   - Fade after about 5–10 s, but re-show it whenever the controls are visible (HBO Max).
3. **Use HBO Max's credits rule for Up Next.**
   - About a 10-s "Next Episode" countdown when the credits start.
   - Dismissing it means "play to the very end, including post-credit scenes".
   - Keep a Netflix-style "Watch Credits" option that doesn't disappear once used.
4. **Put subtitle styling inside the subtitle menu with a live preview** (Apple, WWDC26).
   - Read the system caption profiles (MediaAccessibility: `MACaptionAppearanceCopyProfileIDs` and related APIs), so Mac caption styles apply by default.
   - Never send styling to a separate settings page. That is the Netflix, HBO Max and Disney+ complaint.
5. **Label where every subtitle came from.**
   - Apple marks generated tracks with a sparkle and "Translated".
   - Extend this to: Authored (embedded), Downloaded (source), Auto-synced (with the applied offset), Generated on-device, and Translated.
6. **Offer dialogue-only versus SDH.**
   - Follow Netflix's "English" vs "English (CC)" naming.
   - Add a local "hide sound descriptions and speaker labels" transform, so an SDH file can become dialogue-only.
7. **Build an Audio Options panel with dialogue help.**
   - Mirror Apple's Enhance Dialogue (Enhance / Enhance More) and Reduce Loud Sounds.
   - Or Prime Video's Dialogue Boost (Medium / High).
   - Commenters say 5.1 mixes make dialogue faint, so a centre-channel boost or downmix option is worth having.
8. **Use a keyboard map familiar from Netflix, YouTube and Apple's TV app:**
   - Space or K: play/pause
   - ←/→: 5 s or 10 s (configurable); J/L: 10 s
   - `,` / `.`: frame step
   - 0–9: jump to percentage
   - F: full screen (plus Control-Command-F)
   - M: mute, which also turns captions on
   - C: captions
   - S: skip the current segment
   - Shift-N: next episode
   - `<` / `>`: speed
   - ⌥←/→: chapters
   - Shift-? or ⌘/: list of shortcuts
9. **Copy tvOS scrub semantics on the trackpad.**
   - Escape cancels a scrub and returns to where you were.
   - Provide a fine-scrub mode, e.g. holding ⌥ while dragging, or a slow drag that decodes real frames, much like the tvOS jog ring.
10. **Add a hidden stats overlay**, like Netflix's Ctrl+Alt+Shift+D and YouTube's "Stats for nerds". For a player with its own engine, show:
    - the decoder path (hardware or software) and codec/profile;
    - HDR format and the display's EDR headroom;
    - content fps vs display refresh rate (judder);
    - dropped and late frames, and audio/video drift;
    - the audio layout;
    - the active subtitle source and sync offset.
11. **Match Apple's TV-app picture-in-picture:** button upper-left, snapping to corners, resizing, and controls on hover (Section 7).
12. **Show chapters as ticks on the timeline and as a list** (AVKit's Chapters tab; YouTube chapters with ⌥←/→). Show detected intro, recap and credits as coloured bands too. This replaces crowd data such as Most Replayed, which a single-user library doesn't have.

### Adapt
13. **Liquid Glass, but readable.** Use the material, but:
    - put a real dim layer behind the timeline and time labels (Six Colors' critique);
    - follow Reduce Transparency and Increase Contrast settings;
    - keep the playhead and progress fill solid.
14. **One overlay for audio, subtitles and style that doesn't pause playback** (Netflix 2026 TV test).
    - On Mac, keep a visible play/pause button and the Mac TV app's positions: Subtitles and Audio buttons lower-right. Pointer users need targets.
15. **Cover less of the picture** (YouTube's 2025 aim), but don't give up direct controls.
    - Keep scroll-to-volume.
    - Keep arrows seeking immediately with a small on-screen indicator. Never make the first arrow press only reveal the controls (YouTube TV, December 2025).
16. **Detect intros and credits locally, using what Amazon and Plex learned.**
    - Intros: match the audio and visual content of each episode against the others in the same season.
    - Recaps: recaps are short (about 40 s per Amazon's data) and repeat footage from earlier episodes.
    - Credits: combine scrolling-text detection, black frames, music without speech, and a check that no dialogue scenes follow.
    - Allow manual marker adjustment (users ask Plex for this).
    - Don't apply Plex's "intro must end before the halfway point" cut-off blindly.
    - Offer an opt-in "Always skip intro for this show". The major services don't have one, but third-party extensions show the demand.
17. **Jump Ahead becomes "skip to the end of this segment".** After a double-press of → near a detected segment, show a pill for a few seconds that jumps to the segment's end.
18. **"Are you still watching?" becomes a sleep timer.**
    - Netflix's reasons (data use) don't apply to local files.
    - Offer a sleep timer and "pause after this episode" (tvOS 26 added a sleep timer).
    - Optionally use Netflix's rule (3 episodes and 90 minutes without interaction) as the default limit on autoplay chains.
19. **Speed:** offer at least Netflix's 0.5–1.5x with pitch correction, and probably up to 2x. Netflix resets speed per title only because creators objected; for personal files, remembering the speed per title or globally is the user's choice.
20. **Searching dialogue as a subtitle superpower.**
    - Amazon's "jump to the scene" searches captions plus visual understanding.
    - With subtitle or transcript text available locally, add "Find a line…" to search dialogue and jump to it.
    - Later, a spoiler-free "recap so far" could summarise subtitle text up to the current minute, like X-Ray Recaps.
21. **Accessibility layers that can be moved.** Apple's November 2026 sign-language interpretation shows viewers expect overlays like this in the player. Keep the overlay system general, so future layers (an interpreter window, a live transcript panel) can be docked or moved without blocking subtitles.

### Avoid
22. **Don't break system integrations, as Max 2023 and Netflix's 2026 tvOS app did.** Building a custom engine is fine, but keep:
    - Now Playing and media-key/AirPods control;
    - Control Center;
    - AirPlay and PiP;
    - system caption styles and Dynamic Type-style text sizing;
    - frame-rate and HDR matching;
    - Siri and Shortcuts hooks, for example a "What did they say?" App Intent.
23. **Don't show heavy overlays the moment playback pauses.**
    - Most pauses last under 10 s (Disney+ Hotstar data).
    - Dim gradually and show title or info only after a delay.
    - Never show promotional content on pause; competitors have made pause screens ad space.
24. **Don't autoplay previews or trailers** in the library or on detail pages. If any exist, make them opt-in (Netflix and Disney+ had to add switches to turn them off).
25. **Don't scatter settings.** Every playback setting should be changeable from inside the player and apply everywhere. Avoid Netflix's web-only appearance settings and HBO Max's web-only, device-specific styling.
26. **Don't turn on automatic help without control.**
    - Generated subtitles and automatic captions should be clearly labelled, easy to switch off, and remembered.
    - iOS 27's auto-subtitles drew "how to turn this off" guides.
27. **Don't cut off content to start the next episode.**
    - Never shrink the video or jump ahead on low-confidence credit detection (Disney+ post-credit complaints; Plex credit-detection accuracy).
    - When unsure, show a non-blocking "Next Episode" pill instead.
28. **Don't trade legibility for translucency.** See-through, low-contrast timelines were the main design complaint about tvOS 26, and the "busier" look about YouTube 2025.
