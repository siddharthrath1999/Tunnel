# The full check after 1.11

One thorough look at everything: does it work, look and feel right, run fast and stay safe (D118, D131). The [check for 1.0](Check%20for%201.0.md) is the one before it. What was found is fixed in 1.11.1, except where 1.11 is named.

## Does it work?

- [x] **A damaged library file.** The one real gap: if the file with the library in it couldn't be read (a disk fault, a clean-up tool), Tunnel opened empty and said nothing, and there was no copy. Now Tunnel keeps a spare copy, made once a day and only from a library that's whole. If the library is ever damaged, the copy takes its place, new films are looked for again, and a message says what happened and from which day the copy is. Without a copy it starts a new one and says what to do. What a viewer has removed or had forgotten goes from the copy too (`TUNNEL_PROBE=spare`).
- [x] **The arrow keys** reached "Change Artwork…" at the foot of a film's page without the page always following. It does now.
- [x] **Crash reports on this Mac:** all of Tunnel's came from its own test copies, none from the installed app.
- [x] The whole self-test suite on 1.11, on the build that went out or the same code one build earlier.
- [x] The whole suite again, with this check's fixes, on the build that went out as 1.11.1. One check failed, of a preview on a film's page: it looked a moment before the preview was on the page. Shown to be the check's own fault, and mended.

## Does it look right?

- [x] Every page in four window sizes, with awkward pictures and names, and the newest pages (versions, extras, film series, artwork) looked at one by one.
- [x] "Fix the Match…" and "Change Artwork…" were macOS's bright blue, the only blue in the app. They're quiet grey words now, white under the pointer.
- [x] **VoiceOver:** everything that can be pressed, on every page of the library, in Settings, in the player's panels and on the page for a TV, has a name to say. The self-tests look for it from now on.

## Is it fast?

Measured on a MacBook Air with an M1, with a made-up library on its own disk.

| | 600 films and episodes | 4,800 |
| --- | --- | --- |
| Adding them all | 1.6 s | 13 s (19 s before) |
| Longest freeze while going through the library | 0.12 s | 0.13 s |
| Play while every folder is looked through again | at once | at once |

- [x] **Very big libraries** were added more slowly than they should be: each new film was compared with every other one. Fixed.
- [x] **Smooth playback** on 1.11, in full screen: not one picture missing in 17 kinds of film, 4K HDR among them. A jump lands in 0.1 to 0.2 seconds.
- [x] **Resting:** open for four hours without a film, the installed Tunnel 1.10 used no measurable processor time and about 25 MB.

## Is it safe?

- [x] **Broken films:** the engine was fed about fifty thousand, in every format, for five minutes with macOS's guard around its memory. None crashed it (`scripts/shake-engine.sh`). Packets of a stream that turns up in the middle of a file are left out now (in 1.11).
- [x] **Updates** are checked before they're unpacked, and Sparkle has its fix of 30 December 2026 (in 1.11).
- [x] **The little server a TV fetches a film from** listens only while it's needed, hands out one film at an address nobody can guess, and lets nobody write.
- [x] **Passwords** go only to the server they belong to, and never over an open line unasked. Links that lead elsewhere take no sign-in along.
- [x] **What Tunnel is built from:** FFmpeg 9.1, libass 0.17.5, FreeType 2.15.0, HarfBuzz 15.2.0 and FriBidi 1.0.18 were the newest there were on 31 December.
- [x] **Files beside a film** (NFO and subtitle files) are only read up to a sensible size (in 1.11).

## Not tried

A real TV for AirPlay, real surround speakers and headphones, a real NAS, Box, Proton Drive, and VoiceOver by ear.
