# Streaming browse, home and detail-page design, and Apple's media-app visual language (status: 11 December 2026)

*How these notes were made.* Researched 11 Dec 2026. Primary sources come first: Apple's Human Interface Guidelines (pulled directly from Apple's documentation data, with change logs up to October 2026), Apple Newsroom, Apple Support, WWDC session pages, Netflix Tudum, Help and Newsroom, Amazon, and Disney/WBD coverage. **"(search summary)"** marks a claim taken from a search-engine result summary when the page itself could not be fetched (403 errors or timeouts). Treat those as lower confidence. Dates in **[brackets]** show when a design shipped or was announced. **SUPERSEDED** marks designs that are no longer current. The session's web-search budget ran out before every lead could be followed, so the remaining gaps are listed in each section. Opinions are labelled "Opinion".

---

## 1. Home screens: hero/billboard, rows, Continue Watching/Up Next, Top 10, personalisation, artwork personalisation, autoplaying previews

### Takeaway
By 2026 every major service uses the same home template: a large hero or preview area, then horizontal rows ("shelves") of artwork, with a resume row and a personal hub near the top. Personalisation now runs in real time or is AI-driven. The main fights are over **density and autoplay**. Netflix's 2025 TV home has bigger, auto-expanding tiles that play previews, and it shows fewer titles per row. It drew a sustained backlash. By Nov 2026 Netflix was testing a version that takes video out of the tiles and goes back to six tiles per row. Artwork is the single biggest driver of choice: in Netflix's research it took over 82% of browsing attention. That is why Netflix personalises artwork for each member, and it explicitly guards against "clickbait" images.

### Cited Findings
**Netflix (TV home, current)**
- [Announced 7 May 2025; global rollout from 19 May 2025] A persistent top bar replaced the left menu, with shortcuts to Search, Shows, Movies, Games and My Netflix. Rows update in real time as people browse and watch: engaging with a romcom can surface a "Romantic Comedy Movies" row. — [Netflix Tudum: new TV layout](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)
- "My Netflix" is the personal hub: Continue Watching, My List, Remind Me ([Tudum](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)), plus trailers watched, downloads and rated titles. Categories left the main menu, and genre and theme filtering now lives inside Search. A thumbs-up adds similar-title rows further down the home page. — [Netflix Tudum: homepage user guide](https://www.netflix.com/tudum/articles/netflix-new-homepage-layout-user-guide)
- A focused tile previews the synopsis, runtime, award wins, Top 10 history and key cast before you press play ([Tudum](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)). Tiles carry call-outs such as "Emmy Nominee", "Highly Rewatched" and "Cult Favorite". — [Tudum user guide](https://www.netflix.com/tudum/articles/netflix-new-homepage-layout-user-guide)
- Testing began in June 2024. Static tiles became boxes that expand when selected. Netflix took about 11 months from first test to global rollout. — [What's on Netflix, 3 Nov 2026](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)
- **Backlash [June 2025]:**
  - Rows that used to show about seven posters now show far fewer.
  - Boxes expand and autoplay previews.
  - Some users' phones now show more titles than their TVs.
  - New & Popular (which held Top 10 and upcoming releases) and Categories were removed.
  - My Netflix and Home look nearly identical, and My List now scrolls vertically.
  - The Games tab takes a whole tab despite little use.

  Netflix's Chief Product Officer, Eunice Kim, said the design had been tested since 2024 and that members who gave feedback preferred it. — [What's on Netflix, 6 Jun 2025](https://www.whats-on-netflix.com/news/netflixs-new-ui-update-sparks-backlash-as-global-rollout-continues/)
- Opinion (critical): a TechRadar headline calls the new UI "borderline unusable" (search summary). — [TechRadar](https://techradar.com/streaming/the-new-ui-is-borderline-unusable-netflix-subscribers-are-still-complaining-about-the-app-re-design-and-im-100-percent-with-them)
- Opinion (supportive): Tom's Guide argued that fewer titles on screen feel less cluttered (search summary). — [Tom's Guide](https://www.tomsguide.com/entertainment/netflix/netflixs-updated-homepage-is-getting-pushback-from-some-users-heres-why-its-exactly-what-the-service-needs)
- **[Test from 3 Nov 2026]** Netflix is testing a TV layout that moves the menu back to a slim left icon rail. Video no longer plays inside the tile. Instead it plays larger near the top of the screen, overlaid with the title logo, genre, season count, maturity rating and synopsis. That lets each row show six titles again. The "New Season" and "#1 in Shows" labels stay, and so do the **rounded tiles and adaptive background colours**. Categories had already come back as a row. — [What's on Netflix, 3 Nov 2026](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)
- Autoplay previews can be switched off per profile (Manage Profiles on mobile; Profiles > Playback settings on the web). iPads and some older TVs don't support preview autoplay. — [Netflix Help](https://help.netflix.com/en/node/2102)
- [Mobile, from 29 Apr 2026] Netflix's biggest mobile redesign in years centres on a vertical short-video feed ("Clips"). Search moved to the centre of the bottom bar, and notifications sit behind a bell (search summary; the Fast Company page returned a 403). — [Fast Company](https://www.fastcompany.com/91534522/netflix-goes-vertical-with-its-new-mobile-app); [Neowin](https://www.neowin.net/news/netflixs-redesigned-app-has-that-one-feature-you-might-take-for-granted/). TechCrunch framed the redesign as competing with social platforms for daily engagement (headline, 20 Jan 2026). — [TechCrunch](https://techcrunch.com/2026/01/20/netflix-to-redesign-its-app-as-it-competes-with-social-platforms-for-daily-engagement)

**Artwork and artwork personalisation (Netflix)**
- [Older: 3 May 2016, based on 2014 research; still the most-cited data]
  - Artwork was the biggest influence on what members chose to watch.
  - It took over 82% of their focus while browsing.
  - Members spent an average of 1.8 seconds on each title.
  - If a member's attention isn't caught within about 90 seconds, they are likely to leave.
  - Expressive, complex faces beat stoic ones.
  - Win rates dropped once an image showed more than three people.
  - Villains and recognisable characters did well.
  - The winning art varied by region.

  — [Netflix Newsroom, "The Power of a Picture"](https://about.netflix.com/en/news/the-power-of-a-picture)
- Netflix picks an image for each member and title using contextual bandits, a form of online learning, instead of fixed A/B tests. In the Good Will Hunting example, romance viewers see Matt Damon and Minnie Driver, while comedy viewers see Robin Williams. Netflix checked engagement quality so it would not learn to favour **"clickbait" images** that start plays but lead to poor viewing. Personalised bandits gave a significant lift over unpersonalised ones. — [Reforge summary of the Netflix TechBlog article by Chandrashekar, Amat, Basilico and Jebara](https://www.reforge.com/blog/brief-netflix-artwork-personalization-through-multi-armed-bandit-testing); original [Netflix TechBlog](https://netflixtechblog.com/artwork-personalization-c589f074ad76) (blocked to automated fetch); [QCon SF 2018 slides](https://qconsf.com/sf2018/system/files/presentation-slides/2018-11_-_qcon_artwork_personalization_talk.pdf)

**Prime Video**
- **SUPERSEDED [18 Jul 2022]:**
  - Side navigation on living-room devices: Home, Store, Find, Live TV, Free with Ads, My Stuff.
  - A blue checkmark meant "included with Prime"; a shopping-bag icon meant rent, buy or subscribe.
  - A Top 10 chart, a Continue Watching row, and a "Super Carousel" with larger poster art.
  - The stated aim was a home that felt less busy and overwhelming.

  — [About Amazon](https://www.aboutamazon.com/news/entertainment/prime-video-makes-it-easier-to-find-your-favorite-content)
- **[23 Jul 2024; the current baseline]**
  - A top "content bar": Home, Movies, TV Shows, Sports, Live TV, then a dedicated "Prime" tab and the add-on subscriptions.
  - A hero rotator for each section, with **video previews that autoplay** in the hero on living-room devices. Live TV stations also autoplay.
  - New animations, faster page transitions and zoom effects.
  - AI "Made for you" rows (Amazon Bedrock) and AI-generated synopses.

  — [Engadget](https://www.engadget.com/prime-video-gets-a-much-needed-ui-overhaul-with-a-new-content-bar-and-ai-recommendations-120019397.html)
- Prime Video's VP of design, Kam Keshmiri, said finding content people already had access to had been more friction-filled than it needed to be. The goal was to "get out of the way", with search reachable within two clicks and an "included with Prime" label. — [TheWrap, 7 Aug 2024](https://www.thewrap.com/prime-video-app-update-amazon-kam-keshmiri-interview)

**Apple TV app**
- Continue Watching shows what you've started or plan to watch, in the order you're most likely to want it. Live games for teams you follow come first. **When an episode finishes, the next episode appears in the row automatically.** — [Apple Support](https://support.apple.com/en-mz/guide/tv/aside/atvba8212fef/tvos)
- [iOS 18.1, Sept 2024] "Up Next" was renamed **Continue Watching** (SUPERSEDED name: Up Next), and a separate Watchlist was added (search summary). — [9to5Mac](https://9to5mac.com/2024/09/24/apple-tv-app-adds-separate-watchlist-in-ios-18-1-beta/)
- [tvOS 26.4, 18 Mar 2026] "Genius Browse" added recommendations across several suggested categories. Commenters worried it would add ads or push services they don't pay for. They asked instead for a dedicated Continue Watching view and better Watchlist management. — [MacRumors](https://forums.macrumors.com/threads/apple-adds-genius-browse-movie-and-tv-recommendations-to-apple-tv-in-tvos-26-4.2479520/)

**Disney+**
- [Announced 2 Oct 2025] The redesign brought:
  - A "For You" home for recommendations and continue watching.
  - **Video in the hero carousel.**
  - Badges such as "Season Finale", "New Series" and "New Movie".
  - Cinematic-style poster artwork and a dynamic row of recent titles from each brand.
  - More prominent profiles and an upgraded personalisation algorithm.

  — [9to5Mac](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/). Headline: "Disney+ gets redesign with autoplay videos". — [heise](https://heise.de/-10714621)

### Inferences
- The shared template is: hero or preview area → resume row → themed rows → a personal hub (watchlist and history). It is now so common that users expect it. Disney+'s For You home was described as "very similar" to Apple's TV app and to Netflix's redesign ([9to5Mac](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/)).
- Netflix's November 2026 test points to a fix for the density-versus-preview conflict. Keep the grid dense and static, and show the preview in one larger area at the top that changes with focus. This fits "depth only on demand".
- Apple folds "Up Next" into Continue Watching by promoting the next episode automatically. For a local library this one rule covers most of the "Up Next" need with a single row.
- Top 10 depends on audience data that a personal library doesn't have. The honest replacements are personal signals: recently added, recently watched, unwatched, and long unwatched.
- Bandit-driven artwork personalisation can't be done locally and isn't needed. What carries over is the evidence that artwork dominates choice. So: excellent default art, plus a per-title choice of art. Netflix's warning about "clickbait" art supports sticking to official art (inference).

### Gaps
- I found no primary source on how heroes behave (rotation interval, sound on or off, whether they pause on focus) for Netflix, Prime Video or Disney+.
- Reddit threads were not fetched. Sentiment here comes from journalists' summaries.
- I could not fetch the original Netflix TechBlog article, which blocks automated access, so its exact date and the Pulp Fiction example are unverified.
- I found nothing on HBO Max's home-screen design in 2026.

---

## 2. Detail pages for films vs shows: seasons and episodes, thumbnails, progress and watched states, cast and crew, extras, "more like this", play/resume labels

### Takeaway
There is less documented detail on detail pages than on home screens. The services are pushing detail-page information *forward* into the browse tile or preview (synopsis, runtime, awards, cast, season count). They use episode-state badges ("New Season", "Season Finale"), and on tvOS the system player carries Info, Episodes and Chapters tabs. Apple's HIG is explicit on behaviour: resume automatically without asking, resume at the last stop point, and when playback ends, land on the detail page with a resume option. I could not verify how play and resume buttons are labelled.

### Cited Findings
- Netflix tiles and preview show synopsis, runtime, award wins, Top 10 history and key cast ([Tudum](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)). In the Nov 2026 test, the large preview shows logo, genre, **season count**, maturity rating and synopsis ([What's on Netflix](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)).
- Show-state badges: Netflix uses "New Season" and "#1 in Shows" ([What's on Netflix](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)). Disney+ uses "Season Finale", "New Series" and "New Movie" ([9to5Mac](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/)).
- Prime Video's show and film descriptions are now AI-generated so they can be read without scrolling [Jul 2024]. — [Engadget](https://www.engadget.com/prime-video-gets-a-much-needed-ui-overhaul-with-a-new-content-bar-and-ai-recommendations-120019397.html)
- Apple TV app: the next episode appears in Continue Watching automatically when an episode ends. — [Apple Support](https://support.apple.com/en-mz/guide/tv/aside/atvba8212fef/tvos)
- **HIG, Playing video (primary):** [HIG: Playing video](https://developer.apple.com/design/human-interface-guidelines/playing-video)
  - The tvOS and visionOS system player has transport controls (subtitles, audio language, favourite or add to library). Below them are content tabs such as **Info, Episodes and Chapters**.
  - Custom tabs are for supplementary information or recommendations. Keep each action to one or two steps.
  - **Resume automatically, without asking**, from the previous end time.
  - When people **exit playback, show the detail view of what they just watched, with an option to resume.**
  - Don't put splash screens, detail screens or intro animations between choosing something and playing it.
  - If loading takes more than about 2 seconds, use a black screen with a centred spinner.
  - Show video at its original aspect ratio. By default, 2:1–2.40:1 fills the screen, while 16:9 and ultrawide video fit the screen.
  - Space should play and pause.
- Profiles: if a play request names a profile, switch to it first; if it doesn't, ask the viewer to pick one ([HIG: Playing video](https://developer.apple.com/design/human-interface-guidelines/playing-video)). tvOS apps should switch profiles automatically when the viewer changes ([HIG: Designing for tvOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-tvos)).
- YouTube on TV [Dec 2025] moved video info into a "Description" button. Dubbing details, products for sale and similar extras had been cluttering the main playback screen. — [Android Authority](https://www.androidauthority.com/youtube-ui-tv-3625044/)
- Criterion Channel: a reviewer praised collections that group films with related bonus features (search summary of a Google Play review). Design essays describe each collection as carrying a short written essay; these are illustrative opinion pieces, not verified screenshots. — [desirabilitylab](https://desirabilitylab.com/backfill/backfill-2023-130-criterion-channel-interface)
- MUBI [older: 2014 iPad app]: each film's detail view included MUBI's own editorial "review". — [The Next Web](https://thenextweb.com/news/mubi)

### Inferences
- **Films vs shows.** A film page is one decision: play or resume, with context such as synopsis, cast and crew, and file facts. A show page is a navigation problem: season → episode → resume point. The streaming pattern, plus Apple's player tabs, suggests a show page has three parts. At the top, a primary "resume next" action. Below it, a season selector with an episode list. Each episode row has a still, title, runtime, synopsis and its own progress or watched state.
- The HIG's "return to the detail page with resume after exiting playback" rule gives a local player a clear loop: library → detail → play → detail (with the next episode or resume now highlighted).
- "More like this" relies on catalogue-scale recommendations. Locally it becomes "More in your library", ranked by shared director, cast, collection or genre from TMDB metadata (inference; TMDB's data model wasn't researched here).
- Extras: locally these are whatever sits beside the main file (trailers, featurettes, commentaries). Criterion's "film plus related bonus features" grouping is the closest model (inference).

### Gaps
- **I could not source how play and resume buttons are labelled.** For example: "Resume" vs "Continue", "Play S2, E3", or a separate "Play from beginning". This needs hands-on screenshots of the Apple TV app (Mac and tvOS), Netflix, Disney+ and HBO Max. This machine runs Darwin 27.2 (macOS 27.2), so the Mac TV app can be inspected directly.
- I found no primary documentation of episode-list anatomy (thumbnail size, progress-bar style, watched checkmarks), cast and crew layouts, or extras sections for any service.
- I found nothing on how services show "partially watched" vs "watched" thresholds, such as the percentage at which a title counts as watched.

---

## 3. Navigation and search: sidebar vs top tabs, instant search, watchlists, profiles

### Takeaway
On TVs, services swing between top bars and left rails. Netflix moved to a top bar in 2025 and is testing a left rail again in Nov 2026. Prime Video went from a side nav in 2022 to a top bar in 2024. Max/HBO Max moved its TV menu to the left. Disney+ added a top For You and brand bar while keeping a vertical side menu. Apple's TV app has used a sidebar since tvOS 17.2 (2023), and the sidebar is still there in tvOS 27.x. On Mac and iPad, Apple's direction is a floating Liquid Glass sidebar in a split view. Search goes in the trailing toolbar or at the top of the sidebar, with instant results, recent searches, scopes or tokens, and a proper empty state (WWDC26).

### Cited Findings
- Netflix: top bar [May 2025] ([Tudum](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)). Left-rail test [Nov 2026]: the rail expands into a panel with profile and "Switch Profile" at the top, then Search, Home, Shows, Movies, Games and My Netflix. The writer argues that moving left to the start of a row is a more natural way back to the menu than moving up to a top bar (opinion). — [What's on Netflix](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)
- Prime Video: side nav [2022, SUPERSEDED] ([About Amazon](https://www.aboutamazon.com/news/entertainment/prime-video-makes-it-easier-to-find-your-favorite-content)) → top content bar [2024] ([Engadget](https://www.engadget.com/prime-video-gets-a-much-needed-ui-overhaul-with-a-new-content-bar-and-ai-recommendations-120019397.html)).
- Max/HBO Max (TV): the Home, Series, Movies, HBO, sports and CNN sections moved from the top of the page into a left-side menu on U.S. adult profiles. This dates from the Max era, around late 2024 to early 2025; exact date unverified (search summary; the press page returned 403). — [WBD press release](https://press.wbd.com/ca/media-release/hbo-max/new-max-navigation-menu-launches-today); [9to5Google, 30 Jan 2025](https://9to5google.com/2025/01/30/max-google-tv-redesign/)
- Disney+: a top bar with For You, Disney+, Hulu and ESPN. You only see tabs for services you subscribe to. A "Live" tab sits in the vertical side menu. — [9to5Mac, 2 Oct 2025](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/). The top bar appears only on TV devices, not on phone or web (search summary). — [The Streamable](https://thestreamable.com/disney-plus-new-favorite-feature-navigation-bar-espn-hulu)
- Apple TV app on tvOS: [tvOS 17.2, Dec 2023] top navigation moved into a left sidebar with Search, Watch Now, Apple TV+, MLS, Sports, Store and Library. Profiles switch at the top of the sidebar (search summary). — [MacRumors](https://macrumors.com/2023/10/26/apple-tv-app-redesign-tvos-17-2); [AppleInsider](https://appleinsider.com/articles/23/11/01/hands-on-with-the-apple-tv-app-redesign-in-tvos-172). In tvOS 27 [14 Sep 2026], Podcasts was rebuilt with sidebar navigation ([9to5Mac](https://9to5mac.com/2026/09/14/tvos-27-available-now-for-apple-tv-4k-heres-everything-new/)). In tvOS 27.2 [Oct 2026], Settings sits in the Apple TV app's sidebar (search summary). — [9to5Mac](https://9to5mac.com/2026/10/26/tvos-27-2-just-launched-for-apple-tv-4k-heres-whats-new/)
- Apple TV app on Mac and iPad: in iPadOS and macOS 26, updated sidebars make apps such as Apple TV feel more immersive. They refract the content behind them and reflect surrounding content and wallpaper. — [Apple Newsroom, 9 Jun 2025](https://www.apple.com/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/). AppKit gives split-view sidebars and inspectors the glass material automatically, and the sidebar glass floats over the next pane's content (search snippet). — [WWDC25 session 310](https://developer.apple.com/videos/play/wwdc2025/310/)
- **HIG, Sidebars (primary; last updated 8 Jun 2026):** [HIG: Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars)
  - Extend rich content under the sidebar by letting it scroll beneath, or with a *background extension effect* that mirrors and blurs the nearby content.
  - Let people customise what's in the sidebar.
  - Show no more than two levels of hierarchy.
  - Use SF Symbols for icons.
  - Let people hide the sidebar, but don't hide it by default.
  - On macOS, row size follows the system sidebar-size setting. Don't put critical items at the bottom, and consider collapsing the sidebar automatically when the window narrows.
  - Sidebar icons default to the app or system accent colour; use fixed colours sparingly.
- **HIG, Tab bars (last updated 8 Jun 2026):** on iPadOS the tab bar sits near the top and can convert to a sidebar ("sidebarAdaptable"). A dedicated search tab can go at the trailing end. Prefer a sidebar, or a tab bar that adapts into one, for complex apps. — [HIG: Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars)
- **WWDC26 "Design intuitive search experiences" (session 292):** [WWDC26 session 292](https://developer.apple.com/videos/play/wwdc2026/292/)
  - Before anyone types, Apple TV's Search tab shows genres and categories.
  - On iPad and Mac, put the primary search field in the trailing toolbar (split-view apps), at the top of the sidebar, or as a Search item in the sidebar.
  - Show relevant results as soon as typing starts, with a small number of predictive suggestions that visibly complete what was typed.
  - On Mac, recent searches appear in a menu. Let people remove them individually or clear them all.
  - Narrow results with a scope bar, filters and **tokens**, which can be combined (for example a place and a year). Tokens are hard to discover, so pair them with visible filters.
  - Never show a blank results view. Use the content-unavailable view and repeat the search text so typos are easy to spot.
- Netflix: genre and theme filtering lives inside Search ([Tudum user guide](https://www.netflix.com/tudum/articles/netflix-new-homepage-layout-user-guide)). Netflix also tested a generative-AI "mood" search, first as an iOS beta (search summary). — [MacRumors, 7 May 2025](https://www.macrumors.com/2025/05/07/netflix-redesigned-tv-experience/)
- Watchlists:
  - Apple split the Watchlist from Continue Watching in iOS 18.1 (search summary) ([9to5Mac](https://9to5mac.com/2024/09/24/apple-tv-app-adds-separate-watchlist-in-ios-18-1-beta/)).
  - Netflix's My List and Remind Me live in My Netflix ([Tudum](https://www.netflix.com/tudum/articles/netflix-new-tv-layout)).
  - In the June 2025 backlash, users complained that My List now scrolls vertically ([What's on Netflix](https://www.whats-on-netflix.com/news/netflixs-new-ui-update-sparks-backlash-as-global-rollout-continues/)).
- Profiles: tvOS 26 can show the profile picker whenever Apple TV wakes ([Apple Newsroom](https://www.apple.com/newsroom/2025/06/apple-tv-brings-a-beautiful-redesign-and-enhanced-home-entertainment-experience/)). Disney+ made profiles more prominent so it's clear which one is active ([9to5Mac](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/)).

### Inferences
- The TV back-and-forth (top bar vs left rail) is about remote-control ergonomics. On a Mac with a pointer, keyboard and resizable windows, Apple's guidance and its own TV app point clearly to a **leading sidebar in a split view**, with search in the toolbar or at the top of the sidebar.
- A personal library has a small, stable set of destinations: Home, Films, Shows, Collections, sources and drives, plus search. That fits the HIG's limit of two sidebar levels. Making the sidebar customisable (HIG) lets people hide sections they don't use.
- Netflix's lesson from removing Categories and its later partial reversal: don't remove a browsing path people rely on, even if a smarter one replaces it.
- Tokens from WWDC26 map well onto library filters such as genre, year or decade, director, "unwatched" and "4K/HDR".

### Gaps
- I found no hands-on description of the **Mac** Apple TV app's sidebar items in macOS 26 or 27 (labels, order, whether Search is a sidebar item or a toolbar field). Inspecting it on this Mac would settle it.
- iPad Apple TV app specifics (tab bar vs sidebar default) were not found.
- I found no primary source for HBO Max's current (2026) navigation.

---

## 4. Visual language: typography, colour, cards and focus, motion, density, loading and empty states

### Takeaway
The streaming services use dark, artwork-first canvases. Vertical "cinematic" posters (Apple and Disney+, 2025) raise density, and Netflix uses rounded tiles with background colour drawn from the artwork. Motion (expansion, zoom, page transitions) is now standard, and users partly resent it. Apple's system is restrained:
- SF Pro, with New York as the serif.
- Colour comes from content, not from the controls.
- Liquid Glass only on controls and navigation.
- Corner radii nest concentrically.
- Focus is parallax on tvOS and a ring or highlight on Mac.
- Motion is purposeful and can be cancelled.
- Loading is black with a spinner, and empty searches get an explicit message.

### Cited Findings
- Apple TV app [iOS/tvOS/macOS 26, fall 2025]: cinematic, vertical poster art shows more titles at once. Liquid Glass buttons and menus, plus translucent player controls that float over the video. — [9to5Mac, 16 Jul 2025](https://9to5mac.com/2025/07/16/apples-tv-app-gets-fresh-design-in-ios-26-and-tvos-26-heres-whats-new/); [Apple Newsroom](https://www.apple.com/newsroom/2025/06/apple-tv-brings-a-beautiful-redesign-and-enhanced-home-entertainment-experience/)
- Disney+ [Oct 2025]: cinematic-style poster artwork. — [9to5Mac](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/)
- Netflix: rounded tiles and **adaptive background colours**, kept in the Nov 2026 test. — [What's on Netflix](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)
- Prime Video [Jul 2024]: new animations, faster page transitions and zoom effects. — [Engadget](https://www.engadget.com/prime-video-gets-a-much-needed-ui-overhaul-with-a-new-content-bar-and-ai-recommendations-120019397.html)
- **Typography (HIG, primary):** [HIG: Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
  - Default and minimum sizes: macOS 13 pt / 10 pt; tvOS 29 pt / 23 pt.
  - SF Pro is the system font on macOS and tvOS. The HIG says the New York serif is available to Mac apps built with Mac Catalyst. macOS doesn't support Dynamic Type.
  - macOS text styles: Large Title 26/32, Title 1 22/26, Title 2 17/22, Title 3 15/20, Headline 13 (bold), Body 13/16, Callout 12, Subheadline 11, Footnote and Captions 10.
  - tvOS text styles: Title 1 76/96, Title 2 57, Title 3 48, Headline 38, Callout 31, Body 29, Captions 25 and 23.
  - tvOS 27 added system-wide Dynamic Type ([9to5Mac](https://9to5mac.com/2026/09/14/tvos-27-available-now-for-apple-tv-4k-heres-everything-new/); [WWDC26 session 221](https://developer.apple.com/videos/play/wwdc2026/221/)).
- **Colour on Liquid Glass (HIG, updated 16 Dec 2025):** [HIG: Color](https://developer.apple.com/design/human-interface-guidelines/color)
  - Glass has no colour of its own; it takes colour from the content behind it.
  - Small bars (toolbars, tab bars) switch between light and dark, with monochrome labels. Large elements such as sidebars are more opaque.
  - Use colour sparingly, mainly for primary actions: tint the button's background, not its glyph.
  - **If the content is colourful, keep toolbars monochrome.**
  - Make sure the content's resting state (the top of a scroll view) stays legible under controls.
- **Materials (HIG, updated 9 Sep 2025):** [HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
  - Liquid Glass is for the controls and navigation layer only. **Don't use it in the content layer**, and use it sparingly.
  - There are two variants. *Regular* blurs and adjusts what's behind it, and suits text-heavy surfaces such as sidebars and popovers. *Clear* is highly translucent and is meant for controls over photos and video.
  - Over bright media, add a **35% dark dimming layer**. Skip it if the content is dark or if you use AVKit's standard controls, which bring their own dimming.
  - Use standard materials for structure within the content layer.
- **Corners and concentricity:**
  - There are three shape types: fixed radius, capsule (half the height), and concentric (the parent's radius minus the padding). Nested containers such as **artwork inside a card** are the most common cause of corners that look wrong. Use concentric shapes with a fallback radius.
  - On macOS, mini, small and medium controls stay rounded rectangles, while large and extra-large controls become capsules.

  — [WWDC25 session 356, "Get to know the new design system"](https://developer.apple.com/videos/play/wwdc2025/356/)
  - The APIs are `ConcentricRectangle` and `rect(corners:isUniform:)`. — [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
  - Standard toolbar items get corner radii concentric with the bar. — [HIG: Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)
- **Scroll edge effects** replace hard dividers with a subtle blur under floating controls. "Soft" is the default; "hard" is mainly for macOS. Use one per view, and don't use them where nothing floats. — [WWDC25 session 356](https://developer.apple.com/videos/play/wwdc2025/356/)
- **Focus (HIG):** [HIG: Focus and selection](https://developer.apple.com/design/human-interface-guidelines/focus-and-selection); [HIG: Images](https://developer.apple.com/design/human-interface-guidelines/images)
  - tvOS focus uses parallax: the focused item lifts, sways and catches light, and after a pause unfocused content dims. It needs layered images (two to five layers) and should be almost unnoticeable.
  - tvOS items have five focus states, and focused items scale up, so they need larger assets and room around them.
  - On macOS and iPadOS, use a focus ring for text fields and a highlight for lists and collections.
  - Never move focus without the user's input.
- **Motion (HIG):** [HIG: Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
  - Motion should be purposeful and optional, never the only way information is conveyed.
  - Avoid motion on interactions people do often.
  - Let people cancel animations.
  - Liquid Glass motion is more subdued with a trackpad than with touch.
- **Density references (tvOS):** content insets of 60 pt top and bottom and 80 pt at the sides. Grid widths for unfocused items run from 860 pt (two columns) through 560 pt (three) and 260 pt (six) to 160 pt (nine). Leave room so focused items don't overlap. — [HIG: Layout](https://developer.apple.com/design/human-interface-guidelines/layout)
- **Loading:** if loading takes more than about 2 seconds, show a black screen with a centred spinner and minimal branding, and start playback as soon as possible. — [HIG: Playing video](https://developer.apple.com/design/human-interface-guidelines/playing-video). **Empty search:** use the content-unavailable view and show the search text. — [WWDC26 session 292](https://developer.apple.com/videos/play/wwdc2026/292/)
- MUBI identity [Feb 2019, by Spin]: a restructured logo set in the LL Riforma typeface (NORM, Lineto 2018), with seven dots for cinema as the "seventh art" (search summary). — [Spin](https://spin.co.uk/projects/mubi); [Fonts In Use](https://fontsinuse.com/uses/51030/mubi-identity). An unofficial reverse-engineering of MUBI's homepage gives a "MUBI Blue" of #001489. It is unofficial, so treat it as approximate. — [shadcn.io](https://www.shadcn.io/design/mubi/raw)

### Inferences
- "Dark by default, artwork first" matches where everyone has landed. Apple's colour guidance adds a key rule: let the artwork supply the colour, and keep controls monochrome. Netflix's adaptive backgrounds are the content-layer version of this: a tint sampled from the focused artwork, applied in the content layer, not on the glass.
- Vertical posters (roughly 2:3) suit grid density. Landscape backdrops or stills suit rows where progress and episode identity matter, such as Continue Watching. This is an inference from Apple's and Disney+'s 2025 poster shift and Netflix's preview area.
- Hard-coded radii broke in macOS 27 (see section 5). Concentric shapes keep artwork cards correct as system radii change.
- Netflix's backlash suggests density should be the user's choice. Apple's macOS guidance favours personalisation (see section 5).

### Gaps
- I found no primary specs for streaming services' type scales, colour tokens or animation timings (Netflix Sans and similar details were not researched).
- I couldn't verify New York serif availability for native (non-Catalyst) SwiftUI/AppKit Mac apps from the HIG text alone. Check the SwiftUI `Font.Design.serif` documentation.
- I found no sources on loading skeletons or placeholders in streaming apps.

---

## 5. Apple TV app on Mac (macOS 26/27), tvOS 26/27 and iPad with Liquid Glass; Apple HIG for media apps; corner radii (WWDC25/26)

### Takeaway
The 2025 Liquid Glass releases gave the Apple TV app vertical "cinematic" posters, glass controls that float over video, and, on Mac and iPad, a glass sidebar that refracts the content beside it. 2026 refined rather than redesigned:
- tvOS 26.4 added Genius Browse.
- tvOS 27 brought Dynamic Type and moved more of Apple's apps to sidebars.
- macOS 27 "Golden Gate" improved legibility (more uniform refraction, more contrast) and added a clear-to-tinted slider.
- macOS 27 also brought uniform frosted toolbars, edge-to-edge sidebars and **tighter, uniform window corners**. As a result, Tahoe's 26 pt corners no longer match the toolbar buttons.

Apple's guidance for media apps is consistent: use system components, keep glass off the content, put content first and get to playback fast.

### Cited Findings
**Apple TV app and platform timeline**
- [Announced 9 Jun 2025; shipped fall 2025] tvOS 26 brought Liquid Glass. Content stays central while you scrub, sleep the screen, adjust audio, or open Control Center. The Apple TV app uses cinematic poster art with Liquid Glass elements and fits more titles on screen. Profiles can appear when Apple TV wakes. Liquid Glass needs Apple TV 4K (2nd generation or later). — [Apple Newsroom](https://www.apple.com/newsroom/2025/06/apple-tv-brings-a-beautiful-redesign-and-enhanced-home-entertainment-experience/)
- [Jul 2025] In iOS and tvOS 26, the posters are vertical and "theatrical", content density improved, and the semi-transparent player controls float over the video. — [9to5Mac](https://9to5mac.com/2025/07/16/apples-tv-app-gets-fresh-design-in-ios-26-and-tvos-26-heres-whats-new/)
- [macOS Tahoe 26] Apple's feature list describes a redesigned Apple TV app with Liquid Glass and cinematic poster art that shows more titles at a glance (search snippet of the Apple PDF). — [Apple: All New Features, macOS Tahoe (Sept 2025)](https://www.apple.com/mideast/os/pdf/All_New_Features_macOS_Tahoe_Sept_2025.pdf). Sidebars refract content and make apps like Apple TV more immersive. — [Apple Newsroom](https://www.apple.com/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/)
- [9 Jun 2025] Apple describes Liquid Glass as translucent and glass-like. Its colour comes from the content around it, and it reacts to movement with specular highlights. Controls form a separate functional layer above apps and sit concentric with hardware and window corners. — [Apple Newsroom](https://www.apple.com/newsroom/2025/06/apple-introduces-a-delightful-and-elegant-new-software-design/)
- [13 Oct 2025] Apple TV+ was renamed **Apple TV**, with a "vibrant new identity" and a multicolour logo (search summaries). — [TheWrap](https://www.thewrap.com/apple-tv-streaming-service-rebrand/); [MacRumors](https://www.macrumors.com/2025/10/24/apple-tv-streaming-service-gets-renamed/)
- [tvOS 26.4, 18 Mar 2026] Genius Browse added recommendation categories. — [MacRumors](https://forums.macrumors.com/threads/apple-adds-genius-browse-movie-and-tv-recommendations-to-apple-tv-in-tvos-26-4.2479520/)
- [macOS 27 "Golden Gate", announced 8 Jun 2026; macOS 27 is current] Apple says the Liquid Glass changes deliver better readability through **more uniform refraction and improved contrast**. It also lists uniform toolbars, edge-to-edge sidebars, updated window shapes, and a slider that runs **"from ultra-clear to fully tinted"**. — [MacRumors](https://www.macrumors.com/2026/06/08/apple-announces-macos-golden-gate/)
- Cult of Mac [9 Jun 2026]:
  - All macOS 27 apps get a consistent corner radius automatically, third-party apps included.
  - A uniform frosted toolbar returns.
  - Sidebars reach the window edge.
  - Sidebar icons are coloured again, but only in the active app.
  - Shubham Kedia, Apple's human interface design director, presented the slider.

  — [Cult of Mac](https://www.cultofmac.com/news/liquid-glass-changes-ios-27-macos-27)
- [11 Aug 2026] The window corner radius "got tighter". Apple added a darkened edge around Liquid Glass elements and brightened specular highlights, and the slider replaces the on/off Reduce Transparency switch. — [Hydrocode Design](https://hydrocodedesign.com/liquid-glass-macos-27-fixes/)
- A third-party utility's README says **macOS 27 shrank window corners to 16 pt, from Tahoe's 26 pt**. The round toolbar buttons kept their size, so the corners are no longer concentric with them. Windows that draw their own shape keep their own corners. — [GitHub: hinrichb/corners](https://github.com/hinrichb/corners)
- Opinion: AppleInsider's headline says the big Liquid Glass changes aren't there in macOS 27. — [AppleInsider, 9 Jun 2026](https://appleinsider.com/articles/26/06/09/dont-get-excited-for-big-liquid-glass-changes-in-macos-27-because-they-arent-there)
- [tvOS 27, 14 Sep 2026] Coverage reports **no Apple TV app layout changes**. tvOS 27 brought system-wide larger text (Dynamic Type), a redesigned Podcasts app with sidebar navigation and video podcasts, a more responsive Control Center, and smoother animations. It dropped Apple TV HD and the first-generation Apple TV 4K. — [9to5Mac](https://9to5mac.com/2026/09/14/tvos-27-available-now-for-apple-tv-4k-heres-everything-new/)

**HIG for media and playback apps (primary; pulled 11 Dec 2026)**
- System components adopt Liquid Glass automatically. Remove custom backgrounds from bars, split views and toolbars. Test with "reduce transparency", "increase contrast" and "reduce motion", and with the user's chosen Liquid Glass look. For hero images on product-style pages, use the background extension effect (`backgroundExtensionEffect()`, `NSBackgroundExtensionView`). Use split views (`NavigationSplitView`, inspector) for sidebar and inspector layouts. Windows have rounder corners and resize freely. — [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
- Full-screen background content should extend under sidebars, toolbars and tab bars. Use a scroll edge effect, not solid bars, to lift controls above content. — [HIG: Layout](https://developer.apple.com/design/human-interface-guidelines/layout)
- Toolbars (updated 16 Dec 2025):
  - Keep items few, with at most three groups.
  - Use plain SF Symbols without borders, and give one primary action the `.prominent` style on the trailing side.
  - Keep window titles under about 15 characters, and don't use the app name as a title.
  - On macOS, every toolbar item should also be in the menu bar.
  - Consider hiding toolbars temporarily for distraction-free viewing.

  — [HIG: Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars)
- Use the system video player where possible, or match its behaviour exactly. Don't pause or interrupt playback with prompts. Keep overlays small and translucent. — [HIG: Playing video](https://developer.apple.com/design/human-interface-guidelines/playing-video)
- Designing for macOS (updated **28 Oct 2026**, adding guidance for touch input):
  - Use large displays to show more content with fewer nested levels, at a comfortable density.
  - Support full-screen mode, the menu bar and keyboard shortcuts.
  - Allow personalisation of toolbars, window layout, colours and fonts.
  - **On Macs with a touch display**, people use touch for brief, deliberate actions. Use larger tap targets and controls that expand on touch, but keep density optimised for pointer and keyboard.

  — [HIG: Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)
- tvOS best practice is edge-to-edge artwork, subtle fluid animation, an easy and infrequent sign-in, and automatic profile switching. — [HIG: Designing for tvOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-tvos). In tvOS, Liquid Glass appears in navigation, Top Shelf and Control Center, and image views and buttons turn to glass when focused. — [HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- 2026 HIG change-log entries:
  - Sidebars and Tab bars: 8 Jun 2026.
  - Layout: 9 Sep 2026.
  - Designing for macOS: 28 Oct 2026.
  - Color, Toolbars and Tab bars: Liquid Glass updates on 16 Dec 2025.
  - Materials: 9 Sep 2025.

  — the HIG pages linked above.

**WWDC sessions**
- WWDC25: "Get to know the new design system" (356) covers concentricity, the Liquid Glass hierarchy and scroll edges ([link](https://developer.apple.com/videos/play/wwdc2025/356/)). The AppKit session (310) covers glass sidebars and inspectors ([link](https://developer.apple.com/videos/play/wwdc2025/310/)).
- WWDC26 has no session with Liquid Glass in its title. The relevant ones are:
  - "Principles of great design" (250)
  - "Design intuitive search experiences" (292)
  - "Craft clear names for features and labels in your app" (290)
  - "Communicate your brand identity on iOS" (251)
  - "Prepare your tvOS apps for Dynamic Type" (221)
  - "Discover generated subtitles and subtitle styles" (256)
  - "Meet the Now Playing framework" (312)
  - "Modernize your AppKit app" (289)

  — [WWDC26 video index](https://developer.apple.com/videos/wwdc2026/)

### Inferences
- A Mac player that uses `NavigationSplitView` (or `NSSplitViewController`), a standard toolbar and AVKit controls gets the macOS 27 look automatically: uniform toolbar, edge-to-edge sidebar, new window corners and the user's tint setting. Anything custom-drawn has to be re-checked on each OS release. The 26 pt → about 16 pt corner change is the cautionary example.
- "Liquid Glass controls, depth only on demand" matches Apple's own guidance: glass only on the functional layer, clear glass over video with dimming when the content is bright, and parallax that is barely noticeable.
- The touch-display Mac guidance (Oct 2026) is new. Hit targets on posters and the player should grow on touch while keeping pointer-level density.
- Because tvOS 27 changed nothing in the TV app's layout, the 2025 (macOS and tvOS 26) Apple TV app design is still the current reference.

### Gaps
- **Exact macOS 27 window radius is unconfirmed.** The only figure I fetched is 16 pt, from a third-party README. A search summary mentioned 20 pt from an unidentified secondary blog. Apple's newsroom and HIG text give no number. A search summary also said Tahoe's radius depended on toolbar height; this is unverified.
- I found no hands-on documentation of the **Mac** Apple TV app layout in macOS 26 or 27: sidebar items, hero treatment, detail-page structure, or player chrome. Screenshot it on this machine.
- iPad (iPadOS 26/27) Apple TV app specifics were not found.
- Only one WWDC26 session (292) was reviewed in detail. The others (250, 290, 251, 221, 256, 312, 289) were identified but not read.
- Apple's own WWDC26 Platforms State of the Union was not fetched.

---

## 6. MUBI and the Criterion Channel: editorial typography, curation, restraint

### Takeaway
Both services present themselves as human-curated rather than algorithmic. MUBI says its films are "hand-picked" by curators and backs that with a strong, minimal identity (the Riforma typeface, seven dots). Criterion builds around themed collections with written context, and even a lean-back channel (Criterion 24/7, "Let us choose!"). Critics describe Criterion's interface as plainer, with no autoplay trailers or rotating hero. Recurring user complaints are weak search and filtering (MUBI) and TV and mobile apps that do less than the web (Criterion). Calm, editorial restraint is the transferable lesson, but it still needs strong search.

### Cited Findings
- MUBI's App Store listing says its films are "Hand-picked by our curators", each carefully chosen, and that they can be streamed or downloaded. It holds an App Store Editors' Choice and calls itself "Apple TV App of the Year". It lists iPhone, iPad, Vision Pro and Apple TV, but not Mac. — [App Store: MUBI](https://apps.apple.com/us/app/mubi-stream-great-cinema/id626148774)
- MUBI identity [Feb 2019]: Spin restructured the logo and added the LL Riforma typeface as a flexible information system, later extended to MUBI Go, The Match Factory and the MUBI Podcast. The seven dots stand for cinema as the "seventh art" (search summary). — [Spin](https://spin.co.uk/projects/mubi); [Fonts In Use](https://fontsinuse.com/uses/51030/mubi-identity). Pentagram's Yuri Suzuki created the sonic ident. — [Pentagram](https://www.pentagram.com/work/mubi-sonic-ident)
- MUBI [older: 2014]: the iPad app scrolled horizontally through the films, and each detail view carried MUBI's own editorial review. — [The Next Web](https://thenextweb.com/news/mubi)
- MUBI criticism: a user wanted better search and filtering, saying endless scrolling only occasionally turns up a gem (search summary of App Store reviews). — [App Store: MUBI](https://apps.apple.com/us/app/mubi-stream-great-cinema/id626148774)
- Criterion 24/7 [Apr 2024] is a continuous curated stream inside the Channel app, pitched with "Let us choose!" and a promise of a steady stream of must-see films. — [Gizmodo, 11 Apr 2024](https://gizmodo.com/criterion-channel-adds-a-curated-tv-like-experience-to-1851401235)
- Criterion Channel structure:
  - Curated collections, each with a short essay on why the films belong together.
  - Collections organised by director, movement, country and decade.
  - Commentators describe it as plainer than Netflix or Hulu, with **no autoplay trailers or rotating hero banners**, and featured collections that change monthly.

  These are search summaries of design essays and reviews; the essays' images are illustrations, so treat this as opinion. — [desirabilitylab](https://desirabilitylab.com/backfill/backfill-2023-130-criterion-channel-interface). Criterion's FAQ mentions browsing by filmmaker, theme and country, and an alphabetical full library (search summary). — [Criterion FAQ](https://www.criterion.com/faq/channel)
- Criterion criticism: a reviewer said the mobile and TV apps do less than the website and reported problems with offline downloads (search summary of a Google Play review). — [App Store: Criterion Channel](https://apps.apple.com/us/app/id1454275199)

### Inferences
What a calm personal library can borrow:
1. **Collections with a line of context.** Group films by director, movement, decade or country, or into user-made "double features", each with an optional short note. This uses TMDB metadata and the user's own words, not engagement maths.
2. **A static, editorial hero.** One still, a title, and a sentence. No trailer.
3. **An optional "Let us choose" mode.** Pick something unwatched from the library, with the logic shown and easy to dismiss.
4. **An alphabetical full index** alongside the curated rows.
5. **Typographic restraint.** One family (SF Pro for UI), possibly with a serif for editorial headings. This is an inference: the HIG offers New York as a serif companion.

Both services' complaints show that restraint fails without strong search and filtering. That makes WWDC26-style instant search with tokens even more important (section 3).

### Gaps
- I found no current (2025–2026) primary screenshots or design write-ups of MUBI's or Criterion's **apps**, as opposed to their brand identity and website. The typography inside their apps is unverified.
- MUBI's history with its "Film of the Day" format and the current section names inside the app (Now Showing, Library, Notebook) were not verified.
- Criterion's website redesign credit (Century, built by P'unk Avenue) appeared only in a search summary; the page returned a 404.

---

## 7. Disney+/Hulu unification, HBO Max rebrand, YouTube's desktop and TV changes

### Takeaway
- **Disney+** rebuilt its home around a personalised "For You" hub with subscription-dependent brand tabs and a Live area [Oct 2025]. Hulu replaced Star outside the US [Oct 2025], and the full Disney+/Hulu unified app began rolling out on **1 Dec 2026**, with the standalone Hulu app kept for now.
- **HBO Max** came back from "Max" in July 2025 as a rebrand only, with the same app underneath. It is a case study in naming more than in UI.
- **YouTube** redesigned its player on all platforms [Oct 2025] to obscure less of the video, and its TV watch page [Dec 2025] to move clutter into a Description panel. On desktop, the larger, bubble-grouped controls divided opinion.

### Cited Findings
**Disney+ / Hulu**
- [Announced 2 Oct 2025] A top bar with For You, Disney+, Hulu and ESPN, showing only the tabs your plan covers. A "Live" tab sits in the vertical menu. Video plays in the hero carousel. Badges, cinematic-style posters and a dynamic brand row. Disney promised "mobile-first and mobile-exclusive experiences" later. Opinion (9to5Mac): subscription-based tabs are "a nice touch". — [9to5Mac](https://9to5mac.com/2025/10/02/disney-reveals-app-redesign-coming-soon-to-ios-and-tvos/)
- [8 Oct 2025] Hulu became Disney+'s global general-entertainment brand, replacing Star internationally (search summary). — [The Walt Disney Company](https://thewaltdisneycompany.com/news/hulu-global-brand-disney-plus/)
- **[1 Dec 2026] The unified Disney+ and Hulu app began rolling out:**
  - All Hulu content is in Disney+.
  - Hulu + Live TV subscribers get 100+ live channels, DVR, a "more robust" guide and premium add-ons without switching apps.
  - The standalone Hulu app and standalone Disney+ plans continue for now.

  This follows a Hulu tab added inside Disney+ in 2023 and Disney taking full ownership of Hulu in June 2025. — [TechCrunch, 1 Dec 2026](https://techcrunch.com/?p=3193532)
- The new top bar appeared only on smart TVs and streaming devices, not on phones or the web (search summary). — [The Streamable](https://thestreamable.com/disney-plus-new-favorite-feature-navigation-bar-espn-hulu)

**HBO Max**
- [Announced May 2025; completed 9 Jul 2025] Max became HBO Max again. Max.com redirects, existing apps updated themselves, and "the only difference you should see is the branding". Opinion (9to5Mac): the 2023 Max rename was the "worst rebrand since Twitter became X". — [9to5Mac](https://9to5mac.com/2025/07/09/hbo-max-comes-full-circle-and-this-time-your-apps-will-auto-update/). NPR's headline noted the irony. — [NPR, 15 May 2025](https://www.npr.org/2025/05/15/nx-s1-5399115/max-rebrand-hbo)
- [Max era, c. 2024 to early 2025] TV navigation moved from the top of the page into a left-side menu on U.S. adult profiles (search summary). — [WBD press](https://press.wbd.com/ca/media-release/hbo-max/new-max-navigation-menu-launches-today). An AI-assisted homepage update was also announced. Opinion in TechRadar's headline: it "won't be as bad as Netflix's new redesign". — [TechRadar](https://www.techradar.com/streaming/hbo-max/max-is-getting-its-own-ai-supported-homepage-update-but-dont-worry-it-wont-be-as-bad-as-netflixs-new-redesign)

**YouTube**
- [Rollout from the week of 14 Oct 2025; Android, iOS, web, TV] A redesigned player aimed at a "cleaner and more immersive" experience that obscures less of the video.
  - On TV, the video details move to the top left and the controls sit below the progress bar: channel, Description and Subscribe on the left, play/pause in the centre, a pill grouping Like, Dislike, Comments and Save, and Captions and Settings on the right.
  - There are new icons, and double-tap seek is redesigned to be less intrusive.

  — [9to5Google](https://9to5google.com/2025/10/14/youtube-video-player-redesign/)
- [Test, Jul 2025] On the web, the controls were grouped into separate "bubbles". Coverage said the desktop controls are large and divisive, and one writer disliked them (search summary). — [9to5Google](https://9to5google.com/2025/07/10/youtube-video-player-redesign-test); reader poll: [9to5Google](https://9to5google.com/2025/10/15/what-do-you-think-of-youtubes-new-video-player-redesign-poll/). Forum commenters compared the look to Liquid Glass. — [TechSpot thread](https://www.techspot.com/community/topics/youtube-modernizes-video-player-with-new-layout-functionality-and-wait-for-it-liquid-glass.295097/)
- [Widely available by 12 Dec 2025] On the TV watch page, controls sit in three groups below the seek bar. A prominent Description button now holds the video info, dubbing details and products for sale. YouTube calls it "smoother, more intuitive". — [Android Authority](https://www.androidauthority.com/youtube-ui-tv-3625044/)

### Inferences
- Disney+'s subscription-gated tabs come down to *show only what the user actually has*. Locally that means hiding the Shows section until the library contains shows, and hiding a drive's section while it's disconnected (inference).
- The HBO Max episode shows that renaming carries a real cost and gains little. For a new app, pick clear, durable names for sections such as "Continue Watching", "Recently Added" and "Library". WWDC26 has a whole session on naming (290).
- YouTube's two moves are directly reusable for a player:
  - Group controls into a few clusters below the timeline.
  - Move secondary information (file details, tracks, chapters) into a panel instead of overlaying it on the video.

### Gaps
- I found no reviews of how Hulu titles are branded or tiled inside the unified Disney+ app (Dec 2026), and no reception yet.
- I found no 2026 HBO Max UI changes in the sources available. Corporate events affecting HBO Max in 2025–2026 were out of scope and not researched.
- The YouTube July 2025 desktop-test details come only from search summaries.

---

## 8. Patterns to avoid, and how each good pattern adapts to local files

### Takeaway
The most-criticised patterns are:
- Autoplaying previews, and tiles that expand and push content around.
- Lower density on big screens.
- Removing familiar browsing paths.
- Marketing-style badges and engagement-tuned artwork.
- Recommendation surfaces that feel like ads.
- Mixing paid upsells with content the user already has.
- Prompts and interstitials before playback.

Apple's HIG writes most of these down as rules. In a personal library almost all of the commercial pressure disappears, so the good patterns can be kept and the dark ones dropped.

### Cited Findings
- **Autoplay previews and expanding tiles:** these were among the main complaints about Netflix's 2025 redesign ([What's on Netflix](https://www.whats-on-netflix.com/news/netflixs-new-ui-update-sparks-backlash-as-global-rollout-continues/)). Netflix offers a per-profile switch to turn autoplay off ([Netflix Help](https://help.netflix.com/en/node/2102)). In its 2026 test, Netflix moved video out of the tiles ([What's on Netflix](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)). Prime Video and Disney+ both autoplay video in their heroes ([Engadget](https://www.engadget.com/prime-video-gets-a-much-needed-ui-overhaul-with-a-new-content-bar-and-ai-recommendations-120019397.html); [heise](https://heise.de/-10714621)).
- **Lower density and removed paths:** after the redesign, users' phones showed more titles than their TVs, and New & Popular and Categories were removed ([What's on Netflix](https://www.whats-on-netflix.com/news/netflixs-new-ui-update-sparks-backlash-as-global-rollout-continues/)). Categories later came back as a row ([What's on Netflix](https://www.whats-on-netflix.com/news/netflix-tv-app-redesign-test-sidebar-menu/)).
- **Engagement-tuned artwork:** Netflix itself had to guard against "clickbait" images ([Reforge](https://www.reforge.com/blog/brief-netflix-artwork-personalization-through-multi-armed-bandit-testing)).
- **Marketing call-outs:** for example "Highly Rewatched" and "Cult Favorite" ([Tudum user guide](https://www.netflix.com/tudum/articles/netflix-new-homepage-layout-user-guide)).
- **Recommendations that feel like ads:** commenters reacting to Apple's Genius Browse feared ads and pushes for services they don't use ([MacRumors](https://forums.macrumors.com/threads/apple-adds-genius-browse-movie-and-tv-recommendations-to-apple-tv-in-tvos-26-4.2479520/)).
- **Mixing what you have with what you'd have to buy:** Prime Video needed checkmarks and shopping-bag icons (2022), then a dedicated Prime tab (2024), because users couldn't tell what was included ([About Amazon](https://www.aboutamazon.com/news/entertainment/prime-video-makes-it-easier-to-find-your-favorite-content); [TheWrap](https://www.thewrap.com/prime-video-app-update-amazon-kam-keshmiri-interview)).
- **Engagement feeds:** Netflix's 2026 mobile app leads with a vertical short-video feed (search summary) ([Fast Company](https://www.fastcompany.com/91534522/netflix-goes-vertical-with-its-new-mobile-app)), framed as competing with social platforms for daily engagement ([TechCrunch](https://techcrunch.com/2026/01/20/netflix-to-redesign-its-app-as-it-competes-with-social-platforms-for-daily-engagement)).
- **HIG "don'ts" for media apps:**
  - Asking whether to resume.
  - Splash screens, detail screens or intro animations before playback.
  - Large overlays on video.
  - Liquid Glass in the content layer, or overusing it.
  - Moving focus without the user's input.
  - Hiding the sidebar by default.
  - Titling windows with the app name.
  - Custom bar backgrounds.
  - Motion on interactions people do often.
  - Animations people can't cancel.

  — [HIG: Playing video](https://developer.apple.com/design/human-interface-guidelines/playing-video); [Materials](https://developer.apple.com/design/human-interface-guidelines/materials); [Focus and selection](https://developer.apple.com/design/human-interface-guidelines/focus-and-selection); [Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars); [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars); [Motion](https://developer.apple.com/design/human-interface-guidelines/motion)
- **Clutter on the playback screen:** YouTube moved product listings and dubbing information off the main watch screen into a Description panel ([Android Authority](https://www.androidauthority.com/youtube-ui-tv-3625044/)).

### Inferences
| Streaming pattern | Keep, adapt or drop | Local-file adaptation |
|---|---|---|
| Hero/billboard | Adapt | A static TMDB backdrop with title logo for the most relevant item (next to resume, or newest addition). No autoplay by default; an optional muted preview *from the file itself* only on explicit hover or focus, behind a setting (Netflix precedent: per-profile toggle). |
| Continue Watching / Up Next | Keep (Apple model) | One row from local playback positions. When an episode ends, auto-promote the next episode (Apple rule). Per-item "Remove from row" and "Mark watched". |
| Top 10 / trending | Drop | Replace with honest personal rows: Recently Added (by date added to the library), Unwatched, Rewatch favourites, Long unwatched. |
| Real-time personalisation | Adapt lightly | Simple, explainable rows ("Because you watched [director]") from local history and TMDB metadata. No opaque ranking. |
| Artwork personalisation (bandits) | Adapt | A good default (textless backdrop plus logo for heroes, official poster for grids) and a per-title "Choose artwork" picker over TMDB alternates. Never optimise for clicks. |
| Badges ("New Season", "Season Finale", "#1") | Adapt to facts only | "New" (recently added), "Unwatched", episode counts, and file facts (4K, HDR or Dolby Vision, Atmos, subtitles present). No marketing call-outs. |
| Brand/subscription tabs | Adapt | Show only sections the library actually has. Show drives and sources as sidebar items, with a clear offline state. |
| Autoplay next episode | Keep, user-controlled | Standard practice, but expose a setting; sourcing for streaming defaults wasn't found. |
| "More like this" | Adapt | "More in your library" (same director, cast, collection or genre). Optionally "Not in your library" as a clearly separate, off-by-default section, to avoid ad-like surfaces. |
| Curated collections (Criterion/MUBI) | Keep | User-made and auto-made collections with optional short notes; double features. |

### Gaps
- I found no user research on autoplay-next-episode defaults or countdown timers.
- Ad slots inside streaming UIs (for example ad tiers on home screens) were not researched in depth. The only evidence collected is the Genius Browse commenters' ad concerns.

---

## Implications for a new Mac player (borrow / adapt / avoid)

### Takeaway
Build the Apple TV app's structure with native components: a split-view glass sidebar, artwork-first home rows, a hero detail page that extends under the sidebar, and system playback behaviour. Add Criterion- and MUBI-style restraint: no autoplay, no rankings, collections with context, and strong search. Keep Liquid Glass for controls only, take colour from the artwork, nest radii concentrically, and let users set density. Because macOS 27 changed window corners and glass legibility, custom chrome should be kept to a minimum.

### Cited Findings (anchors for the recommendations below)
- Glass only on the functional layer, used sparingly. Clear glass with about 35% dimming over bright media. AVKit controls bring their own dimming. — [HIG: Materials](https://developer.apple.com/design/human-interface-guidelines/materials)
- Extend hero imagery under the sidebar with the background extension effect, and use split views for sidebar and inspector. — [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass); [HIG: Sidebars](https://developer.apple.com/design/human-interface-guidelines/sidebars)
- Resume automatically, return to the detail page with resume after playback, black loading screen with a spinner, Space plays and pauses. — [HIG: Playing video](https://developer.apple.com/design/human-interface-guidelines/playing-video)
- Next episode auto-joins Continue Watching. — [Apple Support](https://support.apple.com/en-mz/guide/tv/aside/atvba8212fef/tvos)
- Search placement, instant results, recent searches, tokens and empty states. — [WWDC26 session 292](https://developer.apple.com/videos/play/wwdc2026/292/)
- Concentric corners, especially artwork inside cards. — [WWDC25 session 356](https://developer.apple.com/videos/play/wwdc2025/356/)
- macOS 27 brings uniform toolbars, edge-to-edge sidebars, tighter uniform window corners (reported 16 pt, down from 26 pt) and a user tint slider. — [MacRumors](https://www.macrumors.com/2026/06/08/apple-announces-macos-golden-gate/); [Cult of Mac](https://www.cultofmac.com/news/liquid-glass-changes-ios-27-macos-27); [GitHub: corners](https://github.com/hinrichb/corners)
- Density and autoplay backlash. — [What's on Netflix](https://www.whats-on-netflix.com/news/netflixs-new-ui-update-sparks-backlash-as-global-rollout-continues/)
- Artwork dominates choice. — [Netflix, "The Power of a Picture"](https://about.netflix.com/en/news/the-power-of-a-picture)
- macOS personalisation and touch guidance. — [HIG: Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)

### Inferences (recommendations)

**Home**
- *Borrow:* an Apple TV-style order:
  1. A hero for the single most relevant item: resume, next episode, or newest addition.
  2. **Continue Watching**, using landscape stills with a thin progress bar and S·E labels. Next episodes are promoted automatically (Apple rule).
  3. **Recently Added**.
  4. A few personal rows: Unwatched Films, Shows in Progress, a collection of the week.
- *Adapt:*
  - Netflix's Nov 2026 test layout: a static, dense grid, with the preview shown in the hero area and updated on focus or hover instead of inside the tiles.
  - Background tint sampled from the focused artwork, kept in the content layer.
  - An optional, user-invoked "Pick something for me" (Criterion's "Let us choose!").
- *Avoid:*
  - Autoplaying trailers and expanding tiles that shift rows.
  - Top 10s, "trending", or any ranking without real data.
  - Marketing badges.
  - Vertical short-video feeds.
  - Recommending titles the user doesn't own unless explicitly enabled.

**Library and navigation**
- *Borrow:* `NavigationSplitView` with a Liquid Glass sidebar:
  - Home, Films, Shows, Collections.
  - Sources and drives, at most two levels.
  - Search at the top of the sidebar or in the trailing toolbar.
  - A customisable sidebar that isn't hidden by default.
  - On Mac, every toolbar command also in the menu bar, plus keyboard shortcuts.
- *Adapt:*
  - Instant search over local metadata, with **tokens** (genre, decade, director, unwatched, 4K/HDR) next to visible filters.
  - Recent searches in a menu.
  - An alphabetical full index (Criterion).
  - A grid-density control (poster size), since Netflix's lower density drew complaints and the macOS HIG encourages personalisation.
  - Drives that go offline stay visible but greyed out, with a "Reconnect [drive name]" state instead of disappearing (inference).
- *Avoid:*
  - Removing browse paths once users rely on them.
  - Deep nesting.
  - Section names that change between versions.

**Detail pages**
- *Borrow:*
  - A full-bleed backdrop extended under the sidebar (`backgroundExtensionEffect()`).
  - The title logo, if TMDB has one, or a large title in SF Pro.
  - One metadata line: year · runtime · genre · rating · **file facts** (resolution, HDR, audio, subtitles).
  - One prominent glass primary action, Play or Resume (the `.glassProminent` style, tinted background). Secondary actions are icons.
- *Films:* synopsis, cast and crew (TMDB), Extras from sibling files, "More in your library".
- *Shows:*
  - A season picker.
  - An episode list with stills (TMDB stills, or frames from the file), runtime, synopsis, per-episode progress and watched checkmarks.
  - A "Resume S2·E3" style primary action. The exact label is unverified; see section 2.
- *Behaviour (HIG):* resume without asking. After playback, return to this page with resume or next highlighted. If loading takes over 2 seconds, show black with a spinner and no splash.
- *Avoid:* AI-generated synopses for local media (use TMDB text or nothing), clutter overlaid on the hero, and modal prompts before playback.

**Visual language**
- *Borrow:*
  - Dark by default.
  - SF Pro throughout, at macOS text-style sizes scaled up for hero titles. Consider a serif (New York, availability to be confirmed) for editorial collection notes, in MUBI/Criterion spirit.
  - Colour from artwork only; monochrome toolbars and glyphs (HIG: colourful content → monochrome bars). The accent colour is used once, on the primary action.
- *Adapt:*
  - Vertical 2:3 posters in grids (Apple 2025 cinematic posters), landscape stills for resume rows.
  - `ConcentricRectangle` for artwork in cards, with no hard-coded window radius.
  - Hover or focus depth only on demand: a slight lift or shadow on hover, echoing tvOS parallax (almost unnoticeable).
  - Soft scroll edges under floating controls, or "hard" on macOS where the HIG suggests it.
- *Avoid:*
  - Glass on posters or content cards (glass belongs on controls and navigation only).
  - Stacked glass layers and custom bar backgrounds.
  - Motion on frequent actions.
  - Animations users can't cancel.
  - Ignoring Reduce Transparency, Increase Contrast and Reduce Motion, and the macOS 27 tint slider (test at both ultra-clear and fully tinted).
- *Touch Macs:* posters and player controls should enlarge on touch without changing pointer density (HIG, Oct 2026).

**Playback hand-off (player chrome)**
- *Borrow:*
  - AVKit-style controls (system dimming, Space to play and pause, original aspect ratio).
  - YouTube's grouping: a few clusters below the timeline, with secondary information in a panel.
  - tvOS-style Info, Episodes and Chapters tabs adapted as a Mac panel or inspector.
- *Avoid:* large overlays and logos on video.

### Gaps
- Play and resume button labelling, episode-list anatomy and the Mac Apple TV app layout need hands-on capture (macOS 27.2 is available on this machine).
- The exact macOS 27 window radius needs measuring on device. It is reported as 16 pt.
- TMDB image types, sizes and logo availability were not researched here. They are assumed to cover posters, backdrops, logos and episode stills.
- WWDC26 sessions 250, 290, 251, 256, 312 and 289 were not reviewed and may hold relevant guidance on design principles, naming, subtitles, Now Playing and AppKit.
