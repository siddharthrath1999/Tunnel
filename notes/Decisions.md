# Decisions

Settled choices, newest first. Each has a number so it can be referred to; to change one, a new decision replaces it.

### D138 · One click is enough, and the film's window comes first
2 Jan 2027 · Player and library, 1.11.3 (the owner's own evening with it: Play that seemed to need several clicks, no sound for a few seconds after a pause, controls that stayed, buttons that didn't answer). The owner chose the window at once, and a soft lift and glow.

- **The film's window opens with the click,** with the film's artwork and Tunnel's light in the middle, while the film is opened away from the main thread. Before, the app stood still until the film was open: 1.3 seconds once that evening, with nothing to say that the click had counted. Other clicks meanwhile, or in the three seconds after, are for the same film. What Tunnel waits for, with a film in the cloud or on a network drive, is said low in that same window.
- **Every button answers,** in the same way: it brightens, glows and grows a little under the pointer, and gives when it's pressed. All of it takes the click: "More Info" and "Start Over" had dead spots on their icons. With Reduce Motion it only brightens.
- **The sidebar takes the first click too** while a film's window is in front. Its list only came forward with the first and chose with the second; everything on a page took the first one already. The mouse test found it, as the film's window now comes with the click.
- **Bluetooth headphones are kept awake** for two minutes after a pause, and woken as a film opens or the pointer moves. macOS lets go of them three to eight seconds after the sound stops, and they need a moment to come back. They're given noise nobody can hear (about 90 dB below the loudest sound). Not for longer than two minutes: they have a battery, and a phone may share them. Other speakers are let go of as ever.
- **The controls fade after three seconds, also under a pointer that rests on them.** It rested there after every click on Play, and they stayed for good. Not while a panel is open or something is held.
- **A lesson:** SwiftUI's setting that lets a first click through to a window behind (`allowsWindowActivationEvents`), put on a whole window, eats every click in it. The new test, which clicks every button all over, caught it. The first click counted without it.
- **Checked** by `OneClickTest.swift`: every button edge to edge, taps as short as a trackpad's, a drive that takes a while to wake, and the sound device through a pause with a pretend Bluetooth one. Whether real earbuds miss nothing, only ears can tell.

### D137 · A year in a film's name can be part of its title
1 Jan 2027 · The library, 1.11.2 ([#18](https://github.com/siddharthrath1999/Tunnel/issues/18)).

- **A year still to come is the title's own,** as nothing was made in it yet: "Blade Runner 2049".
- **A year that nothing sets apart may be either.** Tunnel looks for a title from that year first. Only when that isn't clearly found does it ask for the title with the year in it, and such a title wins: "Wonder Woman 1984" is a film from 2020. Ordinary names cost no extra question.
- **A year in brackets is always when it was made.** People write it there for that.
- **Nothing the viewer chose is lost.** Matches and pictures chosen by hand follow a title to the name it's read by now (`MediaName.version` 4).

### D136 · A change is signed by one person
31 Dec 2026 · GitHub (the owner's choice).

- **Every change carries its sign-off and nothing more:** no co-author lines.
- **The history was written again once to match.** Files, dates, versions and downloads are the same, but every change has a new number since that day. An older copy of the project has to be cloned again.

### D135 · Tunnel's page on GitHub, and one line that installs it
31 Dec 2026 · GitHub (the owner's choices: count only the app, a picture for shared links, Discussions, and a one-line install).

- **The front page shows before it tells.** Pictures of Tunnel at work, a short list of what it does, how to install it, and who should pick another player. Made after a look at seventeen of the most starred apps' pages. How to build it is folded away at the end.
- **Moving pictures from films that are free to show,** or made up. No studio's picture is in this project (D134).
- **One line installs it:** `brew install --cask siddharthrath1999/tap/tunnel`. Homebrew reads it from a small project of its own, [homebrew-tap](https://github.com/siddharthrath1999/homebrew-tap), which `scripts/publish-tap.sh` keeps up to date after each release. macOS still asks the first time, as with a download.
- **Discussions are open** for questions and ideas. Bugs stay in Issues.
- **The languages GitHub shows count only the app:** about 84% Swift and 16% Rust. Before, it also counted the scripts that build, test and film it. The engine is Rust and has nearly tripled since the first beta; the app around it, in Swift, has grown even faster.

### D134 · Famous films in the website's library, and who made Tunnel
31 Dec 2026 · Website (the owner's choices: a real library, films that play stay free ones; favourites from around the world, India too; a quiet line for Caracal Labs).

- **Pictures of Tunnel's library on tunnellabs.online show famous films and shows** with their own posters, as other players' websites do. They're recordings of the real app with a folder of empty, silent files, named the way people name them.
- **Everything that plays there stays free to show:** Blender Studio's open films and our made-up ones. No trailers and no scenes from famous films.
- **[Sources and credits](https://tunnellabs.online/credits/)** names who made each title, and has an address for anyone who wants a picture gone. Naming somebody isn't the same as having their permission, so a request is simply followed. The made-up pictures are ready to take their place.
- **Those pictures never go into this project, a release or the app.** They're added only when the website is published.
- **Made again before June 2027,** since TMDB lets nothing be kept longer than six months.
- **"Made by Caracal Labs"** stands at the foot of every page, with a link, and in Help. On Caracal Labs' own website Tunnel comes first, and its page has the newest features.

### D133 · A shorter home page, and honest comparisons
31 Dec 2026 · Website (the owner's choices: the same design with fewer words, and one honest page for each player people know).

- **The home page says it in a third fewer words.** The design stays. Details moved to Help, one click away.
- **The newest features are on it:** film series, Dialogue Boost, Night Mode and Lip Sync, and watching on a TV. The caption under the TV says it's still untested on a real one.
- **Four pages that compare:** [which player for your Mac](https://tunnellabs.online/compare/), and Tunnel beside VLC, IINA and Infuse. Each starts with who should pick the other one, and lists what the other does better before what Tunnel does.
- **The rules for them.** Facts come from the other players' own pages, with links and the day they were checked. "Not listed" means not found there, not that it can't. The only speeds given are those we measured ourselves (D71), those that favour VLC included. No logos of theirs. Anyone may write in, and a mistake is put right.
- **For search engines and AI assistants:** the home page tells them in their own format what Tunnel is, what it costs and which Macs it runs on. No ratings are given, as there are none yet. Every page is on the list for search engines.
- **Fixed on the way:** on tablets, the last words of the home page spilled over their light.

**To keep up:** look at the comparisons again when one of the players has a big new version, and change the date on them.

### D132 · The website's Help
31 Dec 2026 · Website (the owner's choices: one Help section with two depths, and a finished page to look at first).

- **Everything Tunnel does has a page:** 35 of them, in five groups (Start here, Watching, Your library, Where films live, Good to know), with a search that also knows the words people use elsewhere, such as "captions" or "uninstall".
- **Two depths on every page.** Plain and guided first, with pictures. Then "The details", for those who want to know how it works. Then what to do if something isn't right.
- **What we haven't tried is said there,** such as a real TV or a real NAS.
- **The guides moved in.** Their old addresses lead to the new pages. An address that isn't there gets a page of its own, with the search.
- **The words are files in `help/`,** and a script makes the pages and checks every link on the website. When the app changes, its page changes in the same piece of work.
- **A list of all pages for search engines** (`sitemap.xml`). Nothing on the website counts or follows visitors, as before.

**Next:** a shorter home page with the newest features, and honest comparisons with VLC, IINA and Infuse.

### D131 · The full check: a library that comes back
31 Dec 2026 · App, out as 1.11.1 the same day with the owner's OK (the check was asked for in D118). All of it is in [Check after 1.11](Check%20after%201.11.md).

- **A spare copy of the library,** beside it, made once a day and only from one that's whole. A damaged library is replaced by it, with a plain message. The damaged file is kept beside it.
- **Only macOS's own database does the work,** so nothing new is built in, and nothing leaves the Mac.
- **Very big libraries** are added a third sooner: a new film is no longer compared with every other one.
- **Every button has a name for VoiceOver,** and the self-tests now look for one that hasn't.

### D130 · Tunnel 1.11 goes out
31 Dec 2026 · Release. The owner asked for it once the whole-screen checks had passed.

- **What's in it:** AirPlay to a TV (D129), several files as one title, and extras (D125), film series (D126), Change Artwork (D127).
- **Safer:** updates are checked before they're unpacked, and only disk images are taken. Sparkle is 2.11.2, with its fix of 30 December. The engine leaves out packets of a stream that turns up in the middle of a file, and was fed about fifty thousand broken films (`scripts/shake-engine.sh`). NFO and subtitle files are read only up to a sensible size.
- **Its number** is 1.11.0 on the files, 1.11 everywhere else, and 30 for the updater.

**Checked on the very build that went out:** the player's buttons, clicks beside a panel, the player with a pretend TV, previews, every page's layout, the library by mouse, smooth playback (17 of 17 kinds of film, no picture missing), and Tunnel updating itself. Everything else on the same code one build earlier. macOS's own list of TVs opens over a playing film. With the Mac's firewall on, macOS then asks whether Tunnel may accept connections, as expected.

**Not tried:** a real TV.

### D129 · AirPlay to a TV, in the app
31 Dec 2026 · App, for 1.11 (the owner's choice, after D128's trial).

- **A TV button in the player's controls,** and "Play on a TV…" in the Playback menu (or the A key), open macOS's own list of TVs. The film goes on there from the same moment. Tunnel's window becomes its remote control: a calm page with the film's title and story, and the usual controls. Play, jumps, volume, Skip Intro, Up Next, subtitles and sound choices all work from the Mac. A press on the TV's own remote shows in Tunnel too.
- **Coming back:** "Play on This Mac", or this Mac in the same list. If the TV goes away or stops, Tunnel says so in a sentence and waits, paused, at the place where the TV was.
- **Most films go over just as they are,** Dolby Vision, HDR and Dolby Atmos included. What a TV can't read is converted while it plays, without writing anything to the disk. Dialogue Boost, Night Mode and Lip Sync go along.
- **If the network at home is too slow** for a big film, Tunnel sends it smaller instead of letting it stop. Nothing on screen talks about networks (the owner's rule).
- **Not on a TV:** changing the speed, stepping picture by picture, and picture in picture. "What did they say?" only goes back ten seconds there.
- **Privacy and safety.** The film goes straight from the Mac to the TV, over the network at home. The TV fetches it from Tunnel, which listens only while a film is on a TV or the list is open, and hands out only that film, at an address nobody can guess. A Mac with its firewall on may ask once whether Tunnel may accept connections; without that, the TV can't fetch the film.
- **FFmpeg's encoder for Dolby Digital Plus** is now part of the build (LGPL like the rest).

**Checked:** the streams of 58 made-up films in every format, 113 with different kinds of sound, and bigger ones, read back and played with jumps in Apple's own player on the Mac; the player's side with a pretend TV; and 25 real films, played and jumped in the same way.

**Not tried: a real TV.** Tunnel's help pages say what to do if one doesn't play.

### D128 · AirPlay to a TV: a trial says it can be done well
31 Dec 2026 · A trial, not in the app (`docs/prototypes.md`, prototype 9). The owner asked for a small trial before deciding how to build it (D119).

- **How it has to work.** On a Mac only Apple's own simple film player may send a film to a TV, and Tunnel shows films another way. So the TV doesn't get Tunnel's picture: it fetches the film itself, as a stream that the Mac makes from the file while it plays.
- **Most films go over as they are,** without losing anything: H.264 and HEVC pictures, with HDR10, HLG and Dolby Vision, and Dolby Digital, Dolby Digital Plus and AAC sound. Of 17 real films, all kept their picture and 16 their sound.
- **The rest is converted while it plays.** DTS, TrueHD and the like become Dolby Digital Plus 5.1, or stay lossless as Apple Lossless. Old pictures (DVDs, DivX, Windows Media) and AV1 and VP9 become H.264 or HEVC. On this M1 that's about six times as fast as watching in 1080p, and twice as fast in 4K.
- **Subtitles** go over when they're text; styled ones lose their style. Subtitles kept as pictures, from Blu-rays and DVDs, would have to be drawn into the film.
- **What a viewer will meet:** a Mac with its firewall on asks once whether Tunnel may be reached, as the TV has to fetch the film. While a film is on the TV, Tunnel's window is its remote control.

**Recommended: build it into the app after the next version,** with Tunnel's own engine making the stream piece by piece, so that it starts at once, a jump lands anywhere, and nothing is written to disk.

**Not tried: a real TV.** Everything was played in the same Apple player, on this Mac. `scripts/make-airplay-trial.sh` makes a small app for trying it.

### D127 · Change Artwork
31 Dec 2026 · App, for the next version. The last of three parts (D119, D125, D126). The owner chose one page for both the poster and the wide picture, and one click to put the original back.

- **The page** opens from "Change Artwork…" at the foot of a film's or a show's page, or by right-clicking it. It has two halves, Poster and Wide Picture. First the original, then other pictures in the film's own folder, then "Choose a Picture…" for any on the Mac (or drop one there), and below them TMDB's. A click chooses, a tick shows which is in use, and the first picture is always the original.
- **It changes the title everywhere:** Home, the lists, its page and the page's colour; all versions of a film, and all episodes of a show.
- **Nothing in the viewer's folders is touched.** Tunnel keeps a copy of a picture of theirs, so it stays when the drive is away or the file is gone.
- **TMDB's** come only with posters and details from the internet switched on: in the viewer's language first, and for the wide ones those without words. As with everything from TMDB, a picture is fetched again after six months, and goes when TMDB is switched off and its data removed; the viewer's own stay. If a title is matched with another film, TMDB's pictures for the old one no longer count.
- **Not covered:** the lettering of a title, and single episodes' pictures.

**Checked:** the rules; the page by mouse and by keyboard with a made-up library, offline and online, with a file that's no picture, one TMDB has lost, two files of a film, two films in one folder, and a show; that no file of the viewer's changed; and once with the real TMDB.

**Not tried:** the owner's own library.

### D126 · A page for every film series
31 Dec 2026 · App, for the next version. The second of three parts (D119, D125). The owner chose: each film stays on its own in the list, a series gets a page, and what's missing is one quiet line.

- **The page** has the series' films in the order they came out, which of them are watched, and one button for the next one: Play, Play Next, Resume, or Watch Again when all are watched. Its picture is the next film's. Under the films, in words only: "Not in your library: The Sleeping Car (2023)". That line needs posters and details from the internet switched on, and leaves out films that aren't out yet.
- **A series has a page** when two of its films are here, or one of them and others that are out.
- **The ways to it:** a line on each of its films' pages ("Night Crossings, film 2 of 4"), the name of the row under it, a right-click, and search, which lists a series before its films once two of them are here.
- **Home** puts the next film into Continue Watching when the one before it is watched ("Next in Night Crossings"), for two months. Not when a film between them is missing or its drive is away, and not after "Remove from Continue Watching".
- **Where it comes from:** TMDB's own series, or the one an NFO file names, which wins. Tunnel asks TMDB once more about films that are in a series, and not about others.
- **Not made: series of the viewer's own.** That's what My List is for; it can be asked again later.

**Checked:** the rules with made-up films; the page, the ways to it, Home and search by mouse and by keyboard in a made-up library, online and offline; and every page in four window sizes, with a series' name far too long.

The real TMDB was asked about six small files named after real films: whole series, series with a gap, a third film alone, and one in no series all came out right.

**Not tried:** a real library with a long series in it.

### D125 · Several files, one title; and what comes with a film
31 Dec 2026 · App, for the next version. The first of three parts of "film series, versions, extras and posters" (D119). The owner chose, for all three: every film stays on its own in the list and a series gets a page; the films missing from it in one quiet line; Play takes the best version it can reach; and artwork chosen for both the poster and the wide picture.

- **Versions.** Files of one film (the same title and year, or the same film on TMDB) are one card and one page, on however many drives. The same goes for an episode that's there twice, which until now was offered as its own next episode.
- **Which one plays:** the one you're in the middle of; else the one you chose; else the best picture among those that can play now. If you were in the middle of one whose drive is away, another of the same length carries on from there.
- **A small menu beside Play** shows them and says what sets each apart ("4K · HDR10", "Extended version · 1080p"), with where it is, its length and its size. It's only there when there's a choice. Right-clicking a film or an episode has it too. Your choice is remembered; in a show, for its other episodes as well.
- **Watched is watched in all of them,** and removing a film from the library removes all of it.
- **Extras** are trailers, deleted scenes, interviews and the like. They get a row on their film's or show's page and stay out of Films, Home, search and the questions to TMDB. Tunnel knows them by the folders and endings Plex, Jellyfin and Kodi use, or by plain words in the name of a much smaller file beside its film. One whose film can't be told stays a film of its own: nothing disappears.
- **What isn't a version:** a film in two parts (CD1 and CD2), two films that share a name without a year, two specials under one number, and a double episode beside its first half.
- **A folder's own poster.jpg** counts for its film however many versions lie there. It used to count only when the film was alone.

**Checked:** the rules with some fifty made-up files; then, in a made-up library, the menu and the extras by mouse and by keyboard; and every page those touch.

**Not tried:** a real library with several versions of one film.

### D124 · Tunnel 1.10 goes out
31 Dec 2026 · Release. The owner said "Yes publish".

- **What's in it:** Dialogue Boost and Night Mode (D120), Lip Sync (D121), Skip Intro on time with IntroDB's list for the gaps (D122), and the last pieces (D123).
- **The issues it closes:** [#15](https://github.com/siddharthrath1999/Tunnel/issues/15), [#17](https://github.com/siddharthrath1999/Tunnel/issues/17) and [#6](https://github.com/siddharthrath1999/Tunnel/issues/6). [#10](https://github.com/siddharthrath1999/Tunnel/issues/10) stays open until GitHub's checks have passed once: its runners were stuck all day.
- **Its number** is 1.10.0 on the files and 1.10 everywhere else. It comes after 1.9: the updater goes by the build number, 29.

**Checked on the very build that went out:** the player, lists, posters, previews, subtitles, sound formats, damaged films, every page's layout, Settings, and every check of the new sound, Skip Intro and other speakers, both ways of feeding (67 runs, in a corner of the screen); Tunnel updating itself (five copies). On the same code one build earlier, with another version number: smooth playback (17 of 17 kinds of film, no picture missing), and with the screen to itself the library by mouse alone, by keyboard and as a whole, new films, What's New, clicks in the player and full screen (11 runs). And the disk image, as downloaded back from GitHub.

**Not run again after the last small changes to the pictures of What's New:** films in the cloud, on servers, on a network drive and from web links, every format's picture, TV recordings and disc subtitles. They passed the same day on the same playback code.

**Not tried:** real headphones, IntroDB on a real show whose intro Tunnel can't find, AirPlay speakers, and, as before, Box, Proton Drive, a film that's only in iCloud, a real NAS or a server with a password.

### D123 · The last pieces of 1.10
31 Dec 2026 · App, for 1.10. Issues [#17](https://github.com/siddharthrath1999/Tunnel/issues/17), [#6](https://github.com/siddharthrath1999/Tunnel/issues/6) and [#10](https://github.com/siddharthrath1999/Tunnel/issues/10), and a wrong word in the panel.

- **An update downloads the moment you say yes.** It could take until the next day, for two reasons: Tunnel was still reading the list of versions when the yes came, or it had just found a new version and the updater was waiting for a window nobody had opened. Now a look that only mentions a version ends at once, and a yes always leads to a new look that downloads.
- **Other headphones: only the sound starts again.** Before, the whole film stopped and started. With the way of feeding macOS 26 has, Tunnel didn't notice at all, and the sound was missing until macOS had used up what it had thrown away. The film's own sound, Dolby Atmos too, goes on untouched.
- **7.1 films say 7.1.** Dolby Digital Plus describes its extra speakers in the sound itself, not at the head of the file, so the panel said "4 channels". Tunnel now reads the first piece of such a track as the film opens. A track you picked earlier is still found.
- **GitHub checks every change to the code:** how it's written, the licences of everything Tunnel is built from, the engine's own tests, and that the app builds. It's free for public projects. Films aren't in the project, so everything that needs one is still checked on the Mac.

**Checked:** a yes in every state Tunnel can be in, against a pretend list on this Mac, one of them slow on purpose (22 checks in five copies at once). A playing film whose sound macOS lets go of, with Night Mode on too, and which goes to other speakers and back: the film kept its speed and its 24 pictures a second, by both ways of feeding Apple. The engine's tests, with 7.1 and 5.1 samples in MKV and MP4.

**Not tried:** real headphones put on and taken off; the other speakers were a pretend device made for the check. A yes with the real list, which only a real release can show.

### D122 · Skip Intro on time, and IntroDB's list for the gaps
31 Dec 2026 · App, for 1.10. Issue [#15](https://github.com/siddharthrath1999/Tunnel/issues/15), and what D119 agreed about IntroDB.

**On time**

- **Why it was late:** Tunnel asked macOS to read the other episodes gently, so that the film playing came first. On a drive another app keeps busy, macOS then all but stops that reading: 0.2 MB a second instead of 32.
- **Now it reads at full speed and gives way by itself,** only while the film playing has less than half of what it usually has ready.
- **A first answer, then a surer one:** this opening beside its nearest neighbour's gives the button its times; more neighbours confirm them while the film plays.

**IntroDB**

- **Only for what's missing.** The file's chapters come first, then Tunnel's own listening, then the list.
- **Off until the viewer says yes.** Once an episode has played whose intro nobody could find, its show's page asks, once. The switch is in Settings, under Playback, with IntroDB's credit; Privacy says what goes online.
- **Nobody learns what's watched:** the whole list comes, about 2 MB, once a week at most, and is looked up on the Mac. Switching it off deletes it.
- **Not trusted blindly:** what only the list says gets a button. Nothing skips by itself on its word, even with "Skip intros and recaps automatically" on; Up Next shows at its credits, but counts down only at the very end; and no film counts as watched because of it. Times that go past the film's end belong to another cut and aren't used.
- **It goes by IMDb's numbers,** which come from a match made by hand, an NFO file, a file's or folder's name, or TMDB and TVmaze. So without posters and details online it only helps shows whose files carry the number, and Settings says so.

**Checked:** on a real episode played for the first time, with its chapters ignored so that they could serve as the truth (they say the intro is at 365 to 422 seconds), the button had its times after 14 seconds instead of 47, at 365 to 424. With another program reading from the same drive all the while: after 10 seconds, where the old way had nothing after 230. The film never had to wait. A made-up season of six, on a quiet drive and on a busy one (9 checks each); the list's rules, fetching it from a stand-in that's away, damaged or not the list, the question on a show's page, and the buttons in a playing episode (26 checks, and 28 rules in the player's own check); the switch in Settings (40 with the rest of the window). IntroDB's real list was fetched once and looked through in 0.02 seconds, and IMDb's numbers came from the real TMDB and TVmaze. With these, the player's, the other and the cloud self-tests that run beside somebody using the Mac: all pass.

**Not tried:** one real episode was timed this way, not many shows. Nobody has used the list on a show Tunnel can't find the intro of. Smooth playback off the screen and the checks that need the Mac left alone are for before the release.

### D121 · Lip Sync: moving the sound a little earlier or later
31 Dec 2026 · App, for 1.10. For films whose lips and voices don't match, and for speakers that are late.

- **Earlier or later in steps of 0.05 s,** up to 5 seconds, in the Audio and Subtitles panel, the Playback menu and with `[` and `]`. A click on the number puts it back in time. It changes while the film plays, without a gap, a click or a stop.
- **Kept for this film, or for these speakers.** Each film (or show) has its own; what's kept for speakers counts for every film on them and goes when others are plugged in. Both add up.
- **Subtitles stay with the picture,** except those Tunnel made by listening or lined up with the speech: they move with the film's own part, as they were timed by the sound.
- **A crash inside macOS, found while checking this.** D120 asked Apple's renderer to give back sound it already had (`flush(fromSourceTime:)`). Once in a thousand changes or so macOS then reads a piece its own playing thread has just freed, and Tunnel is gone; small programs of nothing but that request showed it. No release has it: D120 was never published. Tunnel no longer asks. It makes the change in the next piece it hands over, and hands over less in advance while the panel is open or somebody is changing the sound. The first change is heard sooner than before too: about a second instead of two.
- **Two older faults, found on the way:** Play right after a film's end sometimes left it stopped at its beginning; and once in hundreds of films macOS 27 never asked for the next picture, so the picture stood still and the sound was gone ten seconds later. Tunnel now notices within about a second and goes on by itself.

**Checked:** a ticking clock in four kinds of sound, by both ways of feeding Apple: every tick lands within half a thousandth of a second of where it should, with no gap and no click (24 checks); moving, jumping, pausing, double speed and the film's end in playing films (28 and 26); the panel by mouse, keys and menu bar (38); every speaker in 19 kinds of sound (38); both features on with real DTS 5.1 and Dolby Atmos sound, in a release build (28 and 26 each). The two older faults are brought about on purpose in the check. With these, the player's and the other self-tests that run beside somebody using the Mac: all pass. Dialogue Boost and Night Mode together cost 3% to 5% of one processor core in ordinary playback, and about 11% for the half minute after a change, while the sound is handed over in small portions.

**Not tried:** nobody has used it on a film that's really out of time yet. AirPlay speakers and real surround speakers, VoiceOver by ear, and macOS 26 itself (its way of feeding is checked on macOS 27). Smooth playback off the screen and the checks that need the Mac left alone are for before the release.

### D120 · Dialogue Boost and Night Mode in the player
31 Dec 2026 · App, for 1.10. The owner listened to the samples (prototype 8) and said "Build both", so both went in sounding as they did there.

- **Dialogue Boost,** Off, Medium or High: a voice separator that's part of macOS finds the talk, and the rest is held back while somebody speaks. High holds it back more. In a film with a centre speaker the talk comes from there; in stereo from the middle.
- **Night Mode:** quiet talk comes up and loud moments come down, measured against how loud the film usually is.
- **Off until switched on, then kept for every film.** They're in the Audio and Subtitles panel, the Playback menu and Settings. A film without sound shows neither.
- **With both off nothing changes:** the film's own sound goes to Apple untouched, as before. With either on, Tunnel decodes and shapes it itself and hands it on with the same speakers. Dolby Atmos is then ordinary surround, and the panel and Settings say so.
- **Switching while a film plays has no gap** and touches neither picture nor clock. It's heard after about half a second; the first time after about one (two at first; D121 changed how it's done). So that going back and forth to compare stays quick, Tunnel keeps the sound for 20 seconds after both are off, unchanged, before the film's own goes to Apple again. With Dolby Atmos that comes back at once.
- **Nothing was added to the download:** no new library or model.

**Checked:** in 19 kinds of sound, every speaker's sound comes out of the right speaker, on time, and follows on sample by sample at a change (38 checks); switching, jumping, pausing and double speed in playing films, by both ways of feeding Apple (26 each); the panel, the menu bar and the keys (14); and with them the player's and the other self-tests that run beside somebody using the Mac. Both on cost 1.5% to 3.9% of one processor core in 5.1 films (measured again in D121). The numbers for how much clearer the talk gets are in `docs/prototypes.md`.

**Not tried:** the owner hasn't heard it in the player yet. Smooth playback off the screen and the checks that need the Mac left alone are for before the release. VoiceOver by ear, and real surround speakers, haven't been tried.

### D119 · What goes in 1.10, and what follows it
30 Dec 2026 · Product. The owner's answers after the study in D118.

- **1.10:** Dialogue Boost, Night Mode, moving the sound earlier or later, a better Skip Intro, and issues [#6](https://github.com/siddharthrath1999/Tunnel/issues/6), [#10](https://github.com/siddharthrath1999/Tunnel/issues/10), [#15](https://github.com/siddharthrath1999/Tunnel/issues/15) and [#17](https://github.com/siddharthrath1999/Tunnel/issues/17). Sound samples for the owner come first.
- **After it:** films of one series together, several versions of a film as one title, extras and choosing a poster; and AirPlay, after a small trial of how well it works with every format. Older file types, more subtitle files, disc folders and other languages weren't picked for now.
- **IntroDB: yes, if its times fit real files.** Its whole list is fetched and looked up on the Mac, off until the viewer says yes, after the file's chapters and Tunnel's own listening.

**The list, looked at the same day:** 172,088 times for 103,479 episodes of 3,943 shows, and 1,177 films. 96% of them were sent in by one person each. In seasons with four or more episodes, 6.5% of the intros are over 5 seconds longer or shorter than the season's usual one. So it can fill gaps but isn't to be trusted blindly: nothing skips by itself on its word alone.

**Tried later the same day** on a season of eight episodes with their own chapter marks: all eight endings right, seven of eight intros within 2 seconds, one 11 seconds early.

### D118 · What comes after 1.9.1, and Notion is the owner's board again
30 Dec 2026 · Project. The owner asked for a study of what Infuse does that Tunnel doesn't, of IntroDB for Skip Intro and of the open GitHub issues, and for Notion to show where everything stands.

- **The order, set by the owner:** 1.10 with the GitHub issues that belong in it, then one thorough check of everything (does it work, look and feel right, run fast, stay safe), with the fixes.
- **The eight open issues,** read against today's code: all still true, none filed wrongly. [#15](https://github.com/siddharthrath1999/Tunnel/issues/15), [#17](https://github.com/siddharthrath1999/Tunnel/issues/17), [#6](https://github.com/siddharthrath1999/Tunnel/issues/6) and [#10](https://github.com/siddharthrath1999/Tunnel/issues/10) go in 1.10; [#14](https://github.com/siddharthrath1999/Tunnel/issues/14), [#7](https://github.com/siddharthrath1999/Tunnel/issues/7) and [#5](https://github.com/siddharthrath1999/Tunnel/issues/5) come after it; [#8](https://github.com/siddharthrath1999/Tunnel/issues/8) matters only with an App Store version.
- **File types Tunnel lacks beside Infuse:** OGV and OGM, RealMedia, 3GP, MXF, Windows TV recordings, H.266 and TTA are already in the FFmpeg Tunnel builds and only need switching on and testing. SMI, MicroDVD, MPL2, TMPlayer and Timed Text subtitles, and disc folders and images, need some work of our own. FFmpeg's ready-made DVD reader needs libdvdnav and libdvdread, which are GPL, so Tunnel can't use it.
- **Skip Intro, proposed and not decided:** IntroDB as a helper after a file's chapters and Tunnel's own listening. Its whole list is given away daily under the Open Database Licence (1.7 MB), so Tunnel could look things up on the Mac and tell nobody what's being watched. TheIntroDB forbids keeping a copy, so it's out.
- **Notion:** HQ is the owner's board again, brought up to date to 1.9.1, with a page of everything ahead. It's updated with each release and each change of plan. These notes stay the project's own record. Replaces the last part of D42.

**Not done:** Infuse itself wasn't installed; its features come from its own pages. How well IntroDB's times fit real files hasn't been tried.

### D117 · Tunnel 1.9.1 goes out
30 Dec 2026 · Release. The owner said "Check, then publish".

- **What's in it:** the new Settings (D116), nothing else.

**Checked on the very build that went out:** the player (270), and with it lists, shelves, posters, previews, subtitles, sound formats, damaged films, every page's layout in four window sizes and the new Settings (37), all in a corner of the screen; then with the screen to itself Settings in front of everything, with real clicks and keys (37), the library by mouse alone (56) and by keyboard (20), matching (57), new films, What's New, clicks in the player and full screen; smooth playback (17 of 17 kinds of film, no picture missing, also after a jump); Tunnel updating itself; and the disk image as downloaded back from GitHub.

**Not run again:** films in the cloud, on servers, on a network drive and from web links, every format's picture and disc subtitles on screen: nothing there changed since 1.9, which came out the same day.

**Not tried:** VoiceOver by ear, and, as before, Box, Proton Drive, a film that's only in iCloud, a real NAS or a server with a password.

### D116 · Settings made anew
30 Dec 2026 · App, for 1.9.1. The owner couldn't reach the foot of the Library page, and the two choices under silent previews didn't look as if they belonged to them: "make the menu options and buttons clear and modern like Claude's desktop app", and find the rest.

- **What was wrong:** each page had a height worked out in advance, in a window nobody could resize, and Library's was taller than a laptop's screen. Everything else followed from too much on five pages: explanations in long grey blocks far from their switch, updates inside About, posters from the internet inside Privacy, and button names that said little ("Look Through Everything Again", "Back to Standard").
- **The window** has its pages down the side, like the library's own: Playback and Subtitles; Folders, Posters and Previews, Details and Scores; Updates, Privacy, About. It takes any size from 720 × 420, opens whole on whatever screen there is, and every page scrolls, fading at the foot while there's more. The arrow keys go from page to page, and Escape closes it.
- **A setting says what it does right under its name.** What only matters while another is on hangs under that one, set in on an amber line, and folds away with it: the two kinds of preview, the countdown to the next episode, downloading updates, and how the posters from the internet are doing.
- **Privacy** lists everything that goes online, with On or Off and the way to its switch, and what's kept on the Mac.
- **"Remove…" for posters from the internet asks first now,** and switches fetching off. Before, one click removed them all, and they all came back.
- **Settings is in the library's sidebar too,** at its foot. It was only in the menu bar.
- **More scores** says what it needs while posters are off, where it used to vanish.

**Checked** in a corner of the screen, with a new check (`TUNNEL_PROBE=settings`, 37): every page in three sizes, eight folders with long names, the choices by mouse, the questions, the keys. Then the library's layout in three window sizes, its lists and shelves, previews, and the player's way into Subtitles.

### D115 · Tunnel 1.9 goes out
30 Dec 2026 · Release. The owner said "Check, then publish".

- **What's in it:** the new library, D110 to D113, and two faults found while checking it: a page that was open while its details arrived didn't show them (an old one), and a cloud drive's name could stand in the sidebar in place of a folder (new with the calmer sidebar, so it never went out).
- **What's New** has three short films of the new library, and the website shows it too: its film of posters, its words on filters and My List, and the guides' films, all recorded again from 1.9 (Box's app wasn't on the Mac, so a stand-in with Box's own icon shows it).
- **Home's banner** drifts slowly for twelve seconds. That takes a third of one core at most, and it rests after.

**Checked on the very build that went out:** the player (270), the lists (66), My List, Genres and Home's rows (51), every page's layout in four window sizes (150), posters, previews, subtitles, sound formats and damaged films, films from web links, on servers and on a network drive, all in a corner of the screen; films in the cloud (68) on the build just before it, with the same code; then with the screen to itself smooth playback (17 of 17 kinds of film, no picture missing, also after a jump), the library by mouse alone (55) and by keyboard (20), matching (57), What's New, clicks in the player and full screen; Tunnel updating itself; and the disk image as downloaded back from GitHub. Before that, the layout with the owner's own films (only read), a real Google Drive folder, TMDB, and a library made by 1.8.2.

**Not run again:** the pictures of every format and disc subtitles on screen: nothing in the engine changed since 1.8.2.

**Not tried:** VoiceOver by ear, and, as before, Box, Proton Drive, a film that's only in iCloud, a real NAS or a server with a password.

### D114 · Tunnel 1.8.2 goes out
30 Dec 2026 · Release. The owner said yes to checking and publishing it before the rest of 1.9. (D110 to D113 are the new library's, on their own branch until 1.9.)

- **What's in it:** artwork on every card of a film in the cloud or on a server (D109), and "Ends at" making way in the player.

**Checked on the very build that went out:** the player (270), subtitles, sound formats, damaged films, posters, previews, every page's layout in four window sizes and the rest of that group, films in the cloud, on a network drive, from web links and on servers, matching and titles, all in a corner of the screen; then with the screen to itself smooth playback (17 of 17 kinds of film, no picture missing, also after a jump), the library by mouse alone (46) and by keyboard (20), What's New, clicks in the player and full screen; Tunnel updating itself; and the disk image as downloaded back from GitHub.

**Not run again:** the pictures of every format and disc subtitles on screen, as nothing in the engine or in `Playback/` changed since 1.8.1.

**Not tried:** the owner's own library, and, as before, Box, Proton Drive, a film that's only in iCloud, a real NAS or a server with a password.
### D113 · More tags in plain words, and previews for films in the cloud
30 Dec 2026 · App, for 1.9, part 4, the last of the library. The owner agreed to tags in plain words without logos, and to previews that ask once before anything is fetched.

**Tags**

- **On a film's and a show's page, one short row under the facts,** never on the artwork: 4K, Dolby Vision, Dolby Atmos, "Subtitles in 6 languages", Audio description, Subtitles for the deaf, and which version it is ("Director’s cut", "Extended version", "IMAX"). A lone "1080p" isn't shown: the details below say it.
- **What a track is for** comes from the mark in the file, or from the track's own name in several languages (`Playback/TrackMarks.swift`). The details say it in full ("Audio description in English · Commentary"), and the Quality filter has both.
- **Spatial Audio isn't a tag:** it's what the Mac and headphones do with any surround sound, not something a file has.
- What older versions learned about files is read again once, only for files on this Mac or a drive.

**Films in the cloud**

- **Asked once, on the first such film's page,** with the usual size: "Show Previews" or "No Thanks". Settings > Library has the answer after that.
- **After a yes, small pieces are fetched,** only for the film the viewer is looking at, never ahead of time, beside a playing film, over a phone's hotspot or in Low Data Mode, and never more than about 120 MB. Seventeen real films needed 6 to 66 MB of reading; Google Drive brought about twice what was read.
- **Only from Google Drive and Dropbox,** which hand over the parts that are read. OneDrive brings the whole film, and others are untried: there a preview is made once a film was played, from what that left on this Mac. So it is after a no, with nothing fetched. Films on servers have none.
- **The artwork drifts a little closer** where there's no preview to play, once, and not with Reduce Motion.
- **Episodes in the cloud or on a server get TMDB's picture** until they have one of their own, under the same switch as the rest of TMDB.

**Checked:** the pretend cloud (67 checks: nothing is read before a yes or after a no), the real Google Drive test folder (a preview 5.8 s after the yes, 4.3 MB fetched), a real Dropbox film with nothing fetched, tags and tracks on films made for it, episode pictures with a stand-in for TMDB, every page's layout in four window sizes, lists, shelves, cards, previews and the library by mouse. Not yet: the question in the smallest window looked at, the drift's cost on the processor measured, episode pictures from the real TMDB, the library by keyboard in front, VoiceOver by ear, and the owner's own library.

### D112 · My List, Genres, and rows Home thinks of
30 Dec 2026 · App, for 1.9, part 3. The owner chose My List as the only thing saved by hand, and Genres in the sidebar (D110); this is how they work.

- **My List is a bookmark,** on Home's banner, on a card that opens, on every film's and show's page, and in the right-click menus. The drawing had a plus that became a tick; a tick already means watched, right beside it, so this is a bookmark that fills in amber.
- **It holds films and whole shows,** the latest first, with the same filters and orders as Films and Shows, and "Films and Shows" to tell the two apart. A title stays after it's watched, until it's taken off.
- **It's kept on this Mac only,** with what was watched. It knows a film by its file and by its name, so a better copy takes the old one's place, and a film whose drive is away waits.
- **Genres is a page of large pictures,** one for each genre the library has, those with most titles first. Each picture is from one of its titles, a different one where there are enough. Films and shows are together there: TMDB's "Sci-Fi & Fantasy" for shows counts as both of the films' genres.
- **A genre's page** is a list like Films, without the genre filter. The genres on a film's page lead there too.
- **Home's rows:** Continue Watching, My List, Recently Added, Because You Watched…, two genres, With or Directed by someone, and Watch It Again. My List, the genres and the people lead to their own page.
- **Each row needs enough to be there:** three titles for Because You Watched and Watch It Again, six unwatched ones for a genre, four for a person. What's watched, begun or on a drive that's away isn't suggested, and no row begins with what the rows above it show. A small library keeps a short Home.
- **What's alike:** the same series counts most, then the same director, the same leading actors, and shared genres, a rare one more than a common one. All of it is worked out on this Mac; nothing is asked or sent.
- **The genres and people change by the day,** and stay the same all day. Rows are only worked out again on coming to Home or when the library changes, so nothing moves under the pointer.
- **Go menu:** My List is ⌘4 and Genres ⌘5.

**Checked:** a new check, `shelves`: the rules on made-up titles, then the real pages by clicks and keys; the rows of 5,000 made-up films take about 0.15 s, and only when something changed. The library by real clicks (with My List and Genres), every page's layout in four window sizes, the Films and Shows lists, posters and cards that open, silent previews and films in the cloud were checked again and passed. Looked at with the demo library and with 126 films and 13 shows. Not yet: the whole library by keyboard in a window that's in front, by ear with VoiceOver, and with the owner's own library.

### D111 · Films and Shows: every title, with filters and an order on one line
30 Dec 2026 · App, for 1.9, part 2. The owner chose "All films, filters on top" (D110); this is how it works.

- **One line at the top, which stays:** the page's name, Genre, Quality, Year, Length, Not Watched and Where It Is, and at the right how many there are ("33 of 126") and their order. Posters fade out before they reach it. In a small window the filters get a line of their own.
- **Several in one menu mean any of them, several menus mean all of them.** "Drama, Thriller" and 4K finds every drama or thriller in 4K. Each choice says how many titles it would leave, and one that would leave none is grey.
- **A filter is only there when it has something to choose from.** With every film on one drive there's no Where It Is; with nothing watched, no Not Watched. More than twelve different years become decades.
- **Quality in plain words:** 4K, 1080p, Dolby Vision, HDR, Dolby Atmos, surround sound, from the file or, before it's been read, from its name (D105). Dolby Vision counts as HDR too. What sound a cloud film has is only known once it has played.
- **Six orders:** title, recently added, year, score, length and last watched. Choosing the same one again turns it round. What isn't known (no year, no score) always comes last. Under each poster is what it's sorted by.
- **The order is remembered, the filters aren't,** once Tunnel closes: a library that opens with half its films gone would frighten.
- **Shows have the same,** without a length. A show is watched once every episode is, and a new episode brings it to the top of Recently Added.
- **Larger posters,** six across in a usual window on a laptop, with rounder corners and "2025 · 4K · Dolby Vision" under them. A soft light from the first poster is behind the page's top.
- **The menus are our own, solid and in the page,** so they stay open while several things are picked. They work by mouse, by the arrow keys, Return, Space and Escape, and with VoiceOver's labels.

**Checked:** a new check, `lists`: the rules on made-up titles, then the real page by clicks and keys; 5,000 made-up films are sorted, filtered and counted again in about 55 ms. Looked at with 126 films and 13 shows in three window sizes. Every page's layout in four window sizes, posters and cards that open, the library by real clicks, silent previews and films in the cloud were checked again and passed. Not yet: by keyboard in a window that's in front, by ear with VoiceOver, and with the owner's own library.

### D110 · The library's new look: framed, with larger cards
30 Dec 2026 · App, for 1.9. The owner found the library good but limited and dated, sent Netflix's pages as a reference, answered four questions and chose from two drawings (`design/round-5`): "Framed, larger cards", drawing B with drawing A's four larger cards across.

**What the owner chose**

- **The sidebar stays, refined:** slimmer and calmer, with My List and Genres to come.
- **Wide cards in Home's rows, posters in the full lists** of films and shows.
- **The Films page has every film with filters on top,** no banner there.
- **Saved by hand: My List only.** No hearts, no collections of one's own.

**The new Home (part 1)**

- **A framed banner.** Its picture stands in a rounded frame, with the title's lettering, facts and quality, two lines of story and the buttons. Small pictures at its right change the film: what you were watching first, then up to three that are new. It never changes by itself.
- **The banner's colours light the page.** The picture is worked out once as a very soft, small one and only stretched after that (`HomeGlow.swift`), so scrolling costs nothing. It's kept dark enough for white words, and it's off with macOS's Increase Contrast.
- **Wide cards with each title's own lettering** on its artwork, four across in a usual window and the fifth looking in. A title without lettering has its name in a serif face. Under Continue Watching one line says where you are.
- **The opened card is new:** a larger picture and lettering, the facts, what's good about the file in a few plain words ("4K", "Dolby Atmos", "Subtitles in 6 languages"), and Play across its width. The light of the film's colours is around it. The words are never on the picture and never a logo (D73).
- **The sidebar:** Home, Films and Shows without a label or counts, then "Places" for every drive, cloud, server and folder. Only the chosen row's symbol is amber.

**Checked:** posters and cards that open, colours and flights (with new checks for the banner, a wide card and the page's light), every page's layout in four window sizes, silent previews, films in the cloud, and the library by real clicks. Not yet: the library by keyboard, which needs the Mac left alone, and a really large library.

**Later parts of 1.9:** sorting and filters, My List and Genres, more rows on Home, more tags (audio description needs a mark from the engine), previews for films in the cloud.

### D109 · A card is never blank while its title has artwork
30 Dec 2026 · App. The owner saw blank cards on Continue Watching for films in the cloud, whose artwork only came up under the pointer.

- **Why it was so:** those cards show a frame from the film itself, and Tunnel reads no film in the cloud or on a server by itself (D88), so there was none to show. The opened card had the backdrop, the closed one never asked for it.
- **Now the artwork stands in** when there's no frame: an episode's own still where the viewer has one, then the backdrop (a show's, for its episodes), then the poster. An upright poster stands in front of itself, softened, so a wide card isn't filled with a cut-off face. The same goes for a drive that's away. Only a title with no artwork at all keeps the quiet symbol.
- **Nothing more is fetched or read:** the pictures are those the title's page already keeps.
- **Not yet:** episodes of a show in the cloud share the show's backdrop until each has been played or has a still of its own. Stills from TMDB come with the new library (1.9).

**Checked:** `scripts/check-cloud.sh` has films begun but not on this Mac, one with a backdrop, one with only a poster, a show and one with nothing, and reads the cards' colours off the window; it also checks that none of the films was read. Opened posters and every page's layout passed too.

### D108 · The website, after the owner used it: films ready in time, better demos, real icons, picture guides
30 Dec 2026 · Website. The owner liked the new site (D107) and asked for four things. It replaces D73's "no logos" for the website, and widens D103's.

- **Films are there before you reach them, and start softly.** Cloudflare hands over whole films only, and slowly, and the page asked for each one only once it was on screen, in a box that was still invisible. Now a picture stands in every box from the start, films are fetched whole ahead of time, nearest first and three at a time, and each fades in over its own first picture. The opening film is a third smaller. The comforts play one after another, not all at once.
- **Every demo is made again, like a good product film:** the camera moves closer to what matters, the rest goes a little darker, a clear pointer glides there and a ring marks the click. The app draws its own player and library, as before; only the camera, the shade and the pointer are added (`scripts/demo-camera.swift`). GitHub's README has them too.
- **Real icons, small and beside the names:** Google Drive, OneDrive, Dropbox, iCloud Drive, Box and Proton Drive, and our own drawings of a folder, a drive, a NAS, a server and a link.
- **One quiet row of five format logos:** 4K Ultra HD, HDR10, Dolby Vision, Dolby Atmos and DTS, in one colour. The owner chose this knowing the risk: they're licensed marks and Tunnel is no partner. Nothing claims certification, the footers say whose they are, and a logo comes down the day its owner asks. The app keeps plain words.
- **Guides, on pages of their own** ([tunnellabs.online/guides](https://tunnellabs.online/guides/)): twelve, one for each place films can be and one for names, each with a film, steps with pictures, what's good to know, and what to do if something isn't right. Plus "Not sure which one is yours?" and a short list of words. The home page stays as simple as it was and links to them. Where something hasn't been tried for real, the guide says so.

**Checked:** Safari's engine and Chromium, every page from 390 to 1440 points wide; scrolling fast through the home page on a slow line (500 KB a second) and a quick one (4 MB), with no empty box on either; less motion; no script; every link.

**Not tried:** a real phone, Firefox, a real NAS, a home server with a password, Box and Proton Drive with an account, and a film that's only in iCloud.

### D107 · The website, made new
29 Dec 2026 · Website. The owner asked for a thorough overhaul, saw it drawn (`design/round-4`) and said "Yes, build it".

**Why:** the old page didn't do Tunnel justice, and its list of formats was poor. The new one says three things in balance: all your films in one place, a beautiful player, and streaming's comforts for films you own.

- **One idea carries it:** you walk into a tunnel made of films, and out into the light at its end, where the download is. The tunnel is made from about fifty scenes of the open films (`scripts/tunnel-art.swift`).
- **"Where do you keep your films?"** comes first: three steps beside the app's own page of services, then every place by name, each with what to expect of it. Services' logos are only inside that picture of the app; the page itself uses plain names (D103), and says Box and Proton Drive are new.
- **Formats are large plain words** in four lines, with every detail one click away. No logos (D73).
- **The reel of films stays,** larger and calmer. It turns by itself until someone picks a film.
- **The comforts sit along one film's timeline,** from Skip Intro to the scene after the credits.
- **Type:** Bricolage Grotesque for headings (Open Font License), served from our own site. Nothing is loaded from anywhere else, still.
- **What's New and the install guide** have the same look.
- **Films loop without a blink:** each one's end melts into its beginning. Phones get closer cuts, so the words in them can be read.

**Checked:** Safari's engine and Chromium, windows from 390 to 2560 points wide, every film playing (also from a server that only sends whole files, as Cloudflare does), the reel, the phone menu, the questions, every link, contrast, less motion, and the page without script.

**Not tried:** a real iPhone or Android phone, a swipe on a real touch screen, and Firefox.

### D106 · Tunnel 1.8.1 goes out
29 Dec 2026 · Release. The owner said "Check, then publish".

- **What's in it:** a film's quality as one plain line, for cloud films before they're played too, and nothing about the network (D105). What's New for 1.8 no longer tells of the bars and speeds this takes out, as the app shows both versions' lines together.
- **One check failed on the way, and Tunnel wasn't at fault.** The check by mouse alone opens the page for a NAS. macOS then asked, in front of the library, whether Tunnel may find devices on the network, and the sidebar took no more clicks. The check uses the pretend network now, and says so when another app is in front.

**Checked on the build that went out:** a mouse alone (46), every page's layout in four window sizes (140), matching (55), titles (23) and odd files (4).

**Checked on the build before it,** which differs only in that check: the keyboard (20), What's New (12), clicks in the player (29), full screen (14), smooth playback (17 of 17 kinds of film, no picture missing, also after a jump) and Tunnel updating itself. The rest is under D105.

**Not tried:** the owner's own library and their real Google Drive with the new line, and, as before, Box, Proton Drive, a film that's only in iCloud, a real NAS or a server with a password.

### D105 · Quality is one plain line, and nothing about the network
29 Dec 2026 · Design. The owner's call after using 1.8; it replaces the "Real quality" half of D102. Not out yet.

**Why:** the five small bars look like a signal's strength, so they said "network" where "quality" was meant. A film's quality and the speed of a connection are separate things, and the speed needn't be shown at all. Also, a film in the cloud showed no quality before it had played, without a word why.

- **One line, "Quality",** in place of "Picture", "Quality" and "Internet": "1080p", "4K · Dolby Vision". The same on a film's page, a show's and the pause screen, and the same for a film on this Mac, on a drive, in the cloud or on a server. No bars, no grades from Low to Excellent, no Mbit/s.
- **From the file itself** wherever Tunnel has read it. **A film that's only read when it plays** has it from its name or its folder's till then ("Harbour.2024.2160p.HDR.mkv"), and nothing is fetched for that. Once it has played, what the file says replaces what the name said.
- **A name that says nothing, or two different things, isn't guessed at:** the line says "Shown once played".
- **Small pictures have names too** ("480p", "576p"), instead of "720 × 304".
- **Everything about speed is gone:** the "Internet" and "Network" lines, the pause screen's sentence, the message "Your internet is slower than this film", and the measuring behind them. The engine and the player's session are again what they were in 1.7.1, line for line. A film that comes in too slowly waits with the loading circle and goes on by itself, as before 1.8.

**Checked** in a corner of the screen, behind other windows. On the finished build: cloud folders with a pretend service (52), which now also sees a film named 1080p become 720p once it has played, and titles (23). On the build before it, which differs by the wording of "Shown once played" and one check: every page's layout in four window sizes (140), the library (35), matching (55), new files (13), odd files (4), the player (122), its clicks (25), clicks beside a panel (19), loading (3), the pause screen (9), episodes (17), the menu (14), where subtitles are (10), web links (53) and a library on a server (74).

**Not run yet:** a mouse alone, the keyboard and smooth playback in full screen. They need the screen to themselves and come before it goes out (they did: D106). The owner's own library hasn't been opened with it.

### D104 · Tunnel 1.8 goes out
29 Dec 2026 · Release. The owner said "Check, then publish".

- **What's in it:** "Needs a Look" and how good a film's file really is (D102), and one page for adding films with every service on it (D103).
- **Two faults found and fixed on the way out,** neither ever published:
  - After "Add Films and Shows", a click on the row it was opened from, such as Home, did nothing: the sidebar's list still counted that row as chosen, and says nothing about a row that's chosen already. Nothing is chosen in the list now while that page is open. The check by mouse alone found it, the first time it ran with this page in it.
  - On "Needs a Look", a row kept its old poster for a moment after "Yes", and could blink away on Undo. The page now hears of an answer once the library has it. Filming the page for What's New showed it.
- **What's New's picture of the page** shows Google Drive's and iCloud Drive's own icons, as they stand on a Mac with those two. The others are Tunnel's grey cloud, as Microsoft allows none of its logos and Dropbox wants to be asked (D103).

**Checked on the build that went out:** a mouse alone (46), the keyboard (20), What's New (12), every page's layout in four window sizes (140), the library (35), matching (55), titles (23), new files (13), odd files (4), cloud folders with a pretend service (48), the player (107), its clicks in a corner (25), clicks beside a panel (19), loading (3), the pause screen (9), episodes (17), the menu (14) and where subtitles are (10).

**Checked a build or two earlier the same night,** which differs only by the sidebar's line above and the checks themselves: smooth playback (17 of 17 kinds of film, no picture missing, also after a jump), clicks in the player (29), full screen (14), and Tunnel updating itself (10).

**Not tried:** Box, Proton Drive, a film that's only in iCloud, a real NAS or a server with a password, a connection that's really too slow, and the owner's own library with "Needs a Look".

### D103 · One page for adding films, with every service on it
29 Dec 2026 · Design. The third of the five phases, and the last piece of 1.8.

**The page**

- **Every place films can come from is always listed:** this Mac and its drives, six cloud services (Google Drive, OneDrive, Dropbox, iCloud Drive, Box, Proton Drive), a NAS, a server and a web link. A service this Mac doesn't have is grey with "How to add it", so nobody has to know that it's possible. Before, a service only appeared once its app was there.
- **How to add one is three steps,** with a link to the maker's own page. The steps tick themselves as the app is installed and signed in to, as Tunnel looks every two seconds while the page is open.
- **It replaces the menu** behind "Add" at the foot of the sidebar, and the first screen a new viewer gets shows the same places.
- **Logos come from the service's own app** on this Mac: always the current one, nothing fetched or kept. Without the app there's its name and a plain grey cloud, as Microsoft gives no right to show its logo and Dropbox wants to be asked. The small marks on posters stay Tunnel's own (D88).

**How each service brings a film in,** tried with one open film in the owner's own accounts

- **Dropbox** brings pieces, as Google Drive does (D92): the film played after 3 seconds, with 19 of its 110 MB here. A jump to where nothing was yet took 9 seconds.
- **OneDrive brings the whole film before it hands over any of it.** Its Mac app has no other way, so Tunnel can't change that. Instead of a silent wait, a small window says how much is here in per cent and that the film plays once all of it is. 110 MB took about 15 to 30 seconds; a film of 10 GB takes as long as downloading it.
- **A film too big for this Mac** is told of before OneDrive starts on it, with the film's size and the room there is.

**Known limits:** the next episode from OneDrive waits for its whole file too. Box and Proton Drive haven't been tried, as nobody here has them, and iCloud Drive not with a film that was away. Their how-to windows say so.

**Checked,** on the finished build, in a corner of the screen: cloud folders with a pretend service (48), a film from the real OneDrive, the library (35), matching (54), titles (23), new files (13), odd files (4), folders on a server (76), network drives (68), the player (107), its clicks (25), clicks beside a panel (19), loading (3), the pause screen (9), episodes (17), the menu (14) and where subtitles are (10). **On builds a few lines older:** every page's layout in four window sizes (140), and a film from the real Dropbox.

- **Not run yet:** a mouse alone and the keyboard, which have new steps for this page, real full screen, What's New and smooth playback. They need the screen to themselves and come before 1.8.
- **A mistake on the way:** the first test film put into OneDrive was made to leave this Mac before OneDrive had finished sending it, and OneDrive then dropped it. Only that test film was lost. A copy may leave the Mac once macOS itself agrees, never by force.

### D102 · "Needs a Look", and how good a film's file really is
29 Dec 2026 · Design. The second of the five phases. Not out yet: it goes out with the third, as 1.8.

**Needs a Look**

- **One list of what Tunnel couldn't place,** in the sidebar under Shows, and only while there is something in it. Each title has its best guess beside the file's own name and a picture from the film. One click says yes; a show is answered once, for all its episodes.
- **Tunnel guesses here and nowhere else.** A guess (`TitleMatch.guess`) is far more forgiving than what Tunnel decides by itself (`worth`), as the viewer has the last word: "Seven" may be "Se7en", "Hobbit 1" the first of the three. One that would only puzzle isn't shown.
- **Where guesses come from:** what TMDB answered and Tunnel turned down, a search by the title's first words, and the best-known films of the file's year. That last one sends only the year. They're kept, so opening the page asks nothing.
- **What was answered stays on the page** until the viewer leaves it, with an Undo. "Leave It" keeps the file's own name for good, for home videos; "Fix the Match…" can still change that.
- **Titles missed by older versions are asked about once more,** to have a guess.

**Real quality**

- **Resolution alone misleads:** a poor 4K file can look worse than a good 1080p one. A film's page, a show's and the pause screen say how good the file is in one word of five, from its size, length, format and picture (`Library/FilmQuality.swift`), with what it takes a second beside it on the pages. A small picture is never called more than "Good", and a file too small to be a whole film isn't judged.
- **Nothing over the film while it plays,** as decided before (no tags on the picture).
- **Whether the internet or network is fast enough:** the engine times what it reads anyway, and never reads more to find out. The middle of the last three measurements counts, so one hiccup doesn't. The speed is kept for the place a film came from, and other films there say beforehand whether they'll play without stopping.
- **A film that keeps running dry says why,** once: "Your internet is slower than this film". It goes away as the film goes on.
- **Not a choice of qualities:** Tunnel plays the original file, and there is only one.

**Checked**, on the build with everything in it, in a corner of the screen: the player (107), its clicks (25), episodes (17), the menu (14), clicks beside a panel (19), loading (3), where subtitles are (10), the pause screen (9), the library (35), cloud folders (36) and every page's layout in the usual window (45). **On builds a few lines older:** the layout in the other three window sizes (87), matching (54), titles (23), odd files (4), new files (13), web links with a slow server (56), a library on a server (76) and network drives (68).

- **Real TMDB:** "Seven (1995)", "Harry Potter 7 Part 2 (2011)" and "Hobbit 1 (2012)" each got the right guess, and "Friends Remastered" was placed without one.
- **Known limit:** a home video whose name ends like a film's may get that film as its guess ("… Holiday" is asked about as "The Holiday"). "Leave It" answers that.
- **Not run yet:** a mouse alone and the keyboard, which have new steps for this page, and smooth playback in full screen. They need the screen to themselves and come before 1.8. The owner's own library and a really slow connection haven't been tried either.

### D101 · Tunnel 1.7.1 goes out
29 Dec 2026 · Release, with the owner's OK. Only how names are read and matched changed since 1.7 (D100), so the checks were chosen to match.

- **On the very build that went out:** fixing a match (41), a mouse alone (31), clicks (29), the keyboard (18), real full screen (14), What's New (12), folders on a server (73), every page's layout in four window sizes (119), smooth playback in full screen (17 of 17), and a copy updating itself.
- **On a build with one line less** (how a server's address is told from a drive's, checked again above): the player (88), its clicks (25), clicks beside a panel (19), episodes (17), the menu (14), loading (3), the library (35), titles (23), new files (13) and odd files (4).
- **Not tried:** the owner's own library, and the real cloud services and servers that 1.7 hadn't been tried with either.

### D100 · File names as people write them
29 Dec 2026 · Design. The first of five phases the owner agreed on 28 Dec (the Roadmap has them). Read with the names of a real library, 73 films and 159 episodes: 41 episodes showed up as films, ten belonged to a show called "… Season 1", nine films found nothing and two found the wrong one.

- **An episode is known by more marks:** "S6:E1", "S02.E03", and "EP.01" with nothing before it, where the folder names the show. A folder for one season or several ("Show Season 1", "Show S01-S03 Complete") names the show without them. A film keeps its name: an episode is only made of a file when its own name, or a folder for shows, says so.
- **What a website or a streaming service adds to a title goes,** at its end only ("full movie in English HD", "Netflix").
- **An answer is judged by three things** (`Library/TitleMatch.swift`): how alike the titles are, how close the year is, and how many people know the film. A famous film a year off beats an unknown one from the right year. Apostrophes, dots, "vs", Roman numerals and a letter or two misspelt no longer count against a title; somebody's own number doesn't either, when the year and all else agree.
- **When nothing looks alike, TMDB is asked what else its answer is called,** since it searches every name a title has but doesn't say which it found: "Shingeki no Kyojin", "Fast and Furious 8". Still nothing guessed: a wrong poster stays worse than none.
- **What the viewer chose by hand follows its title** to its better name, with its details, before anything is asked online. The keys everything is kept under stay as they were. A choice made for an episode that was taken for a film can't come along: it was a film's.
- **Uncertain matches by older versions are looked for once more,** only those under another title or year than the file's.
- **A found title is written as it should be,** films and shows, in the player too, unless the file says more or it's in another language.
- **Also put right on the way:** a season added to a show later never got its episodes' titles; and the "Sample.mkv" beside some films became a film of its own.
- **Checked** on those 232 names with TMDB itself: every title finds its film or show, and those that were right stayed right. Then old rules against new on 128 typical names: 20 better, none worse. And the name rules, and matching with a pretend TMDB, in the self-tests.
- **Known limits:** TMDB doesn't offer "Se7en" for "Seven", and "Harry Potter 7 Part 2" finds nothing. Such titles are what the next phase's page is for.

### D99 · Tunnel 1.7 goes out
28 Dec 2026 · Release, with the owner's OK. Films from SFTP and FTP servers (D95, D97, D98), and one crash fixed.

- **On the very build that went out**, in one agreed stretch of ten minutes on the owner's screen: What's New (12), the keyboard (18), a mouse alone (31), clicks (29), full screen (14), smooth playback in full screen (17 of 17), every format (33 of 33), disc subtitles (10 of 10), and a copy updating itself.
- **On the same code just before:** servers (187 checks), web links (53) and the library (108). **Earlier in 1.7, before the last changes to servers:** cloud folders and network drives; the player, every page's layout and the engine on the build of D98.
- **After it went out:** the live download is byte for byte the one checked, and a copy of the released 1.6.1 updated itself to it from the live list. Found on the way: [#17](https://github.com/siddharthrath1999/Tunnel/issues/17), a small delay if you answer the updates question while Tunnel is still looking.
- **What's New is filmed against a pretend server.** The tour behind it learned the server's page, and can be rehearsed in a corner behind other windows, so the screen is needed for a minute only.
- **Said openly in the release notes:** no real NAS, no real server that wants a password or a code, and no real protected FTP server has been tried.

### D98 · Servers that ask for a code, and FTP with its risk said plainly
28 Dec 2026 · Design. The third and last piece of 1.7: servers that want a one-time code besides the password, and films and folders on FTP servers.

- **A code is asked for in the server's own words,** in a field that appears when it's wanted, and used once: Tunnel never keeps one. As each connection may want a new code, Tunnel leaves such a server alone until the viewer opens something from it, and keeps the connection while it can.
- **FTP goes through the curl that macOS already has,** as SFTP goes through its ssh: no new package, no new licence, no encryption of our own. The address says how Tunnel talks to the server, and it never quietly becomes less protected than that.
- **Protected first, always.** Whoever types `ftp://` gets a protected connection (TLS) if the server can. If it can't, Tunnel says that the name, the password and the films could be read by others on the way, and goes on only after "Connect Anyway"; until then nothing has been sent. Return doesn't agree to it. The sidebar says so too, when the pointer is on such a server.
- **A certificate the server made itself,** as most NAS boxes do, is asked about once, by its fingerprint. A changed one is refused until the viewer accepts it.
- **FTP hands over a file from one place to its end,** one per connection. So a film keeps two places open, as much as the server allows; one that lets in a single connection works too, and the film and its subtitles take turns.
- **A server that can't begin a film in the middle** is turned down with the reason, as web links to such places are: every jump would have waited for good.
- **Faults the checks found on the way:** a refused connection was asked for again thousands of times a second (now after a while, and longer each time); a shortcut that saved a question made curl start every film from its beginning (taken out, and bytes from the wrong place can't be taken for right ones now); a server with "code" in its own name was asked the wrong thing; a server that had hung up on an idle connection counted as gone. Test copies of Tunnel no longer answer the Mac's play key.
- **Checked** on this Mac with pretend servers of both kinds (187 checks, `scripts/check-servers.sh`), which write down every order: no password went out unasked, and Tunnel only ever asked for reading. Then with a real FTP server in Germany that lets anybody in, about 270 ms away; it offers only the open kind, and so Tunnel asked first. A film of about 1 Mbit/s opened in 15 to 20 s, played, and each jump took 5 to 10. That's slow because FTP needs a dozen questions one after another, and each takes a trip there and back. A film of about 32 Mbit/s kept stopping to load: the line gave about 13.
- **Then what lies beside it:** web links (53), cloud folders (36), network drives (68), the library (108), the player (142), and every page's layout in four window sizes. The web check still expected FTP links to be turned down; put right. The checks that need the whole screen wait for 1.7's release.
- **Not tested yet:** a real server with a password or a code, a real protected FTP server, one of a NAS. **Known limit:** when a server that wants codes breaks off in the middle of a film, the film has to be opened again to type a new one.

### D97 · A server in the library, its password in the Mac's keychain
28 Dec 2026 · Design. The second piece of 1.7: folders on an SFTP server join the library, and subtitle files beside their films are found.

- **A server is a drive like any other,** with a small icon and "On the server “nas.local”" inside. It's added from the same menu as folders and a NAS, on a page of its own: sign in, check the fingerprint, pick a folder. An `sftp://` address typed on the NAS page leads there too.
- **Tunnel asks only for lists of names.** Films join by name and size, and no film is read until it's played; its length and what's in it are filled in then. The viewer's own details, posters and subtitles are small, so those are copied to this Mac, and brought in again only when they change.
- **It keeps up by itself:** when Tunnel opens, when it comes to the front, every ten minutes, and when a server answers again; never while a film plays from a network. A server that doesn't answer keeps its films in the library, greyed, with "Try Again".
- **Passwords go into the Mac's keychain,** as an entry only Tunnel may read; leaving "Remember the password" off keeps it until Tunnel closes. As Tunnel isn't signed by Apple, macOS may ask once more after an update, and Tunnel lets it ask only when the viewer is connecting or playing. A password the server refuses is never tried again by itself. It's forgotten when the server leaves the library.
- **A server that was set up anew can be accepted** now (D95 only refused it): the page says what changed and shows the new fingerprint, and Return doesn't agree to it.
- **A fault found on the way, older than this piece:** removing a folder while Tunnel was still about to look through it could close the app. It could happen with any folder in 1.6.1, rarely. Put right for all of them, and checked on a server.
- **Checked** on this Mac with macOS's own SSH server and a stand-in that wants a password (90 checks, `scripts/check-servers.sh`): 2,000 films in 421 folders are listed in under a second. Then what lies beside it: web links, cloud folders, a NAS, the library, the player, subtitles, posters, previews and every page's layout. The cloud, web and NAS checks shared one test library, so run together they spoiled each other; each has its own now.
- **Still to come:** servers that ask for a code, then FTP. **Not tested yet:** a real server, one far away, one with a real password, and macOS's own question after an update. The checks that need the whole screen (a mouse, the keyboard, smooth playback) wait for 1.7's release.

### D96 · Tunnel 1.6.1 goes out
28 Dec 2026 · Release, with the owner's OK. Only the library's pages changed since 1.6 (D94), so the checks were chosen to match.

- **On the very build that went out:** the library (35), a mouse alone (31), the keyboard (18), fixing a match (33), titles (23), What's New (13), posters (33), previews (22), every page's layout in four window sizes (117), smooth playback in full screen (17 of 17), and a copy updating itself.
- **Two checks got better:** What's New is opened in front, where its picture moves; and smooth playback is no longer judged on a handful of pictures, since a film that stands still misses none. One film's measurement had been cut short that way; measured again three times, it was smooth.
- D95, the first piece of 1.7, isn't in it. It's on the branch `servers`.

### D95 · SFTP through the ssh that macOS already has
28 Dec 2026 · Design. The first piece of 1.7: a film plays from an SFTP server, by its address (`sftp://nas.local/Films/film.mkv`), in File > Open Web Link….

- **macOS makes the connection, Tunnel only speaks SFTP through it.** Every Mac has OpenSSH, and Apple keeps it up to date. So there's no new package, no new licence and no encryption of our own, and the viewer's own keys and ssh settings work.
- **Films go the way of web links (D90):** well read ahead, waiting when the server is slow, going on by themselves when the connection is back. Tunnel asks only for what comes in within about half a second, so a jump doesn't wait long for what's still on its way.
- **Tunnel only reads.** It has no way to change or delete anything on a server.
- **A server it hasn't met is asked about,** with its fingerprint, before anything is sent to it. One whose fingerprint has changed is refused. Tunnel keeps a list of its own and never writes in the viewer's `~/.ssh`.
- **Passwords** are kept in memory while Tunnel is open. They reach ssh through a helper, never on a command line.
- **Checked** with macOS's own SSH server on this Mac (28 checks, `scripts/check-servers.sh`): a film opens in 0.8 s, jumps land in half a second, a broken connection and a silent server are got over, and what's read is what's on the disk.
- **Still to come:** folders on a server in the library, with passwords in the keychain; subtitle files beside the film; a way to accept a server that was set up anew; servers that ask for a code; then FTP. **Not tested yet:** a real server, one far away, and one that wants a real password.

### D94 · A picture never decides how big its card is
28 Dec 2026 · Fix, and a new check. The owner's screenshot of 1.6: a card of Continue Watching lay under the sidebar, cut off. "What are more of such bugs and issues you missed?"

- **The cause:** the film's picture is 2.4 times as wide as it is high, and stretched its 16:9 card to that shape: over its neighbours, where a click could start the wrong film, and under the sidebar. An upright film made its card three times as high. It has been so since the first library; every film in the test libraries is 16:9.
- **The rule now:** a card's box says how big it is, and the picture fills it and is cut to it.
- **Also found and fixed, in the same hunt:** on Home and the pages, tall lettering and a long story climbed into the title bar; Home's story and the line above it were printed over each other for a moment as a preview began or ended; a poster that isn't 2:3 was squashed on its page; after "Use No Match" a page kept the old poster; a long show's row of seasons didn't show the one that was chosen; the library's window could be made far too small.
- **The check:** a small library of awkward films, and every page measured in four window sizes, about 100 looks (`TUNNEL_PROBE=layout`). On 1.6 as published, it finds the owner's fault at once. The owner's own 14 films were measured the same way, only read: all right.
- **Not tested yet:** dragging the window's edge by hand to its smallest size (macOS asks the window, and the window's answer is checked).

### D93 · Tunnel 1.6 goes out
28 Dec 2026 · Release. The owner's words: "Use my screen" for the checks, then "Publish 1.6".

- **Everything passed:** the library's own checks, the mouse, keys and real full screen; smooth playback (17 of 17 kinds of film, no picture missing); all 33 formats; disc subtitles, TV recordings and updating. The library, the mouse, What's New and smooth playback passed again on the very build that went out. The owner's files were still uploading, and it made no difference.
- **The player's whole suite,** subtitles and sound ran earlier the same day (D91). Since then only the way cloud folders are looked at has changed, and the version.
- **What's New says plainly** that OneDrive, Dropbox and iCloud Drive haven't been tried with a real account, and asks people to say if theirs gives trouble.
- **The website's words changed with it:** a NAS no longer has to be connected in Finder first, and web links are named among the reasons Tunnel goes online.
- **Next:** 1.7, servers over SFTP, then FTP with a warning that it sends the password unprotected.
- **Not tested yet:** a real NAS, looking on a real network, and what's listed under D88 to D92.

### D92 · A real Google Drive brings films in piece by piece, and its folder is left alone while one plays
28 Dec 2026 · Test and design. The owner signed in to their Google Drive for this. Two copies of one of Blender's open films went into a folder "Tunnel Test", and their copies on this Mac were let go before each run.

- **Only part of the film comes down,** in pieces of about 4 MB, wherever it's being watched. A 47 MB film started with 4 to 8 MB of it here, and jumps brought in only what they needed. So nothing has to be built for a service that hands over whole films only, as far as Google Drive goes.
- **Tunnel brought in nothing by itself:** added, listed and looked at, both films stayed off the Mac.
- **How long it takes is the connection's to say.** While the owner's own files were uploading, films opened in 4 to 26 s and jumps landed in 4 to 36 s. Plain reads of the same files without Tunnel took 3 to 39 s. Once going, ten seconds of film played in ten seconds each time.
- **One fault found and put right:** Google's app touches a file for every piece it brings in, and Tunnel took each touch for news and read the folder again every two seconds or so while the film played. Cloud folders are now looked at no more than once in ten seconds, and not while a film plays from a drive on the network, a cloud or a link. What changed meanwhile is looked at once it's closed. The pretend service now touches its files the same way, so the check would notice (36 checks).
- **Not tested yet:** Google Drive on a quiet connection, a long film in it, its app being closed and opened for real, macOS's question before Tunnel first looks into such a folder, and OneDrive, Dropbox and iCloud Drive at all. `TUNNEL_CLOUD_REAL` runs the same test on any real folder.

### D91 · A NAS or shared folder is connected from inside Tunnel, by macOS
28 Dec 2026 · Design. The owner chose "Connect to a NAS or shared folder" for 1.6: no trip to Finder first.

- **One page for it:** the servers that show themselves on the viewer's network, by name, and a field for an address, which can be as short as "nas.local" or "nas/Films", or the way Windows writes it.
- **macOS does the connecting,** in its own windows: the name and password, whether to remember them, and which shared folder. Tunnel never sees a password, and drops one typed into an address. Then the usual window for choosing a folder opens there, and from there on it's a network drive as before (D69).
- **It looks on the network only while the page is open.** macOS asks the viewer first, the first time. If they said no, the page says where to allow it, and an address still works.
- **Offered wherever films are added:** the sidebar's button and Settings > Library now open a short menu (a folder or drive, each cloud folder on this Mac, a NAS), the welcome page has a third card and lists the cloud folders, and File > Connect to a NAS or Shared Folder… (⌘K, as in Finder).
- **Not SFTP or FTP yet:** macOS can't connect those as drives. They're for 1.7, with Tunnel doing the connecting.
- **Checked** with the pretend network drive on this Mac and a stand-in for macOS's own windows (`scripts/check-network.sh`). **Not tested yet:** a real NAS, looking on a real network, and macOS's question about it.
- **Then once, all of it that runs beside the owner:** the player's suite, subtitles, sound, damaged films, posters and previews, the cloud and web links. One check failed: on a drive another app kept busy (#15), an intro Tunnel had found before took 0.49 s to come back. Tunnel gave way to the other app's reading even for that small look. It now gives way only while it listens, and on the same busy drive it takes 0.09 s.

### D90 · Films from a web link, read by the app itself
28 Dec 2026 · Design. The owner chose "Open a web link" for 1.6: paste a link to a film's file, and it plays.

- **File > Open Web Link… (⌘U):** a small window with one field. It stays until the film plays, so a link that doesn't work is put right in its place, and asks for a name and password only when the server does.
- **macOS does the talking, not FFmpeg,** which stays built without any network. The app hands the engine a few functions to read with; from there on a link goes the way of network drives (D69): well read ahead, waiting when the server is slow, going on by itself when it's back.
- **Nothing is left on the disk.** The film is asked for a stretch at a time, up to 8 MB each, and only near where it's being watched. A connection that breaks off is picked up where it broke. If the file at the link changes meanwhile, the film stops rather than play on into another.
- **Not kept:** the link (it may hold somebody's key to the film), the name and the password. The place in the film is, by its name and size, so it carries on when it's opened again, by any link.
- **Links must be protected (https),** except on the viewer's own network. A link that leads off the web into the viewer's own network isn't followed.
- **In plain words, why a link doesn't play:** a web page, a stream, a server that can only send a file from beginning to end, a link that has run out, a password that isn't taken.
- **No Skip Intro or credits by listening,** as with films in the cloud (D88): that would bring in more than what's watched. Chapters in the file still work. The library doesn't list films from links.
- **Checked** with a pretend server on this Mac that pauses, fails, breaks off, is slow, lets links run out and changes the file (53 checks, `scripts/check-web.sh`), and with one real film from Blender's website: it opened in 2.4 s, and jumps took 3 to 5 s on a server far away. **Not tested yet:** other real servers, and a certificate that isn't valid.

### D89 · A small icon says where a film is
28 Dec 2026 · Design. From the owner's request for "a small icon on top of a film showing its source", subtle and in Tunnel's colours.

- **On posters and Continue Watching:** a small amber icon in the top left corner of films that aren't on this Mac: a drive, a drive on the network, or a cloud. A film on this Mac has none, so the icon always tells something.
- **The name is inside:** an opened poster says "Samsung T7" or "Google Drive" beside the icon, and so does the line of facts on the film's or show's page. A show whose episodes are in several places has no icon; the foot of its page names them all.
- **Not on a drive's own page,** where every poster would say the same.
- **macOS's own plain icons, no company logos,** though the owner allowed them: Google, Microsoft and Dropbox each have rules that forbid recolouring theirs, and Tunnel would look as if it belonged to them. The name in words says it.
- **Settings > Library** turns the icons off. The names stay.

### D88 · Films in the cloud, through the companies' own Mac apps
28 Dec 2026 · Design. The owner asked for films from Google Drive, OneDrive, a NAS and web links, "and you must not break anything". The first piece of 1.6.

- **Through the folder each company's app keeps on the Mac,** not through its API. No key, no account in Tunnel, no server and no cost at any number of viewers. Google's API would give all of Tunnel's viewers one shared allowance: 1 TB of downloads a day from April 2027, about 137 films of 8 GB.
- **A cloud folder is a drive of its own** in the library, known by its place on the Mac: Google Drive, OneDrive, Dropbox, Box, Proton Drive, iCloud Drive, and any other macOS keeps in the same spot. A folder of one added before 1.6 moves there by itself, and its films keep their history.
- **Tunnel never brings a film down by itself.** A film that isn't on this Mac is known by name and size only: no length, no frame for its card, no preview, no listening for intros and credits, until it's played or has come to this Mac. The viewer's own small files beside it (NFO, posters) are brought in, four at a time.
- **Played, it's read well ahead,** as on a network drive (D69), and opening it may take as long as the service needs, with Cancel. After fifteen seconds the small window says that the service is still bringing it in.
- **When the service's app is closed,** its files leave the Mac (Google Drive does this). The films stay in the library and say "Google Drive isn't open"; playing one offers to open the app, and plays the film once its files are back. A film that's playing goes on with what was read ahead, then stops, says why, and carries on.
- **Only folders the viewer added are looked into:** macOS asks the viewer before an app first does.
- **Checked** with a pretend service on this Mac (34 checks, `scripts/check-cloud.sh`), going by macOS's own note of when each file was last read. **Not tested yet:** the real Google Drive, and OneDrive, Dropbox and iCloud Drive at all; whether each can bring in part of a film or only all of it is theirs to decide.

### D87 · Tunnel 1.5 goes out
28 Dec 2026 · Release. The owner's words: "Check, then publish": one run of about half an hour on their screen, and out only if everything passed.

- **It passed:** the library's own checks, the mouse, real full screen, and smooth playback (17 of 17 kinds of film, no picture missing), then the player's whole suite on the build that went out. macOS could read the screen again without a restart.
- **Filming What's New found what the checks hadn't:** in a window, the dark behind the pause screen and the opening card stopped at the title bar and left a brighter strip along the top. The screen at a film's end had done so since 1.0. All three reach the edge now, and the checks look there.
- **And one older fault:** in a window under about 566 points wide, the control bar was wider than the window, so its ends were cut off and the timeline had no room. The two skip buttons make way now, and in the smallest windows the time left ("Ends at" says it too). The new check failed on the old bar at 480 and 520 points.
- **What's New is filmed from the real app,** also over a playing film: the tour that films the library can open a poster, start a film and pause it (`TUNNEL_DEMO_KEYS`, `scripts/make-library-pictures.sh`). Ratings and genres given to Blender Studio's films there are made up, and the page says so.
- **Not tested yet:** previews from a real network drive and what they do to battery, a library of many hundreds of films, and Reduce Motion, VoiceOver and Increased Contrast switched on for real. The website's still pictures of the library are from 1.4, before pages took their film's colour.

### D86 · Posters that come alive, colour from the artwork, and pages that flow
28 Dec 2026 · Design. The last pieces of 1.5, from the owner's list, to be "subtle and quick".

- **A poster the pointer rests on opens up** after about half a second, in its place: the film's wide picture with its silent preview, Play or Resume (a show's says which episode), Start Over, the watched tick, More Info, its facts and two lines of its story. The next one opens a little sooner. It's everywhere posters are, and on Continue Watching.
- **A click does what it did:** a poster opens its page, one of Continue Watching carries on.
- **It never gets in the way.** It stays inside the page, closes a tenth of a second after the pointer has left, and at a scroll, a key or another page; a scroll over it scrolls the page. After a scroll nothing opens until the pointer itself moves. Nothing opens in a window that isn't the one in use, or with VoiceOver on. Settings > Library turns it off.
- **Its preview waits its turn:** making one for a poster never stops the one being made for the page, and the big picture behind holds still while a poster is open.
- **The page takes its colour from the artwork,** very dark, so the picture runs into it: Home from its banner, a film's or show's page from its own. The strongest colour of the picture is found in OKLab, with the foot of the picture counting for more. Black-and-white art leaves the page as it was; yellows are calmed, as dark yellow looks like mustard. White words keep more than 14 to 1 on all of the test library's pages. **Amber stays the only bright colour,** and lists of posters and people's pages stay neutral. Increased Contrast leaves the colour out.
- **Between pages the poster flies** to its place and back home, in about 0.4 seconds; an opened poster's picture spreads into the page's. It's only a picture passing over: the page is there and answers at once, and where anything is missing the page simply opens.
- **Our own, not Apple's:** the zoom between pages that iPhones have doesn't exist on the Mac. macOS also draws a page that opens over everything around it, so each page draws the picture that arrives on it.
- **With Reduce Motion** posters only fade and nothing flies.
- **Light:** an open poster with its preview playing takes about 3.6% of one processor core.
- **Checked** in a test window in a corner (35 checks, `TUNNEL_PROBE=posters`), and picture by picture slowed down; then everything that runs beside the owner, once, with nothing failing. The library's own checks, its mouse check and smooth playback passed on the owner's screen the same day (D87). **Not tested yet:** Reduce Motion, VoiceOver and Increased Contrast switched on for real; and a library of many hundreds of films.

### D85 · A richer pause screen, and silent previews made from the films themselves
28 Dec 2026 · Design. The next two pieces of 1.5, from the owner's list, after Netflix. **It replaces D75's "no autoplay".**

- **The pause screen** (six seconds after a pause) now shows the title as its posters write it, year, genres and rating, the story and the first five of the cast with their photos. A film the library doesn't know shows its name and the time, and a small window leaves out story and cast.
- **Previews:** about twenty seconds of silent scenes behind the title, on Home's banner and on a film's or show's page. They start once the page has rested a moment, play once, and give way to the still picture. On Home the story steps aside meanwhile; title and buttons don't move.
- **Made by Tunnel, on this Mac, from the viewer's own file.** Nothing is fetched, nothing leaves the Mac. Trailers from YouTube were ruled out: not ours to play as a background, a request to Google each time, and often gone.
- **How one is made** (`PreviewMaker.swift`): up to sixty stills from the first 4% to 40% of the film; Apple's Vision says which look good and where faces are; the best from each stretch; each grown to the unbroken shot it's in, so it starts and ends where the film cuts; black bars cut off, HDR brought into standard range. Seven films took 7 to 15 seconds each and gave 5 to 11 MB.
- **Nothing is given away.** Never past the first 40%. Once a film is started, only scenes already watched play, and with fewer than two of those the picture stays still. A show uses the episode under way or the last one watched, never the next.
- **Films for adults stay still** (R, NC-17, TV-MA, India's A, any rating of 18 and up) unless switched on in Settings, and none is made for them. Without a rating from the viewer's country, America's counts, then anybody's. **A film nobody has rated does play.**
- **Light:** Apple's own player plays the small film, apart from Tunnel's engine: about 2.5% of one processor core. They're made one at a time at low priority, never while a film is open, ahead of time only on mains power, and not at all in Low Power Mode or on a hot Mac. An ejected drive gets its file back at once. At most 1 GB is kept, the longest unplayed go first, and none is made with under 5 GB free.
- **On a network drive** a film gets one only when its own page is opened.
- **Still pictures only** with Reduce Motion, VoiceOver, or macOS's switch for moving pictures off; for films under two minutes; and for Dolby Vision profile 5, which has no standard picture underneath.
- **Settings > Library** has the two switches. Turning previews off deletes them.
- **Checked** in a test window in a corner, on Blender Studio's films: 21 checks of the rules above (`TUNNEL_PROBE=previews`) and 7 of the pause screen (`TUNNEL_PROBE=pause`).
- **Then once, all of it that runs beside the owner:** the player's suite, subtitles, sound, damaged films and TV recordings, with nothing failing. The checks that need the owner's screen passed the same day (D87). **Not tested yet:** previews from a real network drive; and what they do to battery.

### D84 · The opening card, and subtitles that look the way you like
28 Dec 2026 · Design. The first two pieces of 1.5, from the owner's list; the subtitles were also asked for by a viewer ([#16](https://github.com/siddharthrath1999/Tunnel/issues/16)).

- **The opening card:** a thin amber strip grows at the top left and the film's age rating, what it's rated for, genres, year and length slide out from behind it, as on Netflix, in Tunnel's own colour and shape. It comes about a second after the picture and goes by itself after six and a half.
- **Only as a film opens or carries on,** from the library or from Finder. Never after a pause, never in the middle, and not on an episode that follows by itself. A switch in Settings > Playback turns it off.
- **"Violence, threat"** comes from TMDB, where a rating board wrote it down in English: many films have none, and then the genres stand there. The viewer's own country is asked first, then others that write such notes. Titles already matched are asked about once more.
- **Subtitles:** font, bold, size, colour, edge, a box behind them and their height on the picture, in Settings > Subtitles and from the last row of the player's Audio and Subtitles panel. A film that's playing changes at once, and the example in Settings is drawn by the engine itself, so it's what the film will show.
- **Only plain subtitles** (SRT, WebVTT). Styled ones and a disc's pictures keep their makers' look.
- **Fonts:** a short list that reads well over a film, then every other font on the Mac the engine can really draw. Some of Apple's are locked away in macOS, so they aren't offered.
- **Two faults found on the way:** a line already on screen didn't move with the height until the next line came, and opening Settings from a film also opened the library's window.
- **The library's own checks,** which need the owner's screen, passed before the release (D87).

### D83 · 1.4.3: subtitles in their place, clicks beside a panel, and tests off the owner's screen
28 Dec 2026 · Bug. The owner's report: subtitles below the picture after full screen, uneven on pause and play, and a click that closes a panel also pausing the film.

- **Subtitles, why:** the layer that holds them was moved up for the controls with a transform, and given its frame again each time the window changed size. Core Animation takes a transform into account there, so the frame cancelled the move: in full screen they sat behind the bar, and once it hid they dropped 128 points too low.
- **The fix:** the holder is placed by its position, with no transform (`VideoView.liftSubtitles`). A line moves only as far as it needs to be above the film's title over the bar (`PlayerModel.controlsTop`), so a line that isn't in the way stays put. Lines that end a few points apart share one lift, so they stand level. The glide is a spring that carries on from wherever the last one had got to.
- **The unevenness** on pause and play is most likely the same fault: the line came from below the picture to behind the bar. In a test window the glide itself was already even, picture by picture.
- **Clicks, why:** macOS closes such a panel at a press beside it and passes the press on. The picture now knows a press that closed a panel, and leaves the film as it was; a double-click too.
- **Tests that see both:** `SubtitlePlaceTest.swift` follows the line picture by picture while the window grows and shrinks, `OutsideTest.swift` clicks beside the panels. Both failed on 1.4.2's code.
- **In real full screen** the same test follows one line there and back: its letters end where they should to the point. (It measures the letters, not their picture, whose empty margin grows in steps with the size.)
- **Checks that need Tunnel in front** (keys, mouse, clicks) are opened as Finder opens an app. Started from a script, macOS sometimes kept them behind the app used last, and clicks in the sidebar then did nothing: 12 of the mouse's checks failed once for that alone, and did so again with Tunnel held behind Finder on purpose. A viewer's own click brings Tunnel in front first.
- **Unexplained:** in the smooth-playback check, the H.264 film stood still on its first try, and then played ten times without a picture missing. Nothing in playback has changed since 1.4.2.
- **The player's whole suite now runs beside whoever is using the Mac** (`scripts/check-app.sh player`, and `others`): its windows are all but invisible in the corners and never take the pointer or the keyboard. Only the library's checks, the player's first click and hovers, real full screen and `check-smooth.sh` still need the screen to themselves. The owner asked for this: earlier runs kept their screen for a quarter of an hour at a time.

### D82 · hello@tunnellabs.online
27 Dec 2026 · Project. An address for everything that isn't a bug or an idea: those stay on GitHub Issues, where others can see them.

- **How:** the owner's iCloud+ (a custom email domain, no extra cost). Mail lands in their usual inbox, and a reply goes out from hello@ by itself. Their own default sending address stays as it was.
- **At Cloudflare:** six records for mail (two MX, Apple's own line, SPF, DKIM, DMARC), put there by Apple except DMARC. The two A records are the website's. **Never turn on Cloudflare's Email Routing for this domain:** it replaces Apple's records, and mail stops.
- **On the website** the address sits between `<!--email_off-->` marks. Without them Cloudflare rewrites it in the page, and `scripts/publish-site.sh` finds a file that isn't ours.
- **Where it shows:** the footer of every page, the home page's "How do I get help?", the install guide's "Need a hand?" and the README.
- **Checked:** a mail to it arrived and a reply came back from it, within iCloud, and then with Gmail by the owner.

### D81 · Tunnel 1.4.2
27 Dec 2026 · Release. On the owner's word ("Build and publish"). Version 1.4.2, build 17.

- **What it brings:** the fix of D80, and nothing else.
- **Checked:** every self-test once. One failed, the library on a sleeping network drive: the check counted on macOS having forgotten a film it had just read. It's mended, and passed three times. Then one line changed for a display that's unplugged, and the player, the clicks, Skip Intro and Up Next, full screen and the smoothness check ran again on the very build that went out.
- **Not tested:** AV1 on an M3 or later, full screen on a second display, battery use since films are decoded in the app (one film's processor use was 8.5% beside 7.4% before), and what 1.4 left open: a real NAS or Wi-Fi, a real broadcast or shop-bought disc, Reduce Motion.
- **Known:** Dolby Vision profile 5 plays as it did in 1.4.1, and may lose pictures.
- **Confirmed by the owner** the same day: the update went in, and the film plays smoothly.

### D80 · Every picture on screen
27 Dec 2026 · Bug. A film of the owner's lagged and froze. Ten of their fourteen films lost pictures: 14 to 23 a second reached the screen where 24 should.

- **Why:** Tunnel handed H.264 and HEVC to Apple's renderer compressed (prototype 1). The renderer passes over groups of the pictures no other is built on, most of all in full screen, and counts none of them as dropped. Tunnel has handed films over this way since its first version.
- **The fix:** Tunnel has Apple's decoder unpack every H.264 and HEVC picture (`AppleDecoder.swift`, until now only for TV recordings) and hands the renderer finished ones. It's the same video chip: processor use and memory stay about the same.
- **Colours are unchanged:** compared picture by picture for ordinary films, HDR10, HLG and Dolby Vision 8.1 and 8.4. Dolby Vision profile 5 came out a little too bright, so it still goes over compressed, and may still lose pictures. So does AV1 on Macs with a decoder for it (M3 and later), which couldn't be tried here.
- **Never write Dolby's notes onto a picture by hand.** A test that did ended the owner's whole session: macOS's window server stops at a note of the wrong kind.
- **After a jump the clock waits** for the first picture from there, three seconds at most. On a busy drive it used to set off without it.
- **Full screen:** Tunnel moves the window itself. macOS's own way held the picture still for 0.4 seconds each way. If the display it came from has been unplugged, macOS's own way finds the window a place. Not tried on a second display.
- **Beside VLC:** all fourteen films play at 24 pictures a second in both, with no gap longer than 0.07 seconds in either.
- **Why no test saw it:** they asked Apple's counters and Tunnel's own, and both said all was well. `scripts/check-smooth.sh` reads numbers written in the pictures off the screen, in full screen, in seventeen kinds of film. 1.4.1 fails it. No release goes out without it (`docs/releasing.md`).
- **Tried and left out:** having macOS read a USB drive ahead. With the 2.7 seconds Tunnel already holds, nothing came late with it or without it.
- **Not explained:** a damaged test film stopped for good once in 1.4.1. It never did it again, in 1.4.1 or since.

### D79 · Tunnel 1.4.1
26 Dec 2026 · Release. On the owner's word ("Publish 1.4.1"). Version 1.4.1, build 16.

- **What it brings:** the fix of D78, and nothing else.
- **Checked on the very build that went out:** the click test (33 checks), the library, the keyboard and What's New, updating itself to a pretend new version, and the disk image against the tested build. The player and the engine are 1.4's, so the full suite wasn't run again.

### D78 · 1.4.1: pages that stay open, and a test that clicks
26 Dec 2026 · Bug. The owner updated to 1.4 and no film, show or person opened with a click.

- **Why:** 1.4's sidebar said nothing was chosen while a page was open, so that a click on the section would go back to it (D76). macOS closes the pages beside a sidebar whenever its choice changes, even to nothing: each page opened and closed in the same moment.
- **The fix:** the sidebar's choice stays on the section. A click on the section that's already chosen is noticed at the window instead, and still goes back to it.
- **Why no test saw it:** the library was checked by keyboard, by calling its model, and in pictures. All three open a page without a click. `MouseTest.swift` now clicks every kind of thing in the library with real pointer events, and looks whether what came is still there a moment later. Against 1.4 it fails 19 of its checks.
- **From now on** no release goes out without it (`docs/releasing.md`).

### D77 · Tunnel 1.4
26 Dec 2026 · Release. On the owner's word ("Publish 1.4"). Version 1.4.0, build 15.

- **What it brings:** Home and film pages with scores, story and cast (D75), the library by keyboard and one amber (D76), updates that download themselves (D73), and What's New in moving pictures (D74). The player and the engine stay as they were in 1.3.
- **It fixes a crash that came with 1.3:** a film closed the moment it opened. The full check found it; its own self-test now opens and lets go 400 drive watchers.
- **Checked:** every self-test once, and again those that failed or that the fix touched; the engine's tests; the disk image against the tested build.
- **Not tested:** MDBList with a real key, a real NAS or Wi-Fi, a real broadcast or shop-bought disc, and Reduce Motion.
- **Known:** Skip Intro comes late the first time on a drive another app keeps busy (#15).

### D76 · The library by keyboard, and one amber
26 Dec 2026 · Design. The polish pass over every screen of the app.

- **Arrow keys go through the library** the way a remote goes through a television app: an amber ring moves from card to card, Return opens or plays, Escape or ⌘[ goes back, left from the first card goes to the sidebar. ⌘F searches, ⌘1, ⌘2 and ⌘3 are Home, Films and Shows. The ring shows only once an arrow key is pressed, and a click puts it away.
- **Tunnel takes these keys at the window** (`KeyboardBrowsing.swift`): SwiftUI's own focus gets lost whenever a page opens or closes.
- **The menu bar's plain keys belong to a film.** Space, the arrows, M, W, C and others were kept by the Playback menu even with no film open, so the library never got the arrow keys. They now go to the window in front. There's an Edit menu too, without which ⌘V did nothing in a text field.
- **One colour.** Tunnel's amber is the app's accent colour (selections, switches, focus rings), unless the viewer picked one for the whole Mac. The sidebar's chosen row is only a little lighter, so Play stays the one solid amber thing on a page. Links stay blue.
- **The banner's colour under the sidebar** fades out with the picture instead of ending in a line.
- **Specials** (season 0) come after the last season, by that name, and are never what's up next unless the viewer is watching them.

### D75 · Home and film pages that tell you about the film
26 Dec 2026 · Design. Home's banner, the film and show pages and a new page for each person, after the owner's pictures of Netflix, in Tunnel's own way: no autoplay, nothing suggested, only what's in the viewer's library.

- **What a page says:** score, year, length, genre and age rating in one line; the story; director and cast with photos; the picture, sound and subtitles of the file itself; the others of its series the viewer owns. A click on a person shows their films and shows here, and searching finds people too.
- **Where it comes from:** the viewer's own NFO files, photos (`.actors`) and title artwork (`clearlogo.png`) first, then TMDB in the one question per title Tunnel already asked. Titles found by an older version are asked about once more. Photos come with everything else in the background, never when a page opens, so nobody learns what's being looked at.
- **Title artwork** is cut to its letters; black letters turn white; one that couldn't be read over a dark picture is passed over for the next, or for plain words.
- **Scores:** TMDB's shows once ten people gave one. With the viewer's own MDBList key, IMDb's leads and the others stand under the story, in plain text. The key is tried before it's kept, in a file only that user can read: the Keychain would ask for the Mac's password after every update of an app that isn't notarized. Scores are kept a week at most, as MDBList asks.
- **A file's picture and sound** are read when it joins the library. Libraries from before learn theirs in the background, one file at a time; files on network drives when their page opens.
- **Updates' switches moved** to Settings > About, beside the version: Privacy had grown taller than a small MacBook's screen.
- **Not tested:** MDBList with a real key (it needs an account; its answers were stood in for).

### D74 · What's New, in pictures
26 Dec 2026 · Design. One list (`site/whats-new/releases.json`) holds every version since 1.0: a heading, two plain sentences and a moving picture for what matters, and short lines for the rest. The website's page is made from it, and Tunnel carries it too, with small copies of its own version's pictures, so its window needs no internet.

- **Real pictures only:** Tunnel draws its own player over the open films, and really listens for the lines in "What did they say?". A TV recording is shown as it's stored and as Tunnel shows it, with a line between.
- **After an update, one line in the sidebar**, "New in 1.4", never a window by itself. It goes once it's opened or waved away, and someone new to Tunnel never sees it. The window is always in the Help menu.
- **Every release from now on** gets its stories in that list before it goes out (`docs/releasing.md`).

### D73 · What goes into 1.4: the polish release
26 Dec 2026 · Project. The owner's list and their OK to the plan. The library and the website get finished, and people can see what's new; the player and the engine stay as they are.

- **Updates that look after themselves:** Tunnel downloads one quietly and shows a line in the sidebar, "Relaunch to update"; asked once, with a switch in Settings, and never over a film.
- **What's New in pictures**, one set of stories on the website and inside Tunnel, back to 1.0.
- **Home and film pages with real information:** age rating, score, genre, a short story, the title's own artwork, director and cast, other films of the same series, and a person's films in the library.
- **Scores:** TMDB's for everyone. IMDb, Rotten Tomatoes and the rest through MDBList as an optional extra with each viewer's own free key: MDBList doesn't allow one key shared inside an app, and serving everyone costs €20 a month. IMDb's own file stays out (its terms don't clearly allow a public app), and so does OMDb.
- **A polish pass** over every screen of the app and the website.
- **The website's formats** are three quiet groups in the site's own lettering, not 17 logo tiles (changes D38: no format logos any more; Apple's logo on Download stays). Live before 1.4.

### D72 · Tunnel 1.3 is out
26 Dec 2026 · Release. On the owner's word. New films by themselves (D66), sound and subtitle choices that stay (D67), "What did they say?" (D68), network drives (D69) and hidden controls that rest (D70). **Checked:** every engine test, 33 of 33 films in both ways of feeding Apple's renderers, 600 jumps and steps in made-up TV recordings and DVDs, 10 of 10 subtitle films, the pretend network drive in both ways, sound formats, damaged films, then the player, clicks, menu, episodes, credits, library, new files and fixing a match. The release build itself, which differs only in its number, got the player and library checks and the disk-image checks. **Not tested:** a real NAS, a shared folder from another computer, or Wi-Fi; a real broadcast or shop-bought disc. The same day the owner's own copy updated itself and reopened as 1.3.

### D71 · Measured against VLC
26 Dec 2026 · Measurement. Tunnel (as it will be in 1.3) and VLC 3.0.24 side by side on the owner's M1 MacBook Air, full screen, read from outside both apps: speed off the screen, power as what the whole Mac takes. Made-up films, copies of both apps, from the Mac's own disk.

| | Tunnel | VLC |
| --- | --- | --- |
| A film opens, the app closed before | 0.46 s | 1.8 s |
| Ten seconds on or back, 1080p | 0.20 to 0.24 s | 0.17 to 0.18 s |
| Ten seconds on or back, heavy 4K | 0.7 to 1.1 s | 0.6 to 1.0 s |
| Power, 1080p | 4.1 to 5.0 W | 5.3 to 6.5 W |
| Power, 4K HDR | 5.6 W | 5.3 to 5.4 W |
| Power, a 1080i TV recording | 7.5 to 7.6 W | 6.1 to 6.2 W |

**What it says:** Tunnel opens a film about four times as fast. VLC is a touch quicker at jumps, and both land on the exact picture. In 1080p Tunnel takes a little less power, in 4K HDR about the same; in TV recordings Tunnel takes about a fifth more (issue #14, for later). **How far to trust it:** one Mac, two rounds of each speed. Only minutes in which the rest of the Mac was quiet count, by the same rule for both: macOS's own jobs and a backup added up to 5 W to either player. That leaves two to four minutes per number, and Tunnel's 4K HDR one is from just before hidden controls rested (D70). Differences of half a watt are not a result.

### D70 · Hidden controls rest
26 Dec 2026 · Product. **With the controls hidden, Tunnel draws nothing but the film.** The timeline and the clock used to be drawn ten times a second even when nobody could see them, and the subtitle layer looked for a new line at every picture in films without subtitles. Now both stand still until they're needed. Tunnel's own share of a processor core while a 1080p film plays went from about 9.5% to 4%, and in 4K HDR from 10% to 6% (M1 MacBook Air, full screen). Nothing looks different: the time is right the moment the controls come up, Skip Intro and Up Next still come by themselves, and VoiceOver still hears the time go on. **A check was wrong, not the player:** hovering over the speaker "failed" in 1.2 too whenever the Mac's own pointer rested on the Dock, because macOS then lets nothing else hover. The check now holds the pointer over the player on an idle Mac, and says so when it has to leave that part out.

### D69 · Films on network drives
26 Dec 2026 · Product. **A folder on a NAS, or one another computer shares, works like any other drive:** connect to it in Finder, then add it to the library or open a film from it. **Playing:** Tunnel reads about forty seconds ahead, so a pause in the Wi-Fi isn't a pause in the film. If the film does run dry it waits with the loading light, says after ten seconds which drive isn't answering, and goes on by itself; if the drive drops off the network, Tunnel connects to it again and carries on from the same place. On a network slower than the film it reads more before going on each time, instead of stopping every second. **Opening** a film on a drive that was asleep shows a small window saying what Tunnel waits for, and the rest of the app keeps working: nothing on a network drive is ever asked for where the windows are drawn. **In the library** a network drive is known by its address (most have no ID). Its films stay when it's away, and their page has a Connect button; macOS asks for the name and password if it needs them, and Tunnel never sees either. New films are noticed when Tunnel comes to the front and every ten minutes, because macOS doesn't say what others put on a network drive, and never while a film plays from one. **What Tunnel doesn't do:** find servers by itself, or speak SMB on its own; macOS does the connecting. **Tested with a pretend drive on this Mac** (`scripts/pretend-nas.py`) that pauses, fails, goes away and is too slow, in both ways of feeding Apple's renderers. **Not tested yet: a real NAS, a real SMB share, or real Wi-Fi.** The same NAS reached once by name and once by number counts as two drives. **Found on the way, in every version until now:** a film whose window was closed stayed in memory with its file open until Tunnel quit, because macOS's picture in picture and Tunnel's part of it held on to each other. Now it's let go of within a moment, and a check watches for it.

### D68 · What did they say?
26 Dec 2026 · Product. **W goes back ten seconds with subtitles on, for that moment only.** Once the film is past where the viewer asked, they go, after the line on screen; a second press goes back further. The viewer's own choice doesn't change: no subtitles, or only a film's foreign lines, are back as before. The subtitles are the film's full ones in the viewer's usual language, their Mac's or the one being spoken; then a file's. **A film with none is listened to:** the Mac hears those seconds and shows the words, in under a second in the check. Only where it has Apple's speech model for the language already: nothing is downloaded for this. The key and Playback > What Did They Say?; no new button, so the player stays as it is. Going elsewhere in the film or choosing subtitles ends it. In picture in picture it only goes back. **Found on the way:** Make Subtitles listened to a film's first sound track, even with another chosen; it listens to the chosen one now.

### D67 · Sound and subtitle choices stay with the film, or the show
26 Dec 2026 · Product. **A film keeps the sound and subtitles the viewer picked for it;** an episode's pick holds for the whole show. The next episode is matched by language and kind, not by where the track sits in the file: "Japanese with full English subtitles" doesn't become the commentary, or the signs and songs alone, because an episode has its tracks in another order. Where an episode lacks the track, a subtitle file beside it in that language takes its place, then the nearest kind in that language, then the film's own choice. A subtitle file added from somewhere else is still there next time. **A show's subtitles stay with the show:** turning them on for a series in Japanese used to turn them on for every film after it. Subtitles picked in a film are still the viewer's habit, as before. No switch: Settings > Subtitles and Playback say so in a line.

### D66 · New films join the library by themselves
26 Dec 2026 · Product. A film copied into one of the library's folders used to wait for "Look Through Everything Again" or for its drive to be plugged in. Now it's in the library a few seconds after it's whole. macOS says which folder changed, and Tunnel looks at just that one. **A film still being copied stays out** until it has stopped changing, so nothing half-there shows up. Moves, new details files and posters, and files thrown away are noticed the same way; a film in the Trash is marked missing (before, Tunnel followed it there). **When Tunnel opens** it compares everything once, for what changed while it was closed. One switch in Settings > Library, "Add new films automatically", on by default, covers all of this and drives being plugged in. Looking through a big folder is quicker too: each folder's names are read once, not asked about film by film.

### D65 · What goes into 1.3
26 Dec 2026 · Product. The owner's comparison with VLC, gone through again with 1.2: the formats, subtitles and controls it found missing are in; what VLC still does better is network drives, discs, sound sent untouched to an amplifier, filters, and years of odd files. **1.3 takes:** new films noticed by themselves, sound and subtitle choices remembered for each film and show, "What did they say?", films on network drives (moved up from "Later", in the place of cast pages), and the first measured comparison of speed and power with VLC.

### D64 · Tunnel 1.2 is out
26 Dec 2026 · Release. On the owner's word, given for when the checks passed. Speed and picture by picture (D60), chapters (D61), TV recordings and DVDs without the comb (D62), Fix the Match (D63), and subtitle lines that come quickly after a jump in heavy films. **Checked on screen:** 33 of 33 films in both ways of feeding Apple's renderers, 600 jumps and steps in made-up TV recordings and DVDs, 10 of 10 subtitle films, speeds, chapters, subtitles made and translated, sound formats, damaged films, then the player, clicks, menu, episodes, credits, library and fixing a match, and the live look-ups. **The checks found two faults in 1.2 before it went out:** steps in TV recordings could land one picture too far (Tunnel counted the pictures it kept instead of going by their time), and jumps there decoded up to a second more than they had to. **Three films first failed because of the check itself,** which didn't know that films stored in halves now have two pictures for every number, and looked before a step had settled. **Known, and said in the release notes:** in 3 of 400 steps the next picture showed for a moment before the right one, in films the Mac's own chip decodes. **Not tested:** a real broadcast or a shop-bought DVD. The owner's own copy then updated itself to 1.2 and reopened (26 Dec).

### D63 · Fix the Match, and no more endless asking
25 Dec 2026 · Product. **A film or show with the wrong poster and story** can be put right by the viewer: "Fix the Match…", on its page beneath where it is and in its right-click menu. A sheet looks the title up on TMDB (a year at the end helps) and shows posters, years and stories; a click chooses. The film then takes that title and year, in the player too; pictures of the viewer's own beside the file stay. **The choice is kept for good**, by the title the files give, so it holds for every episode of a show, and comes back when a folder is removed and added again. Only TMDB's number is kept, so what TMDB sent is still forgotten after six months and fetched afresh. "Use No Match" leaves a home film alone; "Match Automatically" takes a choice back. With online details switched off, the sheet says so and offers the switch. Known limit: two different films with the same title and no year in either name share one choice. **A fault found on the way, in every version so far:** without the internet, or when a service was down, the library asked again the moment it had failed, over and over while it was open; and from 1.1 on, a film matched by an older version whose name has no year was asked about endlessly too. Nothing beyond titles was sent, but it cost power and pestered TMDB. Now it asks once, then waits five minutes or until Try Again. The new check counts the questions, with a stand-in for TMDB (`TUNNEL_PROBE=match`).

### D62 · TV recordings and DVDs without the comb
25 Dec 2026 · Product. Television and many DVDs store each picture as two halves, the odd lines and the even ones, a fiftieth of a second apart. Shown together, whatever moves gets edges like a comb. **Now each half becomes a whole picture,** so movement is as smooth as it was on television: 50 or 60 pictures a second. It happens by itself, only in films marked as made of halves; there's no switch, because there's nothing to choose. **Tunnel's own work,** on the Mac's graphics chip (no code taken from other players, whose best filters are GPL): where the picture is still, the missing lines come from the halves before and after, so signs and captions stay sharp; where it moves, from the lines around them, with the finest detail of those halves. **Films sent as TV** are found out by looking: if two halves fit without a comb they're from one moment, and the film's own picture comes back untouched, also from American DVDs, which spread 24 pictures over 60 halves. **Apple's decoder** now works in the open for these films, and for captions in Picture in Picture, instead of behind the screen; it hands pictures over in the order they're stored, so Tunnel puts them in the order they're shown, going by what the film itself says about it. macOS decodes this kind of film without the Mac's video chip, so it takes more power than other films: about 7 thousandths of a second for a full HD picture on an M1, of the 40 there are. On the way to where a jump goes, it leaves out the pictures no other is built on, and starts from the last full picture before it; and while a film is paused it keeps the last few pictures, so most steps back are there at once. In a full HD recording jumps and steps take about a tenth of a second on average and nine of ten come within four tenths; on a DVD, hardly any time. **Checked** against the originals five made-up recordings were made from (`scripts/check-tv.sh`): closer to the original than showing both halves together or filling in lines, in every one, and nothing missing or doubled. Not checked: a real TV recording, as there's none here.

### D61 · Chapters on the timeline
25 Dec 2026 · Product. **On the timeline,** a thin gap where each chapter starts, as people know from YouTube, and its name with the preview picture under the pointer. Nothing new in the bar: the player stays clean. Where a film has so many that the line would look dotted, the gaps stay away and the names still show. **To move by them:** ⇧→ and ⇧← (back goes to this chapter's start first), and Playback > Chapters lists them with their times and a tick on the one playing. Names come from the file; numbered or timecode names become "Chapter 5". One chapter counts as none. Skip Intro and the credits still read the same chapters.

### D60 · Speed, and picture by picture
25 Dec 2026 · Product. **Speed:** 0.5, 0.75, 1, 1.25, 1.5 and 2 times, in a small panel from one new icon in the bar, which shows the speed when it isn't normal. A small window leaves the icon out before the timeline gets short. Every film starts at normal speed; the next episode keeps the last one's. Up Next's countdown, Skip Credits and "Ends at" go by it, and so does Now Playing. **Frame steps** are keys and menu items, with no buttons: the player stays clean, and the controls don't come up over the picture being looked at. They're exact in both directions, in all 33 test films, over full pictures too, with a held key as well. How: while the clock stands still, Apple's renderer decodes only a picture or two ahead, so a step forward moves the clock and then reads on from there, and pictures Tunnel decodes itself are handed over again; a step back reads the times of the pictures before it first. **Faults found on the way:** after a jump, Apple's decoder could build new pictures on old ones in films whose full pictures don't clear it (many broadcasts and discs), so it's now reset at each jump; and a jump right after a change of speed could leave the film paused, because Apple's clock was asked whether it ran. **The checks** no longer need the front: the picture tests run in windows that are all but see-through and don't take the focus, over another app's full screen too.

### D59 · Tunnel 1.1.1 is out
25 Dec 2026 · Release. On the owner's word. The subtitles of D58 were the first piece of 1.2; they went out by themselves because subtitle files not showing in the player window was a fault people had now, and shouldn't wait for speed and chapters. **The full check, on the very build that went out but for one fix:** 33 of 33 formats and 10 of 10 subtitle films by what's on screen, the player, clicks, loading, episodes, credits, menu, jumps to a subtitle, subtitles made and translated, matching, sound formats and damaged films. **It found one more fault,** rare and in every version so far: a folder added through a shortcut on the same disk was kept by the shortcut's path and its films by their real one, so removing the folder left its films in the library, and deleted files were never noticed; a shortcut to the folder itself brought nothing in. Folders are now kept by their real path, and the self-test covers it. After that fix the library's checks, the player, the clicks, the menu and the subtitle films ran again, on the app from the disk image. The checks ran from the Mac's own disk: the external drive was too busy for the ones that time a jump. Every earlier download on GitHub still matched the build kept here (Beta 5's isn't kept). Not checked: subtitles from real discs, and AV1 on an M3 or newer.

### D58 · Subtitles from Blu-rays, DVDs and TV, and subtitle files that really show
25 Dec 2026 · Product. The first piece of 1.2. **Subtitles kept as pictures are drawn:** Blu-ray's (PGS), DVD's (VobSub), TV broadcasts' (DVB) and DivX's (XSUB), from the film itself or from a file beside it (.sup, or .idx with its .sub, one row for each language in it). FFmpeg decodes them, still LGPL-only; placing them is Tunnel's own work: each line goes where it sat on the disc's picture, a line in black bars that were cut off the film moves up into the picture, and DVD's stretched pixels come out right. They keep the size and colours they were made in, so when a language comes as text too, Tunnel picks the text. They can't be translated, having no words to read. MP4's own text subtitles and WebVTT inside MKV, listed before but never drawn, show too. **Two faults found on the way, in every version until now:** subtitle files (beside a film, added, made or translated by Tunnel) were never drawn in the player window, only in Picture in Picture; and after a jump, the line already on screen there didn't show in a paused film until it played on, and could be missing for a moment in Picture in Picture. **Why nobody noticed:** the self-tests asked the engine whether a line was showing, never the screen. The new check (`scripts/check-disc-subtitles.sh`) looks at what is on screen. A DVD's .vob file doesn't hold its subtitles' colours (the disc keeps them elsewhere), so there Tunnel draws white letters with a dark outline, told apart by their shape. Only made-up films were tested: none of the owner's films has disc subtitles.

### D57 · Tunnel 1.1 is out
25 Dec 2026 · Release. Published on the owner's word. Before it: every published download, from Beta 1 to 1.0.1, matched the build kept here byte for byte, the update list was untouched, and only the owner's account can write to the project. After last night's full checks only the version number changed, so the disk image got a smoke test. One check, the volume level opening under the pointer, couldn't be repeated on it because the Mac was in use; it passed on the same controls the night before. The update-signing key stays the same.

### D56 · 1.1: the formats still missing, and Skip Credits for films
25 Dec 2026 · Product. **Pictures Apple can't decode are decoded by Tunnel's engine:** VP9 and VP8 (WebM), AV1 on Macs whose chip can't (M1 and M2, with VideoLAN's dav1d, BSD licence), MPEG-1 and MPEG-2, Xvid and DivX, Windows Media and VC-1, ProRes, Motion JPEG and Flash's. The finished pictures go to Apple's renderer like any others, so jumps, captions, previews and Picture in Picture work the same. H.264 and HEVC stay with Apple's hardware. FFmpeg stays LGPL-only. .wmv, .asf, .mpg, .divx, .flv and .f4v files join the library; .vob files open, but stay out of the library, because a DVD cuts one film into several files along with its menus. Blu-ray's and DVD's uncompressed sound (LPCM) and Windows Media sound play too. **Skip Credits, for films and last episodes:** films rarely name their credits, so Tunnel looks at the film's own last pictures, in the background and only on the Mac, for where writing takes over to the end, and for a scene that comes after. The button sits in the same corner as Skip Intro, for 12 seconds and then only with the controls. If a scene is still to come it says so and goes there instead; a TMDB keyword warns of one Tunnel couldn't find. Skipping the credits ends the film and ticks it as watched, and so does closing it during them. The start may come out late but shouldn't come out early, so no film loses its last moments: in four open films, 0 to 3 seconds late, and 40 in "Tears of Steel", whose credits start as single names over pictures; its last scene was found. Ten seconds of credits or fewer count as none. **Licences:** every build now carries the licence of each library inside it; up to 1.0.1 only Sparkle's went along. **Not in 1.1:** TV recordings aren't deinterlaced yet (1.2), and .ogv, .ogm and .rm files don't play. (10-bit H.264, common in anime, does: Apple's decoder takes it, checked on an M1.) **Not tested:** AV1 on an M3 or newer, credits in alphabets other than Latin, and TMDB's keywords against the live service.

### D55 · The website lives at tunnellabs.online, on Cloudflare; everything else stays on GitHub
24 Dec 2026 · Project. The owner's domain and the owner's choice of host, on the free plan. **Cloudflare** serves the website as plain files (project `tunnel-site`, no code runs there): requests for files are free and unlimited, and don't touch the daily limit the account's other projects share. `www` leads to the bare address, and http to https. **GitHub** keeps the code, the bug list, the downloads and the list of versions the app reads: `SUFeedURL` stays at the old address, so updates never depend on the domain being renewed. The old pages at siddharthrath1999.github.io/Tunnel still publish themselves, and send people to the same place at the new address. Never give GitHub Pages a custom domain: that would move the list. **No tracking:** Cloudflare adds a visitor-measuring script to new sites by itself, for real browsers only, so a plain download of the page doesn't show it. It's turned off (Speed > Real user monitoring), and `scripts/publish-site.sh` now asks for pages as Safari does, so it would notice if the script came back. **Publishing** is by hand with that script, not from GitHub: Cloudflare's GitHub app asks for write access to the code and the repository's settings, more than a website needs. **Videos:** Cloudflare can't send a file in parts, which some versions of Safari may insist on, so the page then fetches the whole film and plays that. Checked: every file at both addresses byte for byte, every film on the home page in Safari's and Chrome's engines, old links, the download, and the list of versions unchanged and not redirected. Not checked: older iPhones and versions of Safari. The domain is registered at BigRock until 23 December 2027. The app's own links to the website change with 1.1; until then the old address forwards.

### D54 · Tunnel 1.0.1 is out
24 Dec 2026 · Project. The owner's go-ahead. v1.0.1, build 10, offered through the website's list of versions to every copy from Beta 6 on. It brings D53 and folders added through a shortcut to another drive. Checked on the build in the disk image: 20 of 20 films in `testdata/formats` by the picture on screen, player 48, library 35, clicks 21. The other self-tests (`scripts/check-app.sh`) and every engine test passed on the builds just before it, which differ only in the folder fix and in test code. The live download is byte for byte the tested file, and its signature holds with Tunnel's public key. Not checked: real TV recordings and Blu-ray rips (only made-up films), and the messages for a damaged picture and for .wmv and .mpg files. Then the owner's own copy updated itself to 1.0.1 and reopened, and the owner saw the volume level open under the pointer, which the self-tests couldn't check that night.

### D53 · 1.0.1: pictures in TS, M2TS and AVI, and no more black pictures without a word
24 Dec 2026 · Product. The owner compared Tunnel with VLC, and one finding was true and serious: some films played their sound over a black picture, and Tunnel said nothing. **What was wrong:** H.264 and HEVC in TS and M2TS files, and H.264 in AVI, are stored in a form Apple's decoder doesn't take, and Tunnel passed them on as they were. The engine now turns them into Apple's form as it reads: it finds the picture's setup in the stream (and follows it when it changes midway, as in TV recordings), joins pictures stored as two halves, gives AVI's pictures the times the file leaves out, starts the clock at zero, and lands every jump on a full picture. **What can't play yet** (VP9 and VP8, AV1 on Macs without a decoder for it, MPEG-2, Xvid and DivX, ProRes and others) now says so over the player, for as long as the film plays, while the sound carries on. **Why nobody noticed:** the self-tests checked that pictures were handed over, never that they were shown. Now the test films carry their own number in the picture, and the test reads what's on screen: at the start, after jumps, while paused, at the end and in the previews. The full run before the release found one more: a folder added through a shortcut leading to another drive gave an empty library; fixed too. The website, README and roadmap no longer say "plays almost anything", WebM, ProRes or a two-hour run. The order after this: 1.1 brings the missing pictures and Skip Credits for films, 1.2 picture subtitles, speed, frame step and chapters.

### D52 · Tunnel 1.0 is out
18 Dec 2026 · Project. The owner's go-ahead, after the full check (D49, [the record](Check%20for%201.0.md)). v1.0.0, build 9, Tunnel's first full release: no longer a pre-release, offered through the website's list of versions to every copy from Beta 6 on, and the download everywhere else. Since Beta 8: Chinese and Japanese in Latin-styled signs drawn (#3), plain words when a film can't open, the library safe from odd files named like films, Reduce Motion and a missing VoiceOver name. The whole self-test suite (now with odd files and damaged films) and every engine test passed on the very build in the disk image. The long run was stopped after 30 clean minutes, at the owner's word, as enough. Still not notarized (D31). The roadmap now says plainly what 1.0 has and what 1.x will bring. Then the owner's own copy found 1.0 from Check for Updates, installed it and reopened as 1.0: the update path works for the first full release too. That stands in for the planned click-through from a test copy of Beta 8, which had waited on a locked screen: Sparkle installs only the file the list's signature covers, and that file holds the very build that was tested.

### D51 · Beta 8 is out: the polish, and the first fixes of the 1.0 check
17 Dec 2026 · Project. v0.1.0-beta.8, a pre-release offered through the website's list of versions to copies of Beta 6 and 7 (D46), as the owner chose (D49). It brings D50 (Start Over everywhere, watched ticks, the next episode on Home, progress, time left and end times) and the first of the check's fixes: an engine error or a damaged file can no longer close Tunnel, the hardened runtime, pictures only from the services' own servers, the line already on screen after a jump (#4), and warm tints that hold in a window that isn't in front. The full self-test suite and every engine test passed on its build; the release build was smoke-tested, its disk image is byte for byte the tested build, and the list's signature was checked against the published file with Tunnel's public key (a file with one bit changed is refused). Then the released Beta 7 found Beta 8 in the live list, downloaded it, accepted its signature and installed it, byte for byte, hardened runtime included.

### D50 · Start Over everywhere, watched ticks and the next episode waiting on Home
17 Dec 2026 · Product. The owner's choice for Beta 8's polish. **Start Over** sits beside every Resume: the top of Home, a film's page, a show's page, the right-click menus and the player's "Carrying on from…" note, one name for what was "Play from the Start", "Play from the start", "Start over" and "Start from the Beginning". **Watched**: once the viewer reaches the credits (5% or two minutes from the end, whichever is more) and at least nine tenths through, so a short clip isn't ticked at once. A watched film or episode gets a Lamp tick on its picture; menus have Mark as Watched and Mark as Unwatched (Mark All… for a show), and a film's page has a tick button. Unwatched starts afresh, so its place is forgotten too. Ticks are kept like places, by file name and size, up to 20,000. **The next episode** a show offers: the one under way, else the one after the last finished, else the first not watched. Once an episode is finished and nothing of the show is under way, the next one waits in Continue Watching as "Next: S1 · E2 …" (and leads Home as "Up next") until the viewer finishes another or removes it. **Cues**: every poster and episode shows its progress, cards and pages say how much is left, and the player shows when the film ends ("Ends at 10:42 pm", in the Mac's own clock style).

### D49 · The road to 1.0: one polish update, then a full check
17 Dec 2026 · Project. The owner's choices. Beta 8 brings D50 and goes out through Check for Updates, so the owner uses it while the check runs. Then no new features until 1.0. The check covers a viewer's whole path (download, install, first open, library, every control, settings, update), unusual and damaged files, security and privacy (every internet request, everything read from files and the web, tampered updates, the libraries' known flaws), long runs (two-hour sync, all-night playback, sleep, screens and headphones changing), accessibility (VoiceOver, keyboard only, Reduce Motion) and the open issues. Fixed before 1.0: anything a viewer would hit (crashes, freezes, lost places or settings, security or privacy leaks, wrong picture or sound, anything noticeable in normal use); smaller finds go to GitHub Issues for 1.x. The roadmap's unbuilt 1.0 features move to 1.x. 1.0 ships without Apple's notarization, like the betas (D31 stands; revisit when donations start).

### D48 · Beta 7 is out: the first update to arrive inside Tunnel
17 Dec 2026 · Project. v0.1.0-beta.7 is a pre-release like the others, offered to copies of Beta 6 through the website's list of versions (D46). Small inside: steadier self-checks (#12) and the player taking each pointer move's own position. Checked the way a viewer meets it: the released Beta 6 found Beta 7 in the live list, downloaded it from GitHub, accepted its signature and installed it, byte for byte. Then the owner's own Beta 6 did the same from Check for Updates and reopened as Beta 7: the whole update path works, reopening included.

### D47 · Beta 6 is out: Tunnel updates itself
17 Dec 2026 · Project. v0.1.0-beta.6 is a pre-release like Betas 1–5, with the disk image, the LGPL libraries' exact source and their checksums. It brings D46 (in-app updates with Sparkle) and is the first entry in the website's list of versions, so it's the last version anyone installs by hand. Also: the Audio and Subtitles panel scrolls and works by keyboard, the installer window fits Retina screens, and the drive-away page names the film.

### D46 · Tunnel updates itself, with Sparkle, and asks once before checking
17 Dec 2026 · Project. The owner's choice. Tunnel > Check for Updates… (and Settings > Privacy > Updates) finds, downloads and installs a new version through Sparkle 2.11.0, the free open-source updater most Mac apps use (MIT licence). On its second launch Tunnel asks once whether to check by itself, about once a day; nothing goes out before that unless the viewer asks, and no system profile is sent. The list of versions is `appcast.xml` on Tunnel's website, and every update is signed with Tunnel's own Ed25519 key (kept in the owner's Keys and Secrets, never in the repository), so only genuine updates install. Beta 6 is the first version that can update itself: everyone installs Beta 6 by hand once. Turned down: a checker that only opens the download page (not real in-app updates).

### D45 · Beta 5 is out: a new look, and posters that find your films
17 Dec 2026 · Project. v0.1.0-beta.5 is a pre-release like Betas 1–4, with the disk image, the LGPL libraries' exact source and their checksums. It brings D43 (posters and details for real-world file names, with TVmaze and AniList as backups) and D44 (the new library look and a sidebar that never gets cut off). The website's library pictures were captured again from the Beta 5 build, so they show the new look.

### D44 · The library's new look: Liquid Glass, gentle depth and motion
17 Dec 2026 · Design. The owner found the library window dated, with no depth or motion, and its sidebar cut off when resized. The sidebar and toolbar become Liquid Glass. Film backdrops sit behind the glass and soften as you scroll. A poster zooms gently into its page, cards lift slightly on hover, and pictures fade in as they load. Layouts resize with the window, and the text uses Apple's styles. Calm and quick like Apple's own apps, and off when the Mac's Reduce Motion is on. Built straight in the app and shown with screenshots and a short video, with no mock-ups first. Builds on D7 and D25.

### D43 · Posters and details: match real file names, with AniList and TVmaze as backups
17 Dec 2026 · Product. Nothing showed for the owner: Tunnel accepted only an exact title match and remembered every miss for a month. Titles are now read from real file and folder names (shows with a year, anime episodes, extra words, tidy folders holding untidy files) and matched more closely. Tunnel says how many it found, with Try Again. AniList (anime) and TVmaze (shows) fill in when TMDB has nothing, and neither needs a key. Artwork made from the film's own frames covers anything still unmatched. D30's privacy rules stay: off until switched on, and only a title and a year go out. Using only fully open sources (Wikidata) was turned down: far fewer posters and stories.

### D42 · Tunnel's records live in the project, not in Notion
17 Dec 2026 · Project. Keeping Notion current cost too much time and usage for a one-person project. Decisions, roadmap and changelog are plain notes in `notes/`, read in Obsidian or on GitHub, and updated in the same change as the work. Bugs and tasks go to GitHub Issues, where viewers already report problems. The owner's own tasks stay in `notes/private/`, kept off GitHub. Notion HQ is frozen as an archive. Completes D13 and D16. (On the owner's word, HQ was brought up to date once, with 1.3, on 26 Dec 2026; these notes stay the living record.)

### D41 · Beta 4 is out: your library, your way
16 Dec 2026 · Project. v0.1.0-beta.4 is a pre-release like Betas 1–3, with the disk image, the LGPL libraries' exact source and their checksums. It brings D40: drives and folders that can be removed or changed, a smoother library, and Settings with real options.

### D40 · Viewers manage their own library, and Settings holds real options
16 Dec 2026 · Product. Removing a folder or drive (right-click in the sidebar, or Settings > Library) takes its films out of Tunnel after a question. The files are never touched, and where the viewer stopped is kept, so adding it again brings everything back. This narrows D19: nothing is removed that the viewer didn't ask to remove. A single film or show can be hidden and put back. Settings has five tabs (Playback, Subtitles, Library, Privacy, About), and every choice reaches a playing film at once.

### D39 · Every picture of Tunnel on the website is the app's own, with no format tags on the films
15 Dec 2026 · Design. The website never draws Tunnel in web code. Player pictures are clips the app draws itself over the open films, and library pictures are screenshots of the real window. The format tags over the films were removed: they looked unclean. Nothing moves with the scroll or blurs a playing film, and the site is tested in Safari's engine too.

### D38 · The website shows Apple's logo and the formats' own logos
15 Dec 2026 · Design. The owner's choice, made knowing Apple's rules and that the Dolby, DTS and Ultra HD logos are licensed marks. The app keeps plain format names. The website's footer and LEGAL.md name each mark's owner, and a logo comes down if its owner asks. Replaces D37's drawn Mac.

### D37 · The website shows real open films and says "video player" at a glance
15 Dec 2026 · Design. Short silent clips of Blender Studio's open films (Creative Commons Attribution, credited) replace made-up art and studio trailers. The first screen says "Free video player for Mac" and shows the player playing.

### D36 · Beta 3 is out: subtitles in your language, made and translated on the Mac
14 Dec 2026 · Project. Make Subtitles in [your language] translates a film's own subtitles on the Mac, or listens to the film and translates what it hears.

### D35 · Subtitles come from the Mac, with no subtitle websites
14 Dec 2026 · Product. Chosen after OpenSubtitles' API became paid. One button makes subtitles in the viewer's language: it translates the film's own, or listens and translates. No account, key or daily limit, and nothing leaves the Mac. Replaces D21, keeping its rule that every track says where it came from.

### D34 · Beta 2 is out: subtitle files, Sync to the Speech, and subtitles made on the Mac
14 Dec 2026 · Project.

### D33 · Pictures of Tunnel use a made-up demo library
14 Dec 2026 · Design. Eight made-up films and a show with drawn posters, so the website, README and records show no one else's films.

### D32 · Beta 1 is public: GitHub, the website and the release
14 Dec 2026 · Project. The repository is public, with nothing personal or secret in it. The website runs on GitHub Pages. v0.1.0-beta.1 ships with the LGPL libraries' source. Private security reports are on.

### D31 · Betas ship without Apple's notarization, with an install guide
14 Dec 2026 · Project. Tunnel doesn't pay Apple's $99-a-year developer fee for now, so macOS asks once before opening it; the install guide explains Open Anyway. Worth revisiting if donations start.

### D30 · Posters and details: your own files first, then TMDB only when you switch it on
14 Dec 2026 · Privacy.
- The viewer's own NFO files and artwork always win.
- TMDB fills only what's missing, and only once switched on.
- Only a title and a year are sent.
- TMDB's terms are kept: non-commercial use, its logo and notice shown, nothing kept longer than six months.
- Tunnel's key is copied into the app when it's built, never into the repository.

Refined by D43.

### D29 · The logo is A · One line in
13 Dec 2026 · Design. One hand-drawn pen line draws three arches, a tunnel getting deeper, ending at a warm light. It draws itself when Tunnel opens and breathes while something loads.

### D28 · Pages speak to future viewers first
13 Dec 2026 · Project. Short, natural words with pictures and motion; technical detail sits one click deeper.

### D27 · The logo is hand-drawn and warm, and it moves
13 Dec 2026 · Design.

### D26 · The player is Glass Bar: one floating bar of Liquid Glass, and nothing at the top
13 Dec 2026 · Design. The title sits above the bar, and the window buttons fade in with the controls. A click on the picture pauses; a click on the controls never does.

### D25 · The look: dark, cinematic and Mac-native, with a clean, effortless player
12 Dec 2026 · Design. Dark like a cinema, the Mac's own typefaces, colour from the films plus one warm accent (Lamp). Skip Intro and Up Next always sit in the same bottom-right spot.

### D24 · No telemetry; crash reports stay on the Mac unless you send them
12 Dec 2026 · Privacy.

### D23 · Donations through GitHub Sponsors plus Buy Me a Coffee; never nag
12 Dec 2026 · Project.

### D22 · Licence hygiene: LGPL-only FFmpeg, no GPL code, plain format names in the app
12 Dec 2026 · Project.

### D21 · Subtitles as one workflow, with each viewer's own OpenSubtitles login
12 Dec 2026 · Product. Superseded by D35: OpenSubtitles became paid.

### D20 · Skip Intro in layers; Up Next starts at the credits
12 Dec 2026 · Product. Chapter names first, then community databases, then Tunnel's own listening. Dismissing Up Next plays to the very end, so scenes after the credits are never cut.

### D19 · The library never deletes anything on its own
12 Dec 2026 · Product. Drives are remembered by identity, and everything stays when a drive is unplugged. Narrowed by D40.

### D18 · Prove playback first: prototypes before screens
12 Dec 2026 · Engine.

### D17 · Apple's video pipeline shows the frames; the Rust engine reads files and feeds it
12 Dec 2026 · Engine. The only public route to native Dolby Vision and picture in picture, and the most power-efficient.

### D16 · Bugs and tasks move to GitHub Issues once the repository is public
11 Dec 2026 · Project. Done with D42.

### D15 · The repository goes public at the first working prototype
11 Dec 2026 · Project.

### D14 · macOS 26 and later
11 Dec 2026 · Platform. Every Apple silicon Mac can run it, and Liquid Glass and on-device AI need no fallbacks.

### D13 · Specs live in the repository, never copied elsewhere
11 Dec 2026 · Project.

### D12 · Claude decides the design package: real value, no bloat
11 Dec 2026 · Design.

### D11 · Free for everyone, with optional coffee-style donations; no paid tiers, no ads
11 Dec 2026 · Project.

### D10 · Mac first; iPad, iPhone, Apple TV and Vision Pro later; no Windows or Linux
11 Dec 2026 · Platform.

### D9 · Four promises: modern design, files that play right, painless subtitles, a real library
11 Dec 2026 · Product. Every release should make at least one of them better.

### D8 · First signature features: Skip Intro and Up Next, and subtitle superpowers
11 Dec 2026 · Product.

### D7 · Look and feel: cinematic and native, like Apple's TV app
11 Dec 2026 · Design. Artwork first, dark by default, Liquid Glass controls floating over the picture.

### D6 · Day one: files on the Mac and external drives; network shares and media servers later
11 Dec 2026 · Product.

### D5 · MPL-2.0 licence and a free download
11 Dec 2026 · Project.

### D4 · Our own playback engine in Rust, on FFmpeg and the Mac's media hardware
11 Dec 2026 · Engine.

### D3 · For movie collectors, everyday viewers, and anime and subtitle fans
11 Dec 2026 · Product.

### D2 · First version: a great player plus your own library
11 Dec 2026 · Product.

### D1 · A native Mac video player for Apple silicon (M1 and later)
11 Dec 2026 · Product.
