name: Tunnel or VLC?
title: Tunnel or VLC?
search: Tunnel or VLC on a Mac? An honest comparison
lede: VLC opens nearly anything, on nearly any computer. Tunnel makes a library of the films you own, on a newer Mac.
also: vlc videolan alternative replace versus vs compare apple silicon
about: Tunnel and VLC for Mac compared by Tunnel’s makers: what VLC does better, what Tunnel does better, measured speed and power, with sources and a date.
whose: VLC is a trademark of VideoLAN.
---
pick:
# Pick VLC if
- your Mac is older, or has an Intel chip, or it’s a PC
- you play discs, live streams or a webcam
- you convert films, or send them to a Chromecast
# Pick Tunnel if
- your Mac has Apple silicon, and macOS 26 or later
- you own films and shows, and want to see them as posters
- you want intros skipped and subtitles made for you

> We make Tunnel. Checked on 31 December 2026: VLC 3.0.24 and Tunnel 1.11.1. “Not listed” means we didn’t find it on VLC’s own pages. It may still be possible.

## Side by side

| | VLC | Tunnel |
| Price | Free | Free |
| Open source | Yes (GPL) | Yes (MPL 2.0) |
| Runs on | Mac OS X 10.7.5 or later, Intel and Apple silicon. Windows, Linux, iPhone, Apple TV, Android | macOS 26 or later, on Apple silicon |
| Opens | Files, discs, webcams, devices and streams | [Files of every usual kind](../../help/formats/) |
| Library with posters and stories | Not listed | Yes |
| Dolby Vision | Not listed | Profiles 5 and 8, and 7 in one track |
| Skip Intro, Skip Credits | Not listed | Yes |
| Subtitles from the internet | Yes, from OpenSubtitles | No |
| Subtitles made or translated on your Mac | Not listed | Yes |
| To a TV | Chromecast | AirPlay. It’s new, and we haven’t tried a real TV yet |
| Converts films | Yes | No |
| Languages | Dozens | English |
| Opening it the first time | Like any app | macOS asks you once, because [Tunnel isn’t notarized](../../install/) |

## What VLC does better

- **It runs almost everywhere.** An Intel Mac from years ago, a PC, a phone.
- **It opens more.** Discs, live streams, a webcam. Tunnel plays files.
- **It has proved itself.** VLC has been around for more than twenty years. Tunnel came out in December 2026.
- **It speaks your language.** Tunnel’s own buttons are in English only.
- **It finds subtitles online.** Tunnel makes them on your Mac, which takes a few minutes and isn’t always as good.

## What Tunnel does better

film: home/library | Tunnel’s Films page, a wall of posters: one after another opens under the pointer, with its story and a Play button | Sprite Fright is an open film by [Blender Studio](https://studio.blender.org). The others are made up, with art made for them.

- **Your films, on one shelf.** With posters, stories and cast, from drives, the cloud and a NAS. [How the library works](../../help/home/)
- **The comforts of streaming.** Skip Intro, Skip Credits, the next episode, and who’s who when you pause.
- **Subtitles that aren’t there yet.** Written by listening, translated, or put back in step with the voices. All on your Mac. [How it works](../../help/make-subtitles/)
- **Clear voices, quiet nights.** [One switch each](../../help/sound/), and nothing to set up.
- **Dolby Vision** as Dolby Vision, through Apple’s own video system.

## Measured on one Mac

We ran both on a MacBook Air with M1, in full screen, on 26 December 2026: VLC 3.0.24, and Tunnel 1.3 as it was then.

| | VLC | Tunnel |
| A film opens, from a closed app | 1.8 s | 0.46 s |
| Ten seconds on or back, 1080p | 0.17 to 0.18 s | 0.20 to 0.24 s |
| Ten seconds on or back, heavy 4K | 0.6 to 1.0 s | 0.7 to 1.1 s |
| Power, 1080p | 5.3 to 6.5 W | 4.1 to 5.0 W |
| Power, 4K HDR | 5.3 to 5.4 W | 5.6 W |
| Power, an old TV recording (1080i) | 6.1 to 6.2 W | 7.5 to 7.6 W |

Tunnel opens a film about four times as fast. VLC jumps a touch quicker, and takes less for TV recordings. Power is what the whole Mac took. It’s one Mac and a few rounds, so half a watt means nothing. [The script we used is public.](https://github.com/siddharthrath1999/Tunnel/blob/main/scripts/compare-vlc.py)

## Where this comes from

- VLC: [its home page](https://www.videolan.org/vlc/), [features](https://www.videolan.org/vlc/features.html), [download page for Mac](https://www.videolan.org/vlc/download-macosx.html), and the notes for [3.0.0](https://www.videolan.org/vlc/releases/3.0.0.html) (Chromecast) and [3.0.24](https://www.videolan.org/vlc/releases/3.0.24.html). The subtitles search and the languages are in the app itself.
- Tunnel: [Help](../../help/), and [our notes on the measurement](https://github.com/siddharthrath1999/Tunnel/blob/main/notes/Decisions.md).

= Questions

? Can I have both?
Yes, and it’s a good idea. They don’t get in each other’s way. Watch your films in Tunnel, and keep VLC for a disc or a stream.

? Is Tunnel made from VLC?
No. Tunnel has an engine of its own. Both use FFmpeg, a free toolbox for reading film files, as many players do.

? Will Tunnel come to Windows or Intel Macs?
There are no plans for it. Tunnel leans on what Apple silicon and the newest macOS can do.
