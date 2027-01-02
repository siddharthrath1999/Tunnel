# Changelog

What each beta brought. Downloads are on [GitHub Releases](https://github.com/siddharthrath1999/Tunnel/releases).

## 1.11.3 · 2 January 2027

- New: a film's window opens the moment you click Play, with the film's artwork and a soft light, while the film is opened. Before, a drive that was asleep kept the whole app waiting, and nothing said that the click had counted. Clicking again changes nothing.
- New: buttons answer. They lift and glow under the pointer and give a little when pressed.
- Fixed: "More Info" and "Start Over" missed clicks on parts of their icons. All of a button takes the click now.
- Fixed: with a film's window in front, the library's sidebar needed two clicks.
- Fixed: with Bluetooth headphones, the first seconds after a pause could be silent, as macOS had let the headphones fall asleep. Tunnel keeps them awake for two minutes after a pause.
- Fixed: the player's controls stayed for good when the pointer rested on them, in full screen most of all. They fade after three seconds.

## 1.11.2 · 1 January 2027

- Fixed: films and shows with a year in their title are found by their whole name ([#18](https://github.com/siddharthrath1999/Tunnel/issues/18)). "blade.runner.2049.2160p" was read as a film called Blade Runner made in 2049, and a show's folder with a year in its title could find another show without it. Titles that were missed or mistaken are looked for once more by themselves; what you chose by hand stays.
- New: Tunnel Help in the Help menu (⌘?), and Help and guides in Settings, under About.

## The website · 31 December 2026

- New: pictures of the library with films and shows everybody knows, and Sources and credits, which names who made them.
- New: install Tunnel with one line of Homebrew: `brew install --cask siddharthrath1999/tap/tunnel`. The home page and the install guide show it beside Download, with its three steps and a button that copies the line.
- New: a place for questions and ideas, [Discussions](https://github.com/siddharthrath1999/Tunnel/discussions), and a new front page on GitHub.
- New: Help. Everything Tunnel does has a page: how to, in plain words with pictures, and the details further down. Search finds the page and the paragraph.
- The picture guides are part of it. Their old addresses still work.
- New: which video player for your Mac? Tunnel beside VLC, IINA and Infuse, starting with who should pick the others.
- The home page says it in fewer words, and shows the newest features: film series, Dialogue Boost, Night Mode, Lip Sync and watching on a TV.
- Fixed: on tablets, the last words of the home page spilled over their light.

## 1.11.1 · 31 December 2026

- New: Tunnel keeps a spare copy of your library. Should its file ever be damaged, the library is back by itself, and Tunnel tells you. Until now it would have opened empty, without a word.
- Faster: a very big library is added a third sooner. 4,800 films and episodes take 13 seconds on an M1, where they took 19.
- Better: "Fix the Match…" and "Change Artwork…" fit the rest of the app, and the arrow keys always bring them into sight.

## 1.11 · 31 December 2026

- New: several files of one film are one title, on however many drives. Play starts the one you were watching, else the best picture it can reach. A small menu beside Play has the others, and Tunnel remembers your choice. Episodes too.
- New: trailers, deleted scenes, interviews and other extras have a row on their film's or show's page, instead of turning up as films.
- New: every film series has a page: its films in order, which you've watched, and Play Next. Under them, in one line, the films you don't have. It opens from any of its films and from search.
- New: when you finish a film, Home offers the next one of its series.
- New: Change Artwork, at the foot of a film's or a show's page. Pick another poster or wide picture from TMDB, from the film's folder or from anywhere on your Mac. One click puts the original back, and your own files stay as they are.
- New: AirPlay. The TV button in the player, or the A key, sends the film to an Apple TV or a TV with AirPlay, from the same moment on. Tunnel's window becomes its remote control, with Skip Intro, Up Next, subtitles and sound choices. Most films go over just as they are; what a TV can't read is converted while it plays. Not tried on a real TV yet.
- Fixed: while a silent preview played, macOS could put it over the shades under the words, on a film's page above all. On a bright picture the words were hard to read.
- Fixed: some AVI files that hold H.264 played wrongly or couldn't be jumped in.
- Fixed: an episode that's there twice was offered as its own next episode.
- Fixed: a folder's `poster.jpg` was left out when two versions of its film lay there.
- Safer: updates are checked before they're unpacked, and the part that installs them (Sparkle) has its fix of 30 December. The engine was fed about fifty thousand broken films, and none could crash it.

## 1.10 · 31 December 2026

- New: Dialogue Boost brings the talk out from under music and effects. Medium holds the rest back while somebody speaks, High more so.
- New: Night Mode evens out loud and quiet, so the volume can stay where it is.
- Both are in the Audio and Subtitles panel, in the Playback menu and in Settings, off until you turn them on. They can be switched while a film plays, without a gap, and stay as you set them for every film.
- New: Lip Sync moves the sound a little earlier or later when lips and voices don't match: in the Audio and Subtitles panel, the Playback menu, or with `[` and `]`. Tunnel keeps it for the film, or for the speakers you're using.
- Skip Intro comes sooner: on a real episode played for the first time, after 14 seconds instead of 47. And it now comes when another app keeps the drive busy, where it used to take minutes or never came.
- New: IntroDB, a free list made by viewers, can fill in intros, recaps and credits that Tunnel can't find itself. It's off until you say yes: a show's page asks once, and it's in Settings, under Playback. Tunnel fetches the whole list and looks in it on your Mac, so nobody learns what you watch. What comes from the list is only ever a button: nothing is skipped by itself.
- Other headphones no longer make the film stop for a moment: the picture goes on, and only the sound starts again.
- An update downloads the moment you say yes, not the next day.
- A film with 7.1 sound in Dolby Digital Plus says so in the panel, where it said "4 channels".
- Fixed: Play right after a film's end could leave it stopped at the beginning.
- Fixed: very rarely, on macOS 27, the picture stood still and the sound stopped a little later. Tunnel now goes on by itself.

## 1.9.1 · 30 December 2026

- Settings is new: its pages are down the side, every page scrolls, and the window takes any size. The foot of a long page was out of reach on a laptop.
- Every setting says what it does right under its name, and choices that belong to another are set in under it and fold away with it.
- Updates, folders, and posters and previews have pages of their own. Privacy lists everything that goes online, and whether it's on.
- Settings is at the foot of the library's sidebar too.
- Removing the posters and details from the internet asks first, and they don't come straight back.

## 1.9 · 30 December 2026

- Home is new: a framed banner that lights the page in its film's colours, with small pictures to change its film.
- Its rows have large, wide cards with each title's own lettering on them.
- A card that opens under the pointer is larger, says what's good about the file in a few words ("4K", "Dolby Atmos", "Subtitles in 6 languages") and has Play across its width.
- The sidebar is calmer: no counts, and every drive, cloud and folder together under Places.
- Films and Shows have filters on one line at the top: genre, quality, year, length, not watched, and where a film is. Each choice says how many titles it leaves.
- They can be sorted by title, recently added, year, score, length or last watched, and Tunnel remembers the order.
- Their posters are larger, with each film's year and quality under them.
- New: My List. The bookmark on any film or show keeps it for later, on a page of its own and on Home.
- New: Genres, a page of large pictures. Each opens its films and shows together, and so do the genres on a film's page.
- A film's page says what's good about its file in a few plain words, now with audio description, subtitles for the deaf and which version it is ("Director’s cut"). Films and Shows can be filtered by the first two.
- Films in Google Drive and Dropbox can have silent previews. Tunnel asks once before it fetches anything for them; in any cloud, a film you've played gets one without fetching.
- Episodes in the cloud show TMDB's picture of them, if you use TMDB.
- Fixed: a film's details wrapped at half the room they had.
- Fixed: a film's or a show's page that was open while its details came didn't show them until it was opened again.
- Home has more rows once there's enough for them: Because You Watched…, two genres, films with someone you have several of, and Watch It Again.

## 1.8.2 · 30 December 2026

- Fixed: cards were blank for films in the cloud or on a server that hadn't been played yet, on Continue Watching and in a show's list of episodes. They show the title's artwork now, and Tunnel still reads none of the film to do it.
- "Ends at" makes way while Skip Intro or Next Episode stands above it.

## The website · 30 December 2026

- Films are ready before you scroll to them, never an empty box, and they start softly.
- Every demo of a feature is made again: closer to what matters, the rest a little darker, and a pointer you can follow.
- The services' own icons, and one quiet row of format logos.
- New: [guides](https://tunnellabs.online/guides/), a picture guide for every place your films can be, from a folder to a NAS, and for names (D108).

## The website · 29 December 2026

- [tunnellabs.online](https://tunnellabs.online) is made new: a tunnel of films to walk through, every place films can come from, the player and its comforts at a glance, and the formats in large plain words. What's New and the install guide have the same look (D107).

## 1.8.1 · 29 December 2026

- A film's quality is one plain line now, on its page, a show's and the pause screen: "1080p", "4K · Dolby Vision". The bars, the grades and everything about the connection's speed are gone.
- Films in the cloud or on a server show their quality before you've played them, from the file's name; if the name doesn't say, the line says "Shown once played".

## 1.8 · 29 December 2026

- "Needs a Look", new in the sidebar: the films and shows Tunnel couldn't place, each with its best guess. One click says yes, for a whole show at once, and Undo takes it back.
- A film's page says how good its file really is, from Low to Excellent, not only whether it's 4K or 1080p. The pause screen does too.
- Films from the internet or a network say whether the connection is fast enough for them, once one has played from there. A film that keeps stopping says so when the connection is the reason.
- "Add Films and Shows" is a page now, with every place films can come from: drives, Google Drive, OneDrive, Dropbox, iCloud Drive, Box, Proton Drive, a NAS, a server or a web link. A service you don't have yet shows how to add it, step by step.
- Services show their own app's icon, on that page and in the sidebar.
- OneDrive only hands over whole films, so Tunnel says how much of the film is here while you wait, and tells you first if it's too big for this Mac.

## 1.7.1 · 29 December 2026

- Episodes called "EP.01" or "S6:E1" join their show instead of showing up as films, and a folder called "Show Season 1" belongs to Show.
- A small misspelling, a missing apostrophe, somebody's own numbering or a year that's one off no longer keeps a film from its poster and story.
- Where an earlier version picked the wrong film, Tunnel looks once more by itself. Matches made by hand stay.
- Once a film or show is found, it goes by its proper title, in the player too.
- Fixed: a season added to a show later gets its episodes' titles and stories.
- Fixed: the short "Sample" clips beside some films stay out of the library.

## 1.7 · 28 December 2026

- Films from your own server, over SFTP or FTP: sign in, choose a folder, and its films join the library with the subtitles and posters beside them. They play straight from the server, and Tunnel only ever reads there.
- The password stays in this Mac's keychain, if you want it kept. After an update, macOS may ask once whether Tunnel can still use it.
- Tunnel always tries a protected connection first. If an FTP server has none, Tunnel says so before your name or password leaves the Mac, and you decide.
- A server you haven't met is shown by its fingerprint, and you say whether it's yours. If that changes later, Tunnel stops and tells you.
- Servers that ask for a one-time code: Tunnel shows the server's own question, uses the code once and never keeps it.
- File > Open Web Link… also plays one film from an sftp:// or ftp:// address.
- Fixed: in rare cases, removing a folder while Tunnel was about to look through it closed the app.
- Not tried yet: a real NAS, a real server that wants a password or a code, and a real protected FTP server. Pretend ones on this Mac, and a real FTP server open to everyone, all worked.

## 1.6.1 · 28 December 2026

- Fixed: a wide or upright film stretched its card in Continue Watching over its neighbours and under the sidebar, and a click could start the wrong film.
- Fixed: on Home, long titles and stories no longer climb into the title bar, and the story no longer shows through the line above it as a preview begins.
- Fixed: posters of an unusual shape aren't squashed on a film's page, and "Use No Match" takes the old poster away.
- Fixed: on a long show, the season you're on is in sight.
- Fixed: the library's window can't be made too small to use.

## 1.6 · 28 December 2026

- Films from Google Drive, OneDrive, Dropbox and iCloud Drive, through the folder each one's app keeps on your Mac. Tunnel fetches a film only when you play it, and from Google Drive only the parts you watch. The other three haven't been tried with a real account yet.
- A small icon on posters says where a film is, with the name inside. Settings > Library turns it off.
- File > Open Web Link… plays a film from a link to its file. Nothing is saved to the Mac, and the link isn't kept.
- Connect to a NAS or a shared folder from inside Tunnel, from the button for adding films or the File menu. macOS asks for the password, so Tunnel never sees it.
- Fixed: Skip Intro could come late on a busy drive even for an episode Tunnel had listened to before.

## 1.5 · 28 December 2026

- Posters open up: rest the pointer on one and it shows a silent preview, Play or Resume, the film's facts and its story, in its place. A click still opens its page, and Settings > Library turns it off.
- Silent previews on Home and on film and show pages, made on your Mac from your own files. They never show the later part of a film, and only scenes you've seen once you've started it. Films rated for adults stay still unless you switch that on.
- The opening card: as a film starts, its age rating, genres, year and length slide in beside an amber line, once. Settings > Playback turns it off.
- The pause screen shows the title as its posters write it, the story, and the first five of the cast with their photos.
- Subtitles the way you like: font, bold, size, colour, edge, a box behind them, and their height on the picture ([#16](https://github.com/siddharthrath1999/Tunnel/issues/16)). It's in Settings > Subtitles, and at the foot of the player's Audio and Subtitles panel. Styled subtitles and a disc's own keep their look.
- Home and each film's page take a dark shade of their own artwork, and the poster you click flies to its page and back.
- Fixed: opening Settings from a film also opened the library's window.
- Fixed: in a window under about 570 points wide, the controls were wider than the window and the timeline disappeared.
- Fixed: the screen at the end of a film left a brighter strip along the top of the window.

## 1.4.3 · 28 December 2026

- Fixed: after going into full screen or out of it, subtitles could end up behind the controls, or below the picture.
- When the controls show, subtitles glide up only as far as they need to; a line that isn't in the way stays where it is.
- Fixed: with the Audio and Subtitles panel or the speed panel open, a click on the film also paused or played it. It only closes the panel now.

## 1.4.2 · 27 December 2026

- Fixed: films looked jerky, most of all in full screen. Some of the pictures of H.264 and HEVC films, which nearly every film is, never reached the screen.
- After a jump, the film waits for its first picture instead of running on without it, also when the drive is busy.
- Going into full screen and back no longer holds the picture still for a moment.
- A film carries on by itself if macOS takes the video decoder away in the middle of it.

## 1.4.1 · 26 December 2026

- Fixed: a click on a film, show or person opened its page and closed it again at once (new in 1.4).

## 1.4 · 26 December 2026

- Tunnel keeps itself up to date: with your yes, a new version downloads quietly and one line in the sidebar says "Relaunch to update". It goes in when you relaunch or quit, never over a film, and Settings > About has the switches.
- What's New in Tunnel, in the Help menu: what the version brought, in moving pictures. After an update, one line in the sidebar points to it. Every version is on the [website](https://tunnellabs.online/whats-new/).
- Home tells you about the film it shows: its score, year, length, genre and age rating, two lines of its story, the title as its own posters write it, and More Info. It no longer shows the same film twice.
- Film and show pages have the director and cast with their photos, the picture, sound and subtitles of your file, and the others of the same series you own. Episodes tell what happens in them.
- Click anyone in the cast, or search for their name, to see their films and shows in your library.
- Scores come from TMDB with the posters. With a free MDBList key of your own (Settings > Privacy), IMDb, Rotten Tomatoes, Metacritic and Letterboxd join them.
- Your own NFO files, photos and title artwork still come first, for all of this.
- A title that a file's name can't hold is written as it should be: "Dune - Part Two" shows as "Dune: Part Two".
- The library by keyboard: arrow keys move from film to film, Return opens or plays, Escape goes back. ⌘F searches, ⌘1, ⌘2 and ⌘3 go to Home, Films and Shows.
- Tunnel's own amber everywhere: the sidebar, switches and buttons were macOS's blue.
- Choosing Films or Shows in the sidebar always goes there, also out of a search or from a film's page.
- Specials come after a show's last season, not before its first episode.
- Fixed: Cut, Copy and Paste work in Tunnel's text fields, such as the search and a key you paste in.
- Fixed: closing a film the moment it opened could crash Tunnel (new in 1.3, with network drives).
- "There's one more scene to come" and "Next" are easy to read over rolling credits.
- Fixed: at the smallest window size the foot of the sidebar was cut off.

## 1.3 · 26 December 2026

- New films join the library by themselves: copy one into a folder of yours, and it's there a few seconds after the copy finishes. Films you move, delete or put back are noticed too.
- Each film keeps the sound and subtitles you picked for it, and each show keeps them for every episode. Subtitles you turn on for a show no longer turn on in every film.
- What did they say? Press W to hear the last ten seconds again with subtitles, which go away by themselves. In a film without any, your Mac listens and writes them.
- Films on network drives: a NAS, or a folder another computer shares. Connect to it in Finder and add it to your library like any other. Tunnel reads well ahead, so a pause in the Wi-Fi isn't a pause in the film, and when the drive drops out it connects again and carries on by itself.
- Lighter while a film plays: with the controls hidden, Tunnel itself takes about half the processor time it did.
- Fixed: Make Subtitles listens to the sound track you chose, not always the first.
- Fixed: a film you closed stayed in memory, with its file open, until you quit Tunnel.

## 1.2 · 26 December 2026

- Play from half speed to twice as fast, voices at their own pitch: the gauge in the bar, < and > on the keyboard, or Playback > Speed. The next episode keeps the speed, and "Ends at" counts with it.
- Go through a film picture by picture, on and back: . and , on the keyboard (hold them to run), or the Playback menu.
- Chapters: small gaps in the timeline where they start, and the chapter's name over the timeline under the pointer. ⇧→ and ⇧← go to the next and the one before, and Playback > Chapters lists them all.
- TV recordings and DVDs without the comb: moving edges used to show as fine stripes. Movement is now as smooth as it was on television, and films on DVD come back as the whole pictures they were.
- Fix the Match…: when a film or show got the wrong poster and story, choose the right one from its page or with a right-click. Tunnel remembers it.
- Without the internet, Tunnel no longer asks for posters again and again while the library is open. The same went for some films matched by an older version.
- Jump into the middle of a subtitle line in a heavy 4K film on a slow drive, and the line shows within a second. It used to come late or not at all.
- Jumps in many TV recordings and Blu-ray rips could show patches of the old picture for a moment. They don't any more.

## 1.1.1 · 25 December 2026

- Subtitles from Blu-rays, DVDs, TV recordings and DivX films show, and so do .sup and .idx/.sub files beside a film.
- Subtitle files show in the player window. Until now they only showed in Picture in Picture, and so did the subtitles Tunnel makes and translates.
- MP4 films' own subtitles show, and WebVTT subtitles inside MKV films.
- Jump while the film is paused, and the line that's on screen there shows straight away.
- A folder added through a shortcut on the same disk behaves like any other: its films come in, deleted files are noticed, and removing the folder takes its films out of the library.

## 1.1 · 25 December 2026

- Plays the pictures that were missing: WebM (VP9 and VP8), AV1 on every Apple silicon Mac, MPEG-2, Xvid and DivX, Windows Media, ProRes, Motion JPEG and Flash.
- Opens .wmv, .asf, .mpg, .vob, .divx and .flv files.
- Uncompressed sound from Blu-rays and DVDs, and Windows Media sound.
- Skip Credits for films: a button when the credits start. If there's one more scene to come, it says so and takes you there.
- A film you close during its credits counts as watched.
- Jump into the middle of a subtitle line, and it shows even while something else is using the drive (heavy 4K films can still miss it).
- The licences of everything Tunnel is built with come inside the app.

## 1.0.1 · 24 December 2026

- TS and M2TS files (TV recordings, Blu-ray rips) and H.264 in AVI files show their picture. They played as sound over a black screen.
- When a film's picture can't play yet (VP9, AV1 on M1 and M2, Xvid, MPEG-2, ProRes and others), Tunnel says so and which kind it is, and the sound plays on.
- Opening a file Tunnel can't play at all yet, like .wmv or .mpg, says so plainly.
- TV recordings start at 0:00 on the timeline, and jumps in them land on a clean picture.
- A folder added through a shortcut to another drive brings its films in. The library stayed empty.

## 1.0 · 18 December 2026

Out of beta, after a full check of everything Tunnel does.


- Chinese and Japanese characters in signs styled with a Latin font are drawn, not boxes (#3).
- A folder holding something odd named like a film (a pipe) no longer stops the library from looking through it.
- A film that can't be opened says why in plain words, and what to do when macOS hasn't allowed Tunnel to read a drive.
- With Reduce Motion on, the player's slides and zooms become simple fades.

## Beta 8 · 17 December 2026

- Start Over beside every Resume: on Home, film and show pages, right-click menus and in the player.
- Ticks on what you've watched, with Mark as Watched and Mark as Unwatched.
- The next episode waits in Continue Watching once you finish one.
- Progress on every poster and episode, how much is left on cards and pages, and when the film ends in the player.
- A jump into the middle of a subtitle line now shows that line, instead of waiting for the next (#4).
- Steadier: an unexpected engine error, or a damaged file, can no longer close Tunnel; Tunnel runs with macOS's hardened runtime; online pictures come only from the services' own servers.
- Play, Resume and the watched tick keep their colour when Tunnel's window isn't in front.

## Beta 7 · 17 December 2026

- The first update to arrive inside Tunnel: on Beta 6, Tunnel > Check for Updates installs it.
- Small improvements behind the scenes, including steadier self-checks.

## Beta 6 · 17 December 2026

- Tunnel updates itself: Check for Updates installs new versions, and Tunnel asks once whether to check by itself (D46).
- The Audio and Subtitles panel scrolls through long lists and works with the keyboard; the arrows no longer skip the film behind it.
- The installer window fits every screen, with a calmer design.
- The drive-away page names the film, not its file.

## Beta 5 · 17 December 2026

- A new look: full-width backdrops behind the glass sidebar and toolbar that soften as you scroll, pages that ease in, cards that lift under the pointer, and rows that fit the window (D44).
- Posters and details for real libraries: untidy file names, shows with a year, anime episodes and "Season" folders now match, with TVmaze and AniList filling in when TMDB doesn't know a title (D43).
- Settings shows how many films and shows have a poster, with Try Again.
- A poster made from the film's own frame when none is known.
- A sidebar that never gets cut off.

## Beta 4 · 16 December 2026

- Remove or change any drive or folder, from the sidebar or Settings; your files never move.
- Hide a film or show, and put it back.
- A smoother library: no freezes on Home, and Play starts at once, even during a rescan.
- Settings with real options: Playback, Subtitles, Library, Privacy and About. Plain subtitles can be made larger or smaller.

## Beta 3 · 14 December 2026

- Make Subtitles in your language: translates a film's own subtitles on the Mac, or listens to the film and translates what it hears.
- Subtitle lines no longer end on a little word.

## Beta 2 · 14 December 2026

- Subtitle files kept beside a film (SRT, WebVTT, ASS, SSA), and Add a Subtitle File.
- Sync to the Speech fixes subtitles that run early or late.
- Make Subtitles on This Mac.

## Beta 1 · 14 December 2026

- The player: Glass Bar controls, Skip Intro and Up Next, resume where you left off, Now Playing and media keys.
- The library: folders and drives, posters from your own files, TMDB when you switch it on, search, and drives that come and go.
- The website, the install guide and a free download.
