# Feature techniques and third-party services for a Mac video player: Skip Intro/Recap/Credits, Up Next, subtitles, AI captions, metadata (as of 11 December 2026)

Research notes for the report writer. Conventions: "(snippet)" means the claim was read from a search-engine result snippet because the page itself refused automated fetching (HTTP 403) or could not be fetched; treat these as slightly weaker than fetched pages. Dates in brackets mark older or superseded material. The shared web-search budget ran out partway through this research; after that, only known primary URLs (GitHub repositories, official docs, model cards) were fetched directly. Items that could not be verified for that reason are listed under each Gaps heading.

## 1. Intro and recap detection: how Plex, Emby, Jellyfin (Intro Skipper) and Netflix do it; algorithms, accuracy, cost, licences, Rust options

### Takeaway
In practice, intro detection means comparing audio fingerprints across the episodes of one season: Plex, Emby and Jellyfin's Intro Skipper all do this, and Chromaprint is the usual fingerprint. Chapter names and, since 2025–26, crowd-sourced timestamp databases (TheIntroDB, IntroDB, AniSkip for anime) back it up. Recaps are the weak spot. They don't recur across episodes the way an intro does, so audio matching misses them, and only chapters or community databases label them reliably. Netflix has not published how it places its markers.

### Cited Findings

**Plex (intro markers)**
- Plex's support page says the server "will analyze the beginning of each episode, looking for segments that match between the episodes. This is primarily done by analyzing the audio of the file". It matches per season because "many shows have a different intro segment for each season", and it ignores intros shorter than 20 seconds — [Plex Support: Skip Content](https://support.plex.tv/articles/skip-content/) (snippet; direct fetch HTTP 403).
- Plex intro detection is not crowd-sourced ("'Intro' detection is not currently contributed"), but credits markers are (see Q2) — [Plex Support: Credits Detection](https://support.plex.tv/articles/credits-detection/) (snippet).
- Plex has no official minimum episode count or scan window. Forum users disagree: one says Plex scans the first 50% of an episode, another says intros must fall within the first 10 minutes and last more than 30 s, and one says the button appears once 3 episodes exist. All of these are anecdotal — [Plex forum: Ideas for Intro Detection](https://forums.plex.tv/t/ideas-for-intro-detection/619135); [Plex forum: Intro Detection Minimum Episode Count](https://forums.plex.tv/t/intro-detection-minimum-episode-count/809086).
- Users can force detection for a season or an episode with the "Analyze" action — [Plex forum: Intro detection after pressing analyze button](https://forums.plex.tv/t/intro-detection-after-pressing-analyze-button/886157) (snippet).

**Emby**
- Emby's own documentation describes intro detection as finding a recurring interval within a season and storing intro-start and intro-end markers, which are separate from ordinary chapters. Detection needs at least two episodes in a season. Apps may "offer a button, skip automatically, or ignore those markers." Emby does not publish its exact features or thresholds — [Emby: Library Intro Detection](https://emby.media/learn/articles/libraries-collections/scanning/analysis-previews/Library-Intro-Detection.html).
- The same page lists failure modes: episodes with a special opening or no recurring sequence ("a missing marker can be an accurate result"); recaps, broadcaster idents and reused scenes that recur without being an intro; dialogue overlap and fades that blur boundaries; and replaced or trimmed files whose markers no longer line up — [Emby: Library Intro Detection](https://emby.media/learn/articles/libraries-collections/scanning/analysis-previews/Library-Intro-Detection.html).
- Forum users (not official) say Emby Chromaprints about 10 minutes of audio from every episode in a season. They also say credits markers combined audio fingerprints with black-frame detection, and that the old intro plugin is deprecated while automatic credits detection is "being republished". A third-party "EmbyCredits" plugin exists — [Emby forum: end credits detection](https://emby.media/community/topic/108871-end-credits-detection-for-resumenext-episode/page/7) (snippet); [Emby forum: EmbyCredits plugin](https://emby.media/community/topic/145091-plugin-embycredits-detect-end-credits-and-add-auto-skip/) (snippet).

**Jellyfin and the Intro Skipper plugin (current version, intro-skipper organisation)**
- Intro Skipper is licensed under GPL-3.0. It "Analyzes the audio of television episodes to detect and skip over intros" and also detects credits. It requires Jellyfin's ffmpeg fork 7.1.3-1 or newer, and on macOS users "must build ffmpeg with Chromaprint support". Since Jellyfin 10.10 it no longer modifies the UI. The authors disclaim liability for "missed detections, false positives" — [GitHub: intro-skipper/intro-skipper](https://github.com/intro-skipper/intro-skipper).
- Detection windows from the wiki:
  - Intros: within the first 25% of an episode or the first 10 minutes, whichever is smaller, and 15 s to 2 min long.
  - Credits: 15 s to 5 min.
  - Preview, Recap and Commercial: 15 s to 2 min each.
  - Movies: analysed one at a time with chapter and black-frame analysis, using a 900 s credits window.
  
  — [Intro Skipper wiki](https://github.com/intro-skipper/intro-skipper/wiki).
- Detection methods from the same wiki:
  - **Chapter**: uses named encoder chapters and is the fastest method because it decodes nothing. SponsorBlock labels can be enabled alongside the configured regexes.
  - **Chromaprint**: compares audio across files.
  - **Black frame**: scans keyframes and can detect a near-uniform, low-saturation credits card.
  - **Silence**: only refines a boundary that another method already found.
  
  — [Intro Skipper wiki](https://github.com/intro-skipper/intro-skipper/wiki).
- The plugin now targets Jellyfin 12.0.0 or newer and publishes segments through Jellyfin's native MediaSegments API. "The plugin database is the source of truth; Jellyfin's MediaSegments table is a synchronized mirror." Automatic detections and user edits are stored separately, and a deleted automatic segment is suppressed so later rescans don't re-add it — [Intro Skipper wiki](https://github.com/intro-skipper/intro-skipper/wiki).
- Jellyfin version history:
  - 10.10.0 (26 Oct 2024) introduced Media Segments. A plugin is needed to create them, the web client "fully supports skipping segments", and at that point "other client support is pending" — [Jellyfin 10.10.0 release](https://jellyfin.org/posts/jellyfin-release-10.10.0/).
  - 10.11.0 was released on 19 Oct 2025 and Jellyfin 12.0 on 7 Sep 2026 — [Jellyfin blog](https://jellyfin.org/posts/).
- Jellyfin clients offer a per-segment action of "None", "Ask To Skip" or "Skip", and users can "Enable and rank your preferred media segment providers in order of priority" — [jellyfin-web en-us strings](https://raw.githubusercontent.com/jellyfin/jellyfin-web/master/src/strings/en-us.json).

**Intro Skipper's algorithm internals.** These come from the original ConfusedPolarBear repository, which was archived on 25 Sep 2023 and later superseded by the intro-skipper organisation's fork, so defaults may have changed since.
- Fingerprint geometry: each fingerprint point covers 0.128 s of audio ("defined by the Chromaprint library and should not be changed") — [ChromaprintAnalyzer.cs](https://raw.githubusercontent.com/ConfusedPolarBear/intro-skipper/master/ConfusedPolarBear.Plugin.IntroSkipper/Analyzers/ChromaprintAnalyzer.cs).
- Matching steps:
  1. Build inverted indexes of both episodes' fingerprints.
  2. Collect candidate time shifts where points match within ±`InvertedIndexShift`.
  3. For each shift, XOR the aligned 32-bit points and keep positions whose popcount (number of differing bits) is at most `MaximumFingerprintPointDifferences`.
  4. Group the surviving positions into contiguous runs, allowing gaps up to `MaximumTimeSkip`.
  5. Reject runs shorter than the minimum or longer than the maximum intro duration.
  6. Snap any range that starts within 5 s of the beginning to 0.
  7. Move the intro end to the start of the first silence found within its last 15 s.
  
  The first episode in the queue is compared with the others until a valid match is found, and the longest intro per episode is kept. In credits mode, times are offset by `CreditsFingerprintStart` because only the tail of the file was fingerprinted — [ChromaprintAnalyzer.cs](https://raw.githubusercontent.com/ConfusedPolarBear/intro-skipper/master/ConfusedPolarBear.Plugin.IntroSkipper/Analyzers/ChromaprintAnalyzer.cs).
- Default configuration values — [PluginConfiguration.cs](https://raw.githubusercontent.com/ConfusedPolarBear/intro-skipper/master/ConfusedPolarBear.Plugin.IntroSkipper/Configuration/PluginConfiguration.cs):
  - Analysis window: `AnalysisPercent` 25, `AnalysisLengthLimit` 10 (minutes).
  - Durations: `MinimumIntroDuration` 15, `MaximumIntroDuration` 120, `MaximumEpisodeCreditsDuration` 240 s.
  - Black frames: `BlackFrameMinimumPercentage` 85.
  - Matching: `MaximumFingerprintPointDifferences` 6, `MaximumTimeSkip` 3.5, `InvertedIndexShift` 2.
  - Silence: `SilenceDetectionMaximumNoise` −50 dB, `SilenceDetectionMinimumDuration` 0.33 s.
  - Chapter regexes: intro `(^|\s)(Intro|Introduction|OP|Opening)(\s|$)`, credits `(^|\s)(Credits?|Ending)(\s|$)`.
  - Skip prompt: shown 5 s before the intro starts (`ShowPromptAdjustment`) and hidden 10 s after it starts (`HidePromptAdjustment`).
  - Other: `SkipFirstEpisode` true, `SecondsOfIntroToPlay` 2, `MaxParallelism` 2, `CacheFingerprints` true.
  - Skip button text: "Skip Intro"; credits button text: "Next".
- The original README required Jellyfin 10.8.4 and jellyfin-ffmpeg 5.0.1-5, and detected credits "shorter than 4 minutes" [superseded] — [GitHub: ConfusedPolarBear/intro-skipper (archived)](https://github.com/ConfusedPolarBear/intro-skipper).

**Netflix**
- Netflix has no primary technical source on how Skip Intro markers are produced. A secondary DEV Community article claims Netflix analyses each title, places invisible timeline markers, and refines them using skip behaviour; Netflix has not confirmed this — [DEV Community article](https://dev.to/abhivyaktii/the-magic-behind-netflixs-skip-intro-feature-5bbi).

**Visual ML approach (research)**
- Korolkov & Yanchenko (arXiv 2504.09738, v1 April 2025) describe a visual-only approach:
  - **Method**: sample frames at 1 FPS, encode them with CLIP into 512-dimensional vectors, run 16-head, 16-layer attention over 60-frame windows, and classify each second as intro/credits or content.
  - **Data**: 972 annotated episodes (27 h).
  - **Test results**: accuracy 94.3%, precision 89.0%, recall 97.0%, F1 91.0%. For comparison, a heuristic baseline (scene cuts, brightness, text detection) scored F1 81.3% and ResNet+GRU scored F1 90.5%.
  - **Speed and size**: 11.5 FPS on a Ryzen 7 3700U CPU (ONNX, FP32) and 107 FPS on an A100. The model is 545 MB, or 290 MB in FP16.
  - **Weaknesses**: overlaid credits, stylised transitions, intros under 5 s and fast-motion intros. Recaps are excluded.
  
  — [arXiv 2504.09738](https://arxiv.org/html/2504.09738v1).

**Fingerprint libraries and licences**
- Chromaprint's licence is mixed. "Chromaprint's own source code is licensed under the MIT license," but it includes FFmpeg code under LGPL 2.1, so "As a whole, Chromaprint should be therefore considered to be licensed under the LGPL 2.1 license" — [Chromaprint LICENSE.md](https://raw.githubusercontent.com/acoustid/chromaprint/master/LICENSE.md).
- The FFT backend affects the licence: FFTW3 "is released under the GPL license, which makes also the resulting Chromaprint binary GPL licensed". KissFFT is bundled under a permissive licence, and vDSP is recommended on macOS — [GitHub: acoustid/chromaprint](https://github.com/acoustid/chromaprint).
- **rusty-chromaprint** (Rust): MIT, version 0.3.0 released 2024-10-26, "Pure Rust port of Chromaprint", depends on rubato and rustfft. The README calls it an "in-progress port". It ships a `compare` example that prints common segments between two files with start/end times and a score — [docs.rs Cargo.toml](https://docs.rs/crate/rusty-chromaprint/latest/source/Cargo.toml); [GitHub: darksv/rusty-chromaprint](https://github.com/darksv/rusty-chromaprint).

**Crowd-sourced timestamp databases (new since 2025–26)**
- **TheIntroDB** offers intro, recap, credits and preview segments through a v4 API (`https://api.theintrodb.org/v4`):
  - **Lookup keys**: `tvdbId` is preferred; `tmdbId` and `imdbId` are resolved server-side and are slower. Episode lookups also take `season`, `episode`, `mapping` (episode order) and `durationMs`.
  - **Response**: `start_ms`/`end_ms`, where null means the start or end of the media. With details enabled, each segment also carries `confidence` and `submissionCount`.
  - **Keys**: reading is public; submitting requires the user's API key.
  - **Versions**: the v3 base URL seen in search results is superseded by v4.
  
  — [TheIntroDB npm docs](https://theintrodb.github.io/theintrodb-npm/getting-started.html). An official Jellyfin plugin exposes these as media segments — [GitHub: TheIntroDB/jellyfin-plugin](https://github.com/TheIntroDB/jellyfin-plugin) (snippet).
- **IntroDB** (introdb.app):
  - **Allowed**: "Integrating skip functionality into media players", "Personal and non-commercial projects" and "Commercial apps with reasonable usage".
  - **Prohibited**: bulk crawling (use the open data export instead) and abusive rates.
  - **Data licence**: submitted data is published under the ODbL. Attribution is optional for API use but required for the export ("Contains data from IntroDB (introdb.app), available under the ODbL.").
  
  — [IntroDB terms](https://introdb.app/docs/terms). Lookups are by IMDb ID (`https://api.introdb.app/intro?imdb=...`) — [IntroDB docs](https://introdb.app/docs) (snippet).
- In Infuse user threads (Mar–Apr 2026), users say Infuse pulls from both IntroDB and TheIntroDB, with IntroDB currently checked first. One user claims TheIntroDB has about 49,000 timestamps against about 8,500 for IntroDB (unverified), and notes that TheIntroDB matches on TMDB while IntroDB uses IMDb. No staff replied — [Firecore forum](https://community.firecore.com/t/intro-credits-database-selection/59367).
- **AniSkip** (anime): `https://api.aniskip.com/v2/skip-times/{malId}/{episode}` with types `op, ed, mixed-op, mixed-ed, recap` and an `episodeLength` parameter. Results include start and end in seconds. Submitting needs a user UUID, and voting is per skip ID. This is documented here only through third-party userscript code — [Greasy Fork AniSkip library](https://greasyfork.org/id/scripts/457460-aniskip/code).

### Inferences
- Cross-episode audio matching has a hard limit. It needs at least two episodes from the same season, it cannot find an intro that changes every episode or a one-off cold-open intro, and it cannot tell an intro apart from other recurring audio such as idents or reused cues. Emby's documentation says so explicitly, and the parameters above encode it: minimum 15–20 s, and intros only near the start.
- Intro Skipper's parameters make a complete, sensible recipe: 0.128 s per point, at most 6 of 32 bits different, gaps up to 3.5 s, 15–120 s duration, refined to silence at ≤−50 dB lasting ≥0.33 s. Because the code is GPL-3.0, the method should be re-implemented from this description rather than copied (see the Implications section).
- Recaps need a different signal. Recap audio comes from the previous episode's body, so a plausible approach is to fingerprint the first few minutes of episode N against the whole of episode N−1. This is untested; recap-labelled chapters ("Previously on…") or TheIntroDB/AniSkip `recap` entries are the proven sources.
- The intro search is audio-only and covers a short window, so it is cheap: decoding about 10 minutes of audio per episode. A local implementation on an M1 should be dominated by audio decode and FFT. No M1 timing was found to confirm this.

### Gaps
- No published precision or recall exists for Plex, Emby or Intro Skipper intro detection, and no M1 timing exists for Chromaprint analysis of a season.
- Netflix's marker pipeline (manual tagging, algorithmic, or both) could not be confirmed from a primary source.
- I could not find TheIntroDB's terms of use, data licence or rate limits; the docs don't state them. AniSkip's terms and rate limits are likewise unverified.
- Intro Skipper's current (12.x) defaults for the Chromaprint matching parameters may differ from the archived 2023 values. Only the wiki's windows and durations were confirmed for the current version.

## 2. End-credits detection and Up Next timing

### Takeaway
Credits are found visually: black frames, low-entropy or uniform frames, and text detection (OCR-like), plus chapter titles. For episodic content they can also be found by cross-episode audio matching of the ending theme. Plex treats the start of credits as the "episode finished" point and switches to post-play there. Simpler players such as Kodi Up Next just show a prompt a fixed number of seconds (default 30) before the end.

### Cited Findings
- **Plex credits detection** (forum preview, 16 Dec 2022, pre-alpha server 1.30.3.6509):
  - **How it works**: "a mixture of different data points like the entropy of analysed frames, text detection and other magic sauce." It "doesn't require an extensive amount of processing power", but local detection of a full library can take hours.
  - **Crowd-sourcing**: markers are submitted to and fetched from a cloud marker API keyed by a per-file hash, with "no user identifying information".
  - **Up Next behaviour**: under "Video play completion behaviour", an item can be marked played at the final credits marker, at the first credits marker, at a threshold percentage, or at whichever of the threshold and first credits marker comes first. Clients that support inline playback go to Post Play automatically with the video shrinking; other clients go there when the user clicks "Skip Credits".
  - **Accuracy**: staff say "the detection will not always get things right".
  
  — [Plex forum: Credits Detection preview](https://forums.plex.tv/t/forum-preview-credits-detection-for-plex-media-server/822998).
- Plex's blog says it "tuned a machine learning algorithm to weigh text detection, black frames, and other inputs to find when credits begin and end" — [Plex blog: Let the next episode roll](https://www.plex.tv/fr/blog/let-the-next-episode-roll/) (snippet). A forum user adds that image fingerprinting is used alongside black-frame detection — [Plex forum: Credit Detection Making Mistakes](https://forums.plex.tv/t/credit-detection-making-mistakes/831210/17) (snippet).
- Plex support says that for crowd-sourced credits markers, "a 'hash' is generated based on the unique file and then that hash value is submitted along with the marker detection times" — [Plex Support: Credits Detection](https://support.plex.tv/articles/credits-detection/) (snippet).
- **Intro Skipper credits**:
  - Credits are 15 s–5 min long.
  - The black-frame analyser scans keyframes for black-frame evidence and visual statistics, can detect a near-uniform low-saturation credits card, and can refine boundaries between keyframes.
  - Movies use a 900 s credits window with chapter and black-frame analysis.
  
  — [Intro Skipper wiki](https://github.com/intro-skipper/intro-skipper/wiki).
  - In the archived version, credits analysis also fingerprinted the end of the file. Its defaults were `BlackFrameMinimumPercentage` 85 and `MaximumEpisodeCreditsDuration` 240 s, and the credits button text was "Next" — [PluginConfiguration.cs (archived 2023)](https://raw.githubusercontent.com/ConfusedPolarBear/intro-skipper/master/ConfusedPolarBear.Plugin.IntroSkipper/Configuration/PluginConfiguration.cs).
- Emby forum users report that full-decode black-frame detection with ffmpeg is "extremely CPU intensive", and that one plugin "mostly detects the last few seconds" of 4–6 minute credits — [Emby forum](https://emby.media/community/topic/108871-end-credits-detection-for-resumenext-episode/page/7) (snippet).
- **Kodi Up Next add-on**:
  - "The notification time can be adjusted (defaults to 30 seconds before the end)."
  - Settings cover the default action when the user does nothing and the number of episodes to auto-play before asking whether the user is still watching.
  - A personal fork (MoojMidge) adds "Automatic end credits detection" without documenting the method. It warns that "commits are often untested". Its licence is listed as GPL-2.0 in the sidebar but GPLv3 in a badge.
  
  — [GitHub: MoojMidge/service.upnext](https://github.com/MoojMidge/service.upnext). A Kodi forum post says the popup appears at most 60 s before the end — [Kodi forum](https://forum.kodi.tv/printthread.php?tid=336747) (snippet).
- **Netflix "Are you still watching?"**: on TVs and streaming devices, "The prompt appears after 3 episodes and 90 minutes of uninterrupted watching"; on other devices, "after watching 3 episodes of a TV show in a row without using any video player controls". Users can turn off autoplay of the next episode — [Netflix Help](https://help.netflix.com/en/node/114059).
- **Jellyfin** has an `Outro` media segment type with None, Ask To Skip or Skip actions, plus "Next Up" lists — [jellyfin-web en-us strings](https://raw.githubusercontent.com/jellyfin/jellyfin-web/master/src/strings/en-us.json).
- **Visual ML on credits**: the CLIP + attention model above reaches F1 91.0% on intro/credits seconds, but struggles with "overlaid credits" — [arXiv 2504.09738](https://arxiv.org/html/2504.09738v1).
- Community databases (TheIntroDB, IntroDB) also carry `credits` and `preview` segments — [TheIntroDB npm docs](https://theintrodb.github.io/theintrodb-npm/getting-started.html).

### Inferences
- A robust Up Next trigger follows Plex's model:
  1. Start the countdown at the first credits marker. Fall back to N seconds before the end (Kodi's default is 30 s) when there is no marker.
  2. Count the episode as watched at the credits marker.
  3. Keep a "Watch credits" escape for mid- or post-credits scenes. Plex supports multiple credits markers, one per scene.
  4. Optionally add Netflix's "still watching?" safeguard after 3 auto-played episodes and 90 minutes.
- On Apple Silicon, scanning only keyframes, or hardware-decoding downscaled frames, keeps black-frame and text checks cheap. Running OCR or text-rectangle detection on frames sampled about once per second over the last 5–15 minutes approximates Plex's "text detection" input. Apple's Vision framework could do this; API details are left to the Apple-API researcher.
- For anime, ending themes (EDs) recur across episodes, so the same Chromaprint matching used for openings finds EDs too. AniSkip's `ed`/`mixed-ed` types reflect this.

### Gaps
- Netflix's credits and post-play timing logic (where "Next Episode" appears) isn't publicly documented. Only the "still watching" rule is official.
- Plex's official credits-detection support article and blog could only be read through snippets (HTTP 403). There are no published accuracy figures for Plex's credits detection.
- I don't know how the MoojMidge Up Next fork detects credits, and whether Jellyfin's web client ties its next-episode prompt to the Outro segment could not be confirmed.

## 3. Subtitle auto-sync: alass, ffsubsync, autosubsync, others; accuracy, speed, frame-rate handling

### Takeaway
Three proven technique families exist:
1. Voice-activity detection (VAD) plus global offset/scale search, as in ffsubsync (MIT, fast, ">95%" of start/end mismatches).
2. VAD plus dynamic-programming alignment that also handles splits, as in alass (GPL-3.0; the most accurate on ad-break and director's-cut splits).
3. Speech-recognition-based alignment (sc0ty/subsync, subaligner, stable-ts), which is more robust but slower, and several of these tools are now archived.

Frame-rate mismatches are handled by searching a small set of ratios such as 25/23.976 and 1001/1000.

### Cited Findings
- **alass**:
  - **Licence**: GPL-3.0 for the tool and for the `alass-core` library crate (version 2.0.0, released 2019-10-10) — [GitHub: kaegi/alass](https://github.com/kaegi/alass); [alass-core Cargo.toml](https://docs.rs/crate/alass-core/latest/source/Cargo.toml).
  - **What it fixes**: constant offsets, splits from ad breaks or director's cuts, and different frame rates.
  - **Split penalty**: default 7; "Values between 5 and 20 are the most useful". `--no-splits` is "very fast".
  - **Accuracy**: "The alignment is usually perfect"; "good subtitles" in 88–98% of cases depending on strictness. Randomly downloaded subtitles from OpenSubtitles.org had about a 50% error rate (N=118). Line-level error: 50% of lines within 50 ms, 80% within 100 ms, 90% within 400 ms, 95% within 800 ms.
  - **Speed**: audio extraction takes about 10–20 s, alignment usually 5–10 s.
  - **Formats**: .srt, .ssa/.ass, .idx. The reference can be a video or another subtitle file. Its VAD module is written in C.
  
  — [GitHub: kaegi/alass](https://github.com/kaegi/alass).
- **ffsubsync**:
  - **Licence**: MIT.
  - **Method**: discretise both audio and subtitles into 10 ms windows; use WebRTC VAD by default (`auditok` for all audio, or `fused` with silero, which needs PyTorch); score offsets with FFT-based convolution at O(n log n).
  - **Frame rate**: by default it tries a few common ratios; `--gss` runs a golden-section search; maximum deviation defaults to 0.1.
  - **Splits**: `--split-penalty` gives experimental alass-style splitting.
  - **Accuracy**: start/end mismatches cover ">95% of use cases" in the author's experience. Mid-file breaks are harder.
  - **Speed**: usually "20 to 30 seconds", or under a second when given a correctly synced reference subtitle.
  - **Limits and extras**: maximum offset defaults to 60 s. Optional whisper.cpp support needs ffmpeg ">= 8.0" built with `--enable-whisper`.
  
  — [GitHub: smacke/ffsubsync](https://github.com/smacke/ffsubsync).
- **autosubsync**:
  - **Licence**: MIT.
  - **Method**: logistic-regression speech detection (about 72% AUROC) plus a brute-force grid search over shift and skew.
  - **Accuracy**: typically ~0.15 s; shift error "generally below 0.5 seconds".
  - **Cost**: about 3 minutes and 1.5 GB of RAM per movie.
  - **Frame-rate ratios**: 24/23.976 (= 1001/1000), 25/24 and 25/23.976, plus reciprocals. Linear transforms only.
  
  — [GitHub: oseiskar/autosubsync](https://github.com/oseiskar/autosubsync).
- **subaligner**: MIT. Uses "pre-trained DNNs, Forced Alignments and Transformers" with single-stage (global) or dual-stage (per-segment, parallel) alignment. It can also transcribe with Whisper and translate with Helsinki-NLP, mBART, M2M100 or Whisper. Requires TensorFlow and FFmpeg. No published benchmarks — [GitHub: baxtree/subaligner](https://github.com/baxtree/subaligner).
- **sc0ty/subsync** (speech-recognition-based): GPL-3.0; "archived by the owner on Oct 1, 2024… no longer actively maintained" — [GitHub: sc0ty/subsync](https://github.com/sc0ty/subsync).
- **stable-ts** (Whisper transcription, forced alignment and audio indexing): "archived by the owner on May 30, 2026" — [GitHub: jianfch/stable-ts](https://github.com/jianfch/stable-ts).

### Inferences
- The best licence-clean design combines:
  - ffsubsync's approach (MIT, so it can be ported or reimplemented in Swift or Rust): 10 ms speech masks, FFT cross-correlation, and a ratio set {1, 1001/1000, 25/24, 25/23.976 and reciprocals}, with an optional golden-section refinement.
  - A home-grown split-aware dynamic-programming pass for ad-break cuts, built on the published idea without alass's GPL code.
  - Timing from the app's own speech pipeline (on-device ASR word timestamps) as a stronger "speech" signal than plain VAD, which reduces errors where music or effects confuse VAD.
- The speed figures above, from unspecified machines, suggest a full-movie sync on an M1 should take well under a minute with VAD-based methods. No M1 measurements were found.
- Because alass found that about 50% of random OpenSubtitles.org downloads were badly timed, automatic sync after download is a core feature, not a nice-to-have.

### Gaps
- No independent head-to-head accuracy benchmark of alass, ffsubsync, autosubsync and subaligner was found; the search budget ran out before a comparison search could run.
- No M1-specific timings exist for any sync tool.
- Bazarr's default sync settings (it is known to integrate ffsubsync) were not verified.

## 4. Online subtitle sources: OpenSubtitles.com REST API and alternatives (Subdl, Podnapisi, Jimaku, others); terms and reliability in 2026

### Takeaway
OpenSubtitles.com's REST API is still the main source. It needs a per-app API key and a User-Agent, and download quotas are low (5/day anonymous; 10 or 20/day with a free account, as two official pages disagree; 1,000/day for VIP). Apps should therefore have each user log in. Subdl is the main keyed alternative and now has paid tiers. Jimaku covers Japanese anime subtitles. Subscene shut down in May 2024. Podnapisi and SubSource have no verified official API documentation.

### Cited Findings
- **OpenSubtitles basics**:
  - The REST API at api.opensubtitles.com replaces the older XML-RPC system from OpenSubtitles.org, and it works "with or without authentication".
  - Quotas: "Without an account: You can download up to 5 subtitles per day"; "With a free account: You can download up to 20 subtitles per day". VIP gets more, and "Professional packages" offer high-volume downloads without login credentials.
  
  — [OpenSubtitles Help: About the API](https://opensubtitles.tawk.help/article/about-the-api).
- **OpenSubtitles Getting Started page**:
  - Generate the key under "API Consumers" in your profile; it "must be included in every request".
  - Send a valid User-Agent with your app name and version, and follow redirects.
  - Put GET parameters in alphabetical order and encode spaces as +.
  - Search has no stated limit. Downloads: anonymous 5 per 24 h per IP; "10 downloads at the regular rank" for authenticated users; 1,000 for VIP. **This conflicts with the "20 per day" figure above.**
  
  — [OpenSubtitles Help: Getting Started](https://opensubtitles.tawk.help/article/getting-started).
- An OpenSubtitles forum staffer says the rate limit is per IP, so multiple keys don't help, and mentions 5 requests/second per IP (currency unclear) — [OpenSubtitles forum](https://forum.opensubtitles.com/t/question-about-api-502-503-errors/2454) (snippet). An Emby post cites 40 requests per 10 s [2019, likely superseded] — [Emby forum](https://emby.media/community/topic/69721-opensubtitles-api-request-limit) (snippet).
- Quota history: a Firecore (Infuse) forum thread from Nov 2024 reports the free limit being cut from 200/day to 10 — [Firecore forum](https://community.firecore.com/t/opensubtitles-reducing-limit-from-200-per-day-to-10/52109) (snippet). VIP users on the Plex and Emby forums have reported hitting limits (2024, anecdotal) — [Plex forum](https://forums.plex.tv/t/opensubtitles-24h-limit-reached-but-i-have-vip-account/112730) (snippet).
- **Practical OpenSubtitles flow, as implemented by Bazarr** (open-source):
  - **Host and headers**: `https://api.opensubtitles.com/api/v1/`, with an `Api-Key` header and a `User-Agent`.
  - **Login**: `POST /login` returns a `token` and a `base_url`. A host beginning with "vip" means a VIP server. Bazarr caches the token for 12 h.
  - **Title lookup**: `GET /features?query=`.
  - **Search**: `GET /subtitles` with parameters sorted alphabetically: `languages`, `moviehash`, `imdb_id`, `season_number`, `episode_number`, `parent_imdb_id`/`parent_feature_id`, `ai_translated=exclude`, `machine_translated`.
  - **Download**: `POST /download {file_id, sub_format:"srt"}` returns a `link`.
  - **Errors**: 401 means log in again; 403 means a key problem; 406 means the download limit was exceeded (body includes `requests`, `remaining`, `reset_time`); 410 means the link expired; 429 means too many requests; 502 means throttled, and Bazarr sleeps 15 s before retrying.
  
  — [Bazarr opensubtitlescom.py](https://raw.githubusercontent.com/morpheus65535/bazarr/master/custom_libs/subliminal_patch/providers/opensubtitlescom.py).
- **Subdl, as implemented by Bazarr**:
  - **Search**: `https://api.subdl.com/api/v1/subtitles` with `api_key` as a query parameter, plus `imdb_id`, `tmdb_id` or `film_name`, `type` (tv/movie), `season_number`, `episode_number`, `languages`, and `subs_per_page` (30).
  - **Downloads**: from `https://dl.subdl.com`. They are ZIP files, though "subdl serves some older uploads as RAR under a .zip filename".
  - **Rate limits**: 429 responses carry a type — `daily_limit`/`api_download_limit_exceeded`, `rate_limit` (honour Retry-After; default 15 s) or `service_busy`.
  - **Paid features**: 402 returns "Active paid SubDL subscription required". A code comment cites daily quotas of "2000-30000/day". AI translation needs a SubDL Plus/Pro plan.
  
  — [Bazarr subdl.py](https://raw.githubusercontent.com/morpheus65535/bazarr/master/custom_libs/subliminal_patch/providers/subdl.py).
- **Jimaku** hosts subtitle files for "Anime" and "Live Action", mostly Japanese:
  - Folders must be tied to an AniList or TMDB entry.
  - External entries come from "Kitsunekko or JPSubbers", partly by automatic download.
  - SRT or ASS is preferred, and "AI generated files, such as those generated by Whisper, are not allowed".
  - API docs live at /api/docs but are JavaScript-rendered and could not be read.
  
  — [Jimaku help](https://jimaku.cc/help).
- **Subscene**: the owner announced the closure on 2 May 2024 and the site went dark around 3 May. ArchiveTeam saved it only partially — [ArchiveTeam wiki](https://wiki.archiveteam.org/index.php/Subscene) (snippet); [AlternativeTo news, May 2024](https://alternativeto.net/news/2024/5/popular-subtitles-platform-subscene-announces-sudden-shutdown-leaving-users-in-shock) (snippet). An Infuse thread notes a public Subscene API never materialised — [Firecore forum](https://community.firecore.com/t/add-subscene-as-subtitles-source/11071) (snippet).
- **Podnapisi** has no official API documentation that I could find. Bazarr's provider parses an XML response, and a GitHub issue reports it returning zero or one result because of a parsing bug — [Bazarr issue #2620](https://github.com/morpheus65535/bazarr/issues/2620) (snippet).
- **SubSource** is listed by third-party projects as an API-key provider (subsource.net/api); its official docs were not found — [StremioSubMaker](https://github.com/xtremexq/StremioSubMaker) (snippet). **Wyzie Subs** is an aggregator API with a free key — [Wyzie docs](https://docs.wyzie.io/subs/intro) (snippet). Neither was verified.

### Inferences
- With 5–20 downloads/day for non-VIP users, an app-wide anonymous key would be exhausted immediately if it were shared or proxied. The workable pattern is:
  - per-user OpenSubtitles login, so each user's quota is their own;
  - caching downloads;
  - searching by file hash and IMDb/TMDB IDs first, so the first download is the right one;
  - showing the user `remaining`/`reset_time`.
- After download, run automatic sync (Q3) because many files are mistimed.
- For anime, Jimaku is the best Japanese source, keyed by AniList. English anime subtitles still come mainly from OpenSubtitles or Subdl.

### Gaps
- No official, current OpenSubtitles per-second rate limit was found; the Stoplight docs are JS-rendered and unreadable to the fetcher.
- I could not find OpenSubtitles' terms for free or open-source apps, the official exact free-account quota (10 vs 20), or VIP price.
- The official OpenSubtitles hash specification page returned 403. The commonly documented algorithm (file size plus 64-bit sums of the first and last 64 KiB) is not verified here.
- Subdl's official API terms and free-tier limits could not be read (403). Jimaku's API rate limits and terms, Podnapisi's endpoint terms and Addic7ed/Gestdown status were not researched because the search budget ran out.

## 5. AI subtitle generation and translation: whisper.cpp, FFmpeg 8 whisper filter, Apple on-device speech, alternatives; M1 speed, accuracy, languages, sizes, licences; translation options

### Takeaway
For on-device captions on Apple Silicon in late 2026 there are three realistic engines:
- **Apple SpeechAnalyzer**: fastest and, in independent English tests, most accurate, but it supports only a limited set of languages.
- **Whisper**, via whisper.cpp or WhisperKit (both MIT): about 99 languages including Japanese, with large-v3-turbo the best trade-off. It must be gated by VAD because it hallucinates during silence.
- **NVIDIA Parakeet v3**, via FluidAudio (Apache-2.0, model CC-BY-4.0): very fast, for 25 European languages.

For translation, the licence-clean choices are Apple's on-device Translation, Mozilla Bergamot (MPL-2.0), Opus-MT (CC-BY), M2M100 (MIT) or MADLAD-400 (Apache-2.0). NLLB is non-commercial, and TranslateGemma comes under Gemma terms.

### Cited Findings
**whisper.cpp**
- Licence: MIT.
- Size table (disk / RAM):

  | Model | Disk | RAM |
  |---|---|---|
  | tiny | 75 MiB | ~273 MB |
  | base | 142 MiB | ~388 MB |
  | small | 466 MiB | ~852 MB |
  | medium | 1.5 GiB | ~2.1 GB |
  | large | 2.9 GiB | ~3.9 GB |

- Apple Silicon is a "first-class citizen" through NEON, Accelerate, Metal and Core ML. With Metal, inference runs fully on the GPU. The Core ML encoder on the Neural Engine is claimed to be "more than x3 faster compared with CPU-only execution", and ANEForge (PR #3905) claims "about 2x faster than the Core ML encoder from `tiny` to `medium`".
- Other features: Silero VAD via `--vad`, integer quantisation such as `q5_0`, and `whisper-cli` accepts only 16-bit WAV.

— [GitHub: ggml-org/whisper.cpp](https://github.com/ggml-org/whisper.cpp).

**whisper.cpp benchmark numbers (encoder time per 30 s window)**
- [Old, Oct 2022 CPU builds; Metal and Core ML have since superseded them]:
  - Mac mini M1, 4 threads: tiny 194 ms, base 380, small 1,249, medium 3,980, large 7,979.
  - M1 Pro, 8 threads: tiny 102, base 220, small 685, medium 1,928, large 3,350.
- Jan 2026 entry: an M1 Ultra (commit f53dc74, macOS 26.2) with large-v3-turbo Q8_0 and a Core ML build encodes in about 618–621 ms.

— [whisper.cpp benchmark issue #89](https://github.com/ggml-org/whisper.cpp/issues/89).

**Whisper large-v3-turbo**
- MIT, 809M parameters. "The number of decoding layers have reduced from 32 to 4", making it "way faster, at the expense of a minor quality degradation". 99 languages — [Hugging Face: openai/whisper-large-v3-turbo](https://huggingface.co/openai/whisper-large-v3-turbo).

**FFmpeg whisper filter (`af_whisper`)**
- Licence and authorship: LGPL-2.1+, © 2025 Vittorio Palmisano.
- Options:
  - `model` (path to a whisper.cpp model)
  - `language` (default `auto`)
  - `translate` ("Translate from source language to English")
  - `queue` (default 3 s)
  - `use_gpu` (default 1) and `gpu_device`
  - `destination` and `format` (`text|srt|json`)
  - `max_len`
  - `vad_model`, `vad_threshold` (0.5), `vad_min_speech_duration` (0.1 s), `vad_min_silence_duration` (0.5 s)
- Output: it writes `lavfi.whisper.text` frame metadata and/or an SRT or JSON file, and it accepts mono float audio at Whisper's sample rate.

— [FFmpeg af_whisper.c](https://raw.githubusercontent.com/FFmpeg/FFmpeg/master/libavfilter/af_whisper.c). It needs ffmpeg ≥ 8.0 built with `--enable-whisper` — [ffsubsync README](https://github.com/smacke/ffsubsync).

**WhisperKit (Argmax OSS)**
- MIT, macOS 14+.
- Models: "Large v3 Turbo (compressed, `large-v3-v20240930_626MB`)" is "Recommended across iOS and macOS for maximum accuracy"; the uncompressed turbo is "Recommended on macOS for maximum speed and accuracy".
- Features: word- and segment-level timestamps and VAD chunking. The repo now also includes TTSKit (Qwen3-TTS) and SpeakerKit (pyannote).

— [GitHub: argmaxinc/WhisperKit](https://github.com/argmaxinc/WhisperKit).

**Apple SpeechAnalyzer versus Whisper (vendor benchmark)**
- Argmax ran this on 20 June 2025, using a 10% subset of earnings22 (about 12 h of English calls) on an M4 Mac mini with the first macOS 26 beta:

  | Engine | WER | Speed factor |
  |---|---|---|
  | WhisperKit base.en | 15.2 | 111× |
  | Apple SpeechTranscriber | 14.0 | 70× |
  | WhisperKit small.en | 12.8 | 35× |
  | Argmax Pro, Parakeet v2 | 11.7 | 359× |

- At the time, SpeechAnalyzer supported 10 languages against 100 for WhisperKit. Apple's model downloads on first use and runs on the Neural Engine plus CPU. Argmax concluded Apple "matches the speed and accuracy of mid-tier OpenAI Whisper models".

— [Argmax blog](https://www.argmaxinc.com/blog/apple-and-argmax).

**Apple SpeechAnalyzer versus Whisper (third-party test)**
- The Inscribe team, reported by GIGAZINE on 14 Jul 2026, tested on LibriSpeech using an M2 Pro with 32 GB:

  | Engine | WER, clean | WER, noisy |
  |---|---|---|
  | SpeechAnalyzer | 2.12% | 4.56% |
  | Whisper Small (WhisperKit) | 3.74% | 7.95% |
  | Whisper Base | 5.42% | 12.51% |
  | Whisper Tiny | 7.88% | 17.04% |
  | Legacy SFSpeechRecognizer | 9.02% | 16.25% |

- SpeechAnalyzer took about one-third of Whisper Small's time; 1 h of audio processed in roughly 1.5–5 min. The test was English only, and timings were affected by background work.

— [GIGAZINE](https://www.gigazine.net/gsc_news/en/20260714-apple-speech-analyzer-benchmark/).

**Parakeet and FluidAudio**
- Parakeet TDT 0.6B v3: CC-BY-4.0, released 14 Aug 2025. It covers 25 European languages: Bulgarian, Croatian, Czech, Danish, Dutch, English, Estonian, Finnish, French, German, Greek, Hungarian, Italian, Latvian, Lithuanian, Maltese, Polish, Portuguese, Romanian, Slovak, Slovenian, Spanish, Swedish, Russian and Ukrainian. It produces word and segment timestamps and adds punctuation and capitalisation automatically. Average Open ASR WER is 6.34%; LibriSpeech test-clean 1.93% — [Hugging Face: nvidia/parakeet-tdt-0.6b-v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3).
- FluidAudio SDK: Apache-2.0. Runs inference on the Neural Engine ("avoiding GPU/MPS entirely") with Parakeet TDT v3 as the default, plus Silero VAD and diarisation. Claims "~190x on M4 Pro (processes 1 hour of audio in ~19 seconds)" and mentions models covering "25 European languages and Japanese" — [GitHub: FluidInference/FluidAudio](https://github.com/FluidInference/FluidAudio). The Core ML model card separately claims about 110× real time on an M4 Pro — [Hugging Face: FluidInference/parakeet-tdt-0.6b-v3-coreml](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml) (snippet). These are conflicting vendor figures, and neither gives an M1 number.

**Whisper hallucination risk**
- About 1% of Whisper transcriptions contained entire hallucinated phrases or sentences, and 38% of those included explicit harms. Hallucinations are more frequent with longer non-vocal durations — [arXiv 2402.08021, "Careless Whisper" (Feb/May 2024; ACM DOI 10.1145/3630106.3658996)](https://arxiv.org/abs/2402.08021).

**Translation models and their licences**
- **NLLB-200 distilled 600M**: licence `cc-by-nc-4.0`, "primarily intended for research", "not released for production deployment" — [Hugging Face: facebook/nllb-200-distilled-600M](https://huggingface.co/facebook/nllb-200-distilled-600M).
- **M2M100 418M**: MIT, "9,900 directions of 100 languages" — [Hugging Face: facebook/m2m100_418M](https://huggingface.co/facebook/m2m100_418M).
- **MADLAD-400 3B**: Apache-2.0, 400+ languages. Research-focused and "not assessed for production use" — [Hugging Face: google/madlad400-3b-mt](https://huggingface.co/google/madlad400-3b-mt).
- **Opus-MT**: code MIT, pre-trained models CC-BY 4.0, Marian-NMT based — [GitHub: Helsinki-NLP/Opus-MT](https://github.com/Helsinki-NLP/Opus-MT).
- **Firefox Translations (Bergamot)**:
  - Runs on-device; code and models under MPL-2.0 — [Wikipedia: Project Bergamot](https://en.wikipedia.org/wiki/Project_Bergamot) (snippet).
  - The models repo, which offered tiny, base and base-memory variants with int8 GEMM, was archived on 15 Dec 2025. Evaluation moved to mozilla/translations, models are hosted on Google Cloud Storage, and they are delivered via Remote Settings — [GitHub: mozilla/firefox-translations-models](https://github.com/mozilla/firefox-translations-models).
- **TranslateGemma** (Google, Jan 2026):
  - Sizes 4B, 12B and 27B; 55 languages (WMT24++), plus about 500 additional pairs trained. The 12B model beats the Gemma 3 27B baseline on MetricX — [Google blog](https://blog.google/innovation-and-ai/technology/developers-tools/translategemma/).
  - The licence is "gemma" and the Hugging Face download is gated by acceptance of Google's usage licence — [Hugging Face: google/translategemma-4b-it](https://huggingface.co/google/translategemma-4b-it). Heise notes it "does not meet the definition of open-source" — [heise](https://heise.de/-11145954) (snippet).
- **Whisper's built-in translate task** only targets English, as the FFmpeg filter's option text shows — [FFmpeg af_whisper.c](https://raw.githubusercontent.com/FFmpeg/FFmpeg/master/libavfilter/af_whisper.c).

### Inferences
- On an 8 GB M1, practical Whisper choices are small (~852 MB RAM) or large-v3-turbo (quantised q5/q8, or WhisperKit's 626 MB compressed build). Full large models (~3.9 GB) risk memory pressure while video is playing. The 2022 CPU numbers (about 8 s of encoder time per 30 s window for large on an M1 mini) show why Metal or Core ML acceleration is mandatory.
- Use a hybrid engine selection, as Inscribe now does: SpeechAnalyzer for its supported languages; Whisper large-v3-turbo for everything else, including Japanese anime; optionally Parakeet v3 for fast European-language passes.
- Always run VAD first and drop segments without speech, to cut the documented silence and music hallucinations.
- The FFmpeg 8 whisper filter is convenient if the app already bundles an FFmpeg built with whisper (it is LGPL-2.1+). It gives less control than calling whisper.cpp directly, for example over word timestamps and model management, and its translate mode is English-only.
- Translation running at the same time as playback suggests small models: Bergamot or Opus-MT (tens to hundreds of MB per pair), or a quantised 4B TranslateGemma. A BF16 4B model is about 8 GB of weights and won't fit on an 8 GB M1 unless quantised; this is arithmetic, not a measured figure.

### Gaps
- No M1 (8 GB) measurement was found for whisper.cpp or WhisperKit large-v3-turbo with Metal or Core ML, for SpeechAnalyzer, or for Parakeet/FluidAudio; all published speed figures are M2, M4 or M1 Ultra.
- SpeechAnalyzer's current (macOS 26.x / 27) language list and Apple Translation framework details are left to the Apple-API researcher; Argmax's "10 languages" figure dates from June 2025.
- No benchmark of on-device subtitle translation quality (Bergamot vs Opus-MT vs TranslateGemma vs Apple Translation) for subtitle-style text was found.

## 6. Metadata and matching: TMDB, TheTVDB, OMDb, Fanart.tv, Trakt; filename parsing; Kodi NFO; anime numbering

### Takeaway
- **TMDB** is the default metadata source for free apps. Its API is free for non-commercial use, with a mandatory logo and notice, a 6-month cache limit and roughly 40 requests/second.
- **TheTVDB** needs either a negotiated licence or a $12/year subscriber PIN from each user.
- **OMDb** data is CC BY-NC.
- **Fanart.tv** uses project and personal keys.
- **Trakt** tightened free-tier limits in 2025–26.
- **Filename parsing**: guessit (LGPLv3, Python) sets the standard. The Rust port "hunch" claims MIT and passes about 78% of guessit's tests. For anime, Anitomy and its Rust ports are MPL-2.0, the same licence as the app.
- **Anime numbering** is solved through the Anime-Lists AniDB↔TVDB/TMDB mapping XML and AniList (90 requests/min, sometimes degraded to 30).

### Cited Findings
**TMDB**
- Terms (last updated 20 Oct 2023):
  - "The license… does not permit any commercial use"; commercial use needs a written agreement.
  - "You must use the TMDB logo", less prominent than your own branding, together with a notice that the app "uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB".
  - Caching "for longer than 6 months" is prohibited.
  - AI/ML training and LLM or chatbot use are treated as commercial or restricted.
  
  — [TMDB API Terms of Use](https://www.themoviedb.org/api-terms-of-use).
- FAQ: "free to use for non-commercial purposes as long as you attribute TMDB". A project is commercial "if the primary purpose is to create revenue for the benefit of the owner". Use "This product uses the TMDB API but is not endorsed or certified by TMDB." in an About or Credits section, with approved logos. There is no SLA. The FAQ says nothing about embedding keys in open-source apps — [TMDB FAQ](https://developer.themoviedb.org/docs/faq).
- Rate limits: "As of December 16, 2019, we have disabled the original API rate limiting (40 requests every 10 seconds.)". Current upper limits "sit somewhere in the 40 requests per second range" and "could change at any time"; clients should respect 429 — [TMDB Rate Limiting](https://developer.themoviedb.org/docs/rate-limiting).
- TV episode groups (alternative orderings such as "Aired Order", type 1) are exposed per show. The other type codes aren't listed on the reference page — [TMDB: TV Series Episode Groups](https://developer.themoviedb.org/reference/tv-series-episode-groups).

**TheTVDB**
- "available for both commercial projects and to individual developers". It offers "significant discounts" for open-source/free projects, and attribution with a direct link is required unless approved. Sample attribution: "Metadata provided by TheTVDB. Please consider adding missing information or subscribing." — [TheTVDB API information](https://thetvdb.com/api-information).
- v4 licensing models: a "negotiated license" for companies, or a "user-subscription model" in which each user of a "subscriber-supported API key" needs a "$12/year TheTVDB subscription" — [GitHub: thetvdb/v4-api](https://github.com/thetvdb/v4-api).
- "All API keys are required to have either a commercial license, or have subscriptions enabled for end users". A user's PIN works across all user-supported projects — [TheTVDB FAQ](https://support.thetvdb.com/kb/faq.php?id=82) (snippet). The subscription is listed at $11.99/year — [TheTVDB subscribe](https://thetvdb.com/subscribe) (snippet).

**OMDb**
- Needs an API key. "All content licensed under CC BY-NC 4.0"; "The Poster API is only available to patrons"; "not endorsed by or affiliated with IMDb.com"; server upgraded 11 Nov 2026 — [omdbapi.com](https://www.omdbapi.com/).
- Free keys allow 1,000 requests/day according to third parties; this isn't stated on the homepage — [Zuplo comparison](https://zuplo.com/learning-center/best-movie-api-imdb-vs-omdb-vs-tmdb) (snippet).

**Fanart.tv**
- A Project key (developer) is required. Users can add a free Personal key, which cuts the image delay to about 2 days (third parties cite about 7 days for project-key-only access); VIP is real-time — [fanart.tv Medium post](https://medium.com/fanart-tv/what-are-fanart-tv-personal-api-keys-472f60222856) (snippet; fetch 403). Commercial terms were not found.

**Trakt**
- The Trakt forum closed and moved in 2026 to support.trakt.tv, roadmap.trakt.tv and r/trakt — [Trakt forum (moved)](https://forums.trakt.tv/t/updating-trakt-limits-for-2026/101592).
- Free-tier limits were tightened in Feb 2025: 2 personal lists of up to 100 items, watchlist and collection capped at 100, and VIP price up 100% — [AlternativeTo news, Feb 2025](https://alternativeto.net/news/2025/2/trakt-tv-has-set-stricter-limits-for-free-users-and-raised-vip-subscription-prices-by-100-) (snippet). A 2026 update raised the free watchlist to 250 — [Trakt forum](https://forums.trakt.tv/t/updating-trakt-limits-for-2026/101592) (snippet). A fair-use policy draft exists — [Trakt forum draft](https://forums.trakt.tv/t/draft-trakt-fair-use-policy-feedback-welcome/100842) (snippet).
- The API returns 429 with Retry-After when rate-limited and 420 when a user exceeds account limits — [Trakt API docs mirror](https://context7.com/trakt/trakt-api/llms.txt) (snippet, third-party mirror).
- For public applications, "The "Up Next" endpoint might be unavailable or return incomplete data"; developer docs are at developer.trakt.tv — [GitHub: trakt/trakt-api](https://github.com/trakt/trakt-api).
- One site claims free accounts are now limited to one connected app (unverified, date unclear) — [TROYPOINT](https://troypoint.com/trakt-limits-users-to-one-connection/) (snippet).

**Filename parsing**
- **guessit**: "licensed under the LGPLv3 license"; relies on the Rebulk rule engine; parses movies and episodes from the filename — [GitHub: guessit-io/guessit](https://github.com/guessit-io/guessit).
- **PTT**: MIT; a Python port of TheBeastLT's JavaScript `parse-torrent-title`; about 40 fields — [GitHub: dreulavelle/PTT](https://github.com/dreulavelle/PTT).
- **hunch** (Rust): the architecture document lists the licence as MIT, with guessit (LGPLv3) as ancestor: "patterns/knowledge ported, engine rewritten" — [hunch ARCHITECTURE.md](https://docs.rs/crate/hunch/1.1.3/source/ARCHITECTURE.md) (snippet). Version 2.1.0 parses "53 properties" and "passes **78.2%** of guessit v4.5.5's 1,631 test cases" (Nov 2026). It uses "linear-time regex only" and has "cross-file context" for CJK and anime filenames — [hunch README](https://docs.rs/crate/hunch/latest/source/README.md). Earlier 1.x releases passed about 81–82% of a 1,309-case suite [superseded] — [docs.rs hunch 1.0.1](https://docs.rs/crate/hunch/1.0.1) (snippet).
- **Anitomy** (C++, anime filenames): MPL-2.0. Ports include anitomy-ng (pure Rust, MPL-2.0, with Python/JS/.NET bindings), rapptz/anitomy-rs (MPL-2.0), anitopy (Python, MPL-2.0) and a Cocoa port (MPL-2.0). Exception: skiptirengu/anitomy-js is MIT — [GitHub: erengy/anitomy](https://www.github.com/erengy/anitomy) (snippet); [docs.rs anitomy-ng](https://docs.rs/crate/anitomy-ng/1.0.6) (snippet); [anitomy-for-cocoa](https://github.com/Atelier-Shiori/anitomy-for-cocoa) (snippet).

**Kodi-style NFO (as implemented by Jellyfin)**
- File names: `movie.nfo` or `<filename>.nfo`, `tvshow.nfo`, `season.nfo`, and `<episode filename>.nfo`.
- `uniqueid` "type attribute specifies id provider"; `<providernameid>` tags are also supported.
- "Local metadata will always be fetched and has priority over remote metadata providers like TMDb."
- Local artwork paths and URLs in NFOs take priority.

— [Jellyfin docs: NFO](https://jellyfin.org/docs/general/server/metadata/nfo/). (The Kodi wiki page itself returned 403.)

**Anime numbering and ID mapping**
- **Anime-Lists/anime-lists** "map information from AniDB to series on TheTVDB and movies on TMDB and IMDB":
  - `defaulttvdbseason` can be `a` when absolute numbering matches.
  - `episodeoffset` is added to each AniDB episode number.
  - `mapping-list` entries carry `anidbseason` (1 regular, 0 specials), `tvdbseason`, `tmdbseason`, `start`, `end` and `offset`.
  - A `before` node positions specials.
  - Users include HAMA (Plex), Ani-Sync (Jellyfin), Kometa, Fribb's lists and the Kodi AniDB scraper.
  - No licence is stated.
  
  — [GitHub: Anime-Lists/anime-lists](https://github.com/Anime-Lists/anime-lists).
- **Fribb/anime-lists** automatically merges anime-offline-database and Anime-Lists into JSON with AniDB, AniList, MAL, Kitsu, TVDB, TMDB and IMDb IDs. One listing shows the last push as 2024-07-30 — [ecosyste.ms: Fribb/anime-lists](https://awesome.ecosyste.ms/projects/github.com%2FFribb%2Fanime-lists) (snippet); [manami-project/anime-offline-database](https://github.com/manami-project/anime-offline-database).
- **AniList API**: "a rate limit of 90 requests per minute" with a burst limiter and a 1-minute timeout when exceeded — [AniList docs](https://docs.anilist.co/guide/rate-limiting) (snippet). Another copy of the docs says it is "currently in a degraded state and is limited to 30 requests per minute" — [AniList gitbook](https://anilist.gitbook.io/anilist-apiv2-docs/docs/guide/rate-limiting) (snippet). A third-party listing says the free tier is for non-commercial use (unverified) — [FreeAPIHub](https://freeapihub.com/apis/anilist) (snippet).
- **AniDB UDP API**: "strict flood protection policy". Using too many UDP ports from one IP within about an hour bans the IP, so clients should pick a fixed local port above 1024. Pings should be no more often than every 5 minutes, clients must be registered, and on a 601 "out of service" reply clients should wait at least 30 minutes — [AniDB wiki: UDP API Definition](https://wiki.anidb.net/Udp) (snippet; fetch 403).
- **TheIntroDB** supports a `mapping` (episode order) parameter and prefers TVDB IDs, which helps with anime season splits — [TheIntroDB npm docs](https://theintrodb.github.io/theintrodb-npm/getting-started.html).

### Inferences
- For an MPL-2.0 desktop app, TMDB is the natural primary source if the project stays non-commercial. If a commercial fork, paid tier or LLM-based feature appears, TMDB's commercial and AI clauses would apply. TheTVDB as default would force users to pay $12/year, so it suits an optional "bring your own PIN" provider. OMDb (CC BY-NC) and Fanart.tv fit as optional providers with user-supplied keys.
- Use a layered matcher:
  1. Local NFO with `uniqueid` (highest priority, as Jellyfin does).
  2. A filename parse with hunch, Rust/MIT, with the licence still to be verified.
  3. Anitomy-family parsing (MPL-2.0) when anime cues appear: release group in brackets, absolute episode numbers, CRC32 tags.
  4. TMDB search with year and type.
  5. For anime, map AniList or AniDB IDs to TMDB/TVDB seasons with the Anime-Lists XML.
- AniDB's flood rules make it unsuitable for bulk lookups from many clients without careful caching and a registered client ID.

### Gaps
- TMDB does not say whether open-source apps may embed one shared API key. Common practice (Kodi, Jellyfin and others shipping a project key) was not verified because the search budget ran out.
- I couldn't verify Trakt's official numeric rate limits, its OAuth device flow, its scrobble "watched" threshold or the claimed one-connected-app limit; developer.trakt.tv is JavaScript-rendered.
- The Kodi wiki NFO page (403) and TMDB's episode-group type codes were not verified.
- Fanart.tv commercial terms are not known.
- hunch's licence in its latest 2.1.0 README was not named; it was confirmed only in the 1.1.x architecture document.

## 7. Forced subtitles, per-show audio/subtitle preference logic, and "What did they say?"

### Takeaway
- **Forced subtitles** are found from container flags and naming ("forced"). When flags are missing, a track with ≤10% as many events as the full track in the same language is probably forced.
- **Preference logic**: Jellyfin's "Smart" mode (show subtitles in the preferred language only when the audio is foreign) plus "remember selections from the previous item" is the clearest public model.
- **"What did they say?"**: Apple TV jumps back 10 s (15 s in 2015-era coverage) and turns subtitles on temporarily. Roku replays with captions until playback catches up to the point where replay was pressed.

### Cited Findings
- **Forced-subtitle heuristics** (forum sources, not a standard):
  - HandBrake's Foreign Audio Search reportedly marks a track "forced only" if it has 10% or fewer subtitles than other tracks. One example compares 165 events with 3,343 (about 5%).
  - Counting subtitle "display changes", or using MediaInfo "Count of Elements" or ffprobe frame counts, helps.
  - The forced flag is "not used very much", tracks can mix forced and non-forced events, and burned-in subtitles can't be detected this way.
  
  — [MakeMKV forum](https://forum.makemkv.com/forum/viewtopic.php?p=62188) (snippet); [FFmpeg-user, Mar 2015](https://ffmpeg.org/pipermail/ffmpeg-user/2015-March/025719.html) (snippet); [Plex forum: Forced Subtitles won't work](https://forums.plex.tv/t/forced-subtitles-wont-work/470268) (snippet).
- **Jellyfin subtitle modes and remembered selections**:
  - Default: "Subtitles are loaded based on the default and forced flags in the embedded metadata."
  - Smart: "Subtitles matching the language preference will be loaded when the audio is in a foreign language."
  - Only Forced: "Only subtitles marked as forced will be loaded."
  - Always Play: "…loaded regardless of the audio language."
  - None: subtitles are off by default but can be turned on manually.
  - "Set audio track based on previous item": "Try to set the audio track to the closest match to the last video." The subtitle equivalent works the same way.
  - Track labels include "Forced/Foreign parts only", "HI/SDH", "AI Translated" and "Machine Translated".
  
  — [jellyfin-web en-us strings](https://raw.githubusercontent.com/jellyfin/jellyfin-web/master/src/strings/en-us.json).
- **Apple TV**: asking Siri "What did she just say?" makes Apple TV 4K skip back 10 seconds and temporarily turn on subtitles (current tvOS guide) — [Apple TV User Guide](https://support.apple.com/guide/tv/atvbd4af2c21/tvos). Coverage from 2015 described a 15-second jump [superseded] — [TIME, 2015](https://time.com/4097458/best-feature-new-apple-tv/) (snippet); [What Hi-Fi](https://www.whathifi.com/features/one-of-the-best-features-of-the-apple-tv-4k-is-one-you-might-not-know-about) (snippet).
- **Roku "Instant replay" caption mode**: captions show from the replay point until playback reaches the position where replay was pressed, and Roku OS 8+ enables captions automatically during the replay interval. It isn't supported by every channel and is disabled during ads — [Roku developer docs: Closed caption](https://developer.roku.com/dev/docs/closed-caption) (snippet). Users describe the replay as about 20 s or about 10 s — [Roku developer forum](https://forum.developer.roku.com/t/instant-replay-feature/4968) (snippet); [Popular Science](https://www.popsci.com/story/diy/roku-tv-tips/) (snippet). Settings path: Settings > Captions > "Instant replay" — [Roku blog](https://www.roku.com/blog/5-things-you-didnt-know-you-can-do-with-your-roku-player-or-roku-tv) (snippet).
- **Subtitle provenance flags**: OpenSubtitles exposes `ai_translated` and `machine_translated` search filters, so a player can prefer human subtitles — [Bazarr opensubtitlescom.py](https://raw.githubusercontent.com/morpheus65535/bazarr/master/custom_libs/subliminal_patch/providers/opensubtitlescom.py).

### Inferences
- Detect forced tracks in this order:
  1. The container forced flag.
  2. Track title or filename tokens ("forced", "foreign", "signs", "signs & songs" for anime).
  3. The event-count ratio against the full track in the same language (≤10–15%) or a very low display-change count.
  4. Optionally, low coverage: subtitle events covering only a small fraction of the time during which on-device speech detection hears speech.
- Per-show language memory: store, per series and per user, the chosen audio language, subtitle language and subtitle kind (full, forced or SDH). Apply "closest match" when the next episode's tracks differ (Jellyfin semantics), with the global preference plus Smart mode as fallback. Per-season overrides help anime, where dub availability changes by season.
- "What did they say?":
  1. Seek back 10 s (Apple's current value).
  2. Turn on the preferred subtitle track, or on-device ASR captions if no track exists, until playback passes the original timestamp (Roku semantics), then hide it again.
  3. Keep a rolling ASR buffer of the last ~30 s so captions are ready instantly. With SpeechAnalyzer or Parakeet running at tens to hundreds of times real time, transcribing a 10–20 s window takes well under a second; this is a projection from the speed factors in Q5, not a measurement.

### Gaps
- HandBrake's official Foreign Audio Search documentation could not be fetched (404 at guessed URLs), so the 10% threshold rests on forum reports.
- No public description was found of how Plex, Infuse or Netflix implement per-show language memory.
- Apple's exact duration for showing temporary subtitles is not documented in the fetched guide.

## Implications for a new Mac player

### Takeaway
Build every signature feature from permissively licensed parts (MIT, Apache, BSD, MPL) or LGPL libraries kept as separate dynamic libraries. Re-implement GPL algorithms (alass, Intro Skipper, Kodi Up Next) from their published descriptions instead of bundling their code. Online services each have terms that shape the design:
- OpenSubtitles: per-user login and quotas.
- TMDB: non-commercial use, attribution, 6-month cache limit.
- TheTVDB: paid.
- OMDb: CC BY-NC.
- IntroDB: ODbL.

### Cited Findings (licence facts that drive the recommendations)
- MPL-2.0 is file-level copyleft. It allows combining with code "under other licenses (open or proprietary) with minimal restrictions" and with BSD and Apache code. Combining with GPL or LGPL code is allowed as a "Larger Work" only if the MPL code is also made available under the (L)GPL. In practice the combined distribution then carries GPL obligations — [Mozilla MPL 2.0 FAQ](https://www.mozilla.org/en-US/MPL/2.0/FAQ/).
- **GPL** (cannot be bundled into an MPL-only distribution):
  - alass and alass-core (GPL-3.0) — [alass-core Cargo.toml](https://docs.rs/crate/alass-core/latest/source/Cargo.toml).
  - Intro Skipper, current and original (GPL-3.0) — [GitHub: intro-skipper](https://github.com/intro-skipper/intro-skipper).
  - sc0ty/subsync (GPL-3.0, archived) — [GitHub](https://github.com/sc0ty/subsync).
  - Kodi Up Next fork (GPL-2.0 or 3.0) — [GitHub](https://github.com/MoojMidge/service.upnext).
  - FFTW, which would make a Chromaprint binary GPL — [Chromaprint README](https://github.com/acoustid/chromaprint).
- **LGPL** (link dynamically):
  - Chromaprint as a whole (LGPL-2.1; its own code is MIT) — [LICENSE.md](https://raw.githubusercontent.com/acoustid/chromaprint/master/LICENSE.md).
  - FFmpeg's whisper filter (LGPL-2.1+) — [af_whisper.c](https://raw.githubusercontent.com/FFmpeg/FFmpeg/master/libavfilter/af_whisper.c).
  - guessit (LGPLv3) — [GitHub](https://github.com/guessit-io/guessit).
- **Permissive**:
  - Algorithms and tools: rusty-chromaprint (MIT) — [Cargo.toml](https://docs.rs/crate/rusty-chromaprint/latest/source/Cargo.toml); ffsubsync (MIT) — [GitHub](https://github.com/smacke/ffsubsync); autosubsync (MIT) — [GitHub](https://github.com/oseiskar/autosubsync); subaligner (MIT) — [GitHub](https://github.com/baxtree/subaligner); PTT (MIT) — [GitHub](https://github.com/dreulavelle/PTT).
  - Speech: whisper.cpp (MIT) — [GitHub](https://github.com/ggml-org/whisper.cpp); Whisper large-v3-turbo weights (MIT) — [HF](https://huggingface.co/openai/whisper-large-v3-turbo); WhisperKit (MIT) — [GitHub](https://github.com/argmaxinc/WhisperKit); FluidAudio (Apache-2.0) — [GitHub](https://github.com/FluidInference/FluidAudio).
  - Translation: M2M100 (MIT) — [HF](https://huggingface.co/facebook/m2m100_418M); MADLAD-400 (Apache-2.0) — [HF](https://huggingface.co/google/madlad400-3b-mt).
- **Same licence as the app (MPL-2.0)**: the Anitomy family — [docs.rs anitomy-ng](https://docs.rs/crate/anitomy-ng/1.0.6) (snippet); Bergamot — [Wikipedia](https://en.wikipedia.org/wiki/Project_Bergamot) (snippet).
- **Attribution or restricted models and data**:
  - Parakeet v3 (CC-BY-4.0) — [HF](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3).
  - Opus-MT models (CC-BY 4.0) — [GitHub](https://github.com/Helsinki-NLP/Opus-MT).
  - NLLB (CC-BY-NC-4.0, research only) — [HF](https://huggingface.co/facebook/nllb-200-distilled-600M).
  - TranslateGemma (Gemma terms, gated) — [HF](https://huggingface.co/google/translategemma-4b-it).
  - OMDb (CC BY-NC 4.0) — [omdbapi.com](https://www.omdbapi.com/).
  - IntroDB data (ODbL) — [IntroDB terms](https://introdb.app/docs/terms).
  - TMDB (non-commercial licence, logo and notice, ≤6-month cache) — [TMDB terms](https://www.themoviedb.org/api-terms-of-use).
  - TheTVDB (licence or $12/year per-user subscription) — [v4-api](https://github.com/thetvdb/v4-api).

### Inferences (recommended approach per feature)
1. **Skip Intro and Skip Recap.** Run a layered resolver per episode and cache results per file (keyed by file hash plus duration, as Plex and TheIntroDB do):
   1. Named chapters, using regexes like Intro Skipper's plus "Recap" and "Previously".
   2. Community databases. Use TheIntroDB (prefer TVDB or TMDB IDs plus `durationMs`; check its terms first) and IntroDB (ODbL; commercial use is allowed "with reasonable usage"). For anime, use AniSkip keyed by MAL ID, mapped from AniList.
   3. A local Chromaprint comparison across the season's episodes, using rusty-chromaprint (MIT) or Chromaprint built with vDSP and dynamically linked (LGPL). Re-implement Intro Skipper's documented parameters (first min(25%, 10 min); at most 6 differing bits per 0.128 s point; 3.5 s gap tolerance; 15–120 s; snap to silence) without copying its GPL code.
   4. Recap candidates from matching the opening minutes of episode N against episode N−1. This is experimental.
   
   Show the skip button about 5 s before the segment and hide it about 10 s in (Intro Skipper defaults). Let users correct markers and store their edits separately from automatic ones, following Intro Skipper's "source of truth plus suppression" model.
2. **Skip Credits and Up Next.** Detect the start of credits from chapter names, the community databases, and visual checks on the last 5–15 minutes of hardware-decoded keyframes:
   - black or uniform frames (≥85% black);
   - frame entropy;
   - text detection (OCR);
   - for anime, the recurring ending theme via Chromaprint.
   
   Start the Up Next countdown at the first credits marker and mark the episode watched there (Plex's model). Fall back to 30 s before the end (Kodi's default). Offer "Watch credits" for post-credits scenes. Optionally add Netflix's still-watching check after 3 auto-played episodes and 90 minutes.
3. **Subtitle auto-sync.** Port ffsubsync's MIT algorithm (10 ms speech masks, FFT cross-correlation, frame-rate ratio set plus golden-section search) to Swift or Rust. Use on-device speech or VAD output as the audio signal, and write an original split-aware DP for ad-break edits rather than linking GPL alass-core. Auto-run sync after every download; alass found about half of random OpenSubtitles.org files mistimed.
4. **Finding subtitles.**
   - **OpenSubtitles.com** as the primary source: register an API consumer, send "AppName/version" as the User-Agent, have users sign in with their own account so quotas are personal, use the `base_url` returned by login, search by hash plus IMDb/TMDB plus season/episode first, filter `ai_translated` and `machine_translated` by preference, and handle 406, 429 and 410 gracefully.
   - **Jimaku** for Japanese anime (AniList- or TMDB-keyed; Whisper-generated files are banned, which keeps quality up).
   - **Subdl** as an optional second source; it needs an API key and paid tiers exist.
   - Don't rely on Podnapisi or SubSource without verified terms. Subscene no longer exists.
5. **On-device AI subtitles.** Engine routing:
   - Apple SpeechAnalyzer where the language is supported (fastest, and best English WER in independent tests).
   - Otherwise Whisper large-v3-turbo through whisper.cpp with Metal and Core ML, or WhisperKit. Quantised, or the 626 MB compressed build, on 8 GB machines.
   - Optionally Parakeet v3 via FluidAudio for European languages (credit NVIDIA under CC-BY-4.0).
   
   Always gate with VAD (Silero or Apple's) to suppress hallucinations, and mark AI captions as such in the UI. FFmpeg 8's `whisper` filter is only worth using if the app already ships an LGPL FFmpeg built with `--enable-whisper`.
6. **Translation.** Prefer Apple's on-device Translation framework (details from the Apple-API researcher). For pairs it doesn't cover, fall back to Bergamot or Firefox models (MPL-2.0; same licence as the app; check the current model-hosting terms) or Opus-MT (credit under CC-BY). Avoid NLLB (non-commercial, research-only). Treat TranslateGemma as an optional user download under Gemma terms; a 4B model needs quantisation to fit an 8 GB M1.
7. **Metadata.**
   - TMDB as primary. Show the TMDB logo plus "This product uses the TMDB API but is not endorsed or certified by TMDB." in About or Credits. Refresh cached data at least every 6 months. Keep the project non-commercial, or negotiate a licence.
   - Optional user-keyed providers: TheTVDB (user PIN), Fanart.tv (personal key) and OMDb (user key, non-commercial).
   - Anime: AniList (respect 90/min, possibly 30/min) plus the Anime-Lists mapping XML. AniDB only through a registered client with heavy caching.
   - Trakt scrobbling as an opt-in OAuth integration that respects 429 and 420 and free-tier limits.
8. **Filename parsing.** Use hunch (Rust; confirm its MIT licence for the current version) for general titles and anitomy-ng or anitomy-rs (MPL-2.0) for anime, with Kodi-style NFO `uniqueid` taking precedence. Don't embed guessit's Python runtime; use its test corpus as an accuracy benchmark instead.
9. **Forced subtitles, language memory and "What did they say?"** Default to Smart mode. Detect forced tracks using flag, then name, then the ≤10% event-count ratio. Remember audio and subtitle language and kind per show, choosing the closest match each episode. Implement "What did they say?" as a 10 s rewind with captions shown until playback passes the original position, using the existing track or a rolling on-device ASR buffer.

### Gaps
- A lawyer should confirm whether shelling out to a user-installed GPL binary (for example an `alass` executable) is acceptable for an MPL-2.0 app. The MPL FAQ covers source combination, not that case.
- Unverified service terms that could change recommendations:
  - TheIntroDB's terms and data licence.
  - AniSkip's terms.
  - OpenSubtitles' rules for open-source apps and the exact free quota (10 vs 20).
  - Subdl's free-tier limits.
  - Trakt's current rate limits and whether free accounts are limited to one connected app.
  - TMDB's stance on API keys embedded in open-source clients.
  - Fanart.tv's commercial terms.
- No M1 (8 GB) benchmarks were found for Chromaprint season analysis, visual credits detection, any subtitle-sync tool, whisper.cpp or WhisperKit large-v3-turbo with acceleration, SpeechAnalyzer, or FluidAudio/Parakeet. Plan an in-house benchmark pass on M1 hardware.
- The search budget was exhausted before an independent comparison of sync tools or translation-model quality on subtitle text could be run.
