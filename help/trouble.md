name: Something’s wrong
group: Good to know
title: Something’s wrong
search: Fix problems with Tunnel on a Mac: films that won’t open, stutter, or play without sound
line: Find what fits, and try what it says.
lede: Find what fits, and try what it says. If that doesn’t help, we’d like to hear from you.
also: earbuds bluetooth bug crash freeze frozen lag laggy stutter stuttering choppy judder buffering slow black screen 4k no sound silent error contact support email damaged broken hang
about: Help when a film won’t open, stops, stutters or has no sound in Tunnel for Mac, when the library is empty, or when macOS won’t open Tunnel.
---
## Opening Tunnel

? macOS says it can’t check Tunnel, or that it’s damaged.
Nothing is wrong with it. It’s a question macOS asks about free apps that Apple hasn’t been paid to vouch for. [The install guide](../../install/) shows where to click.

? Tunnel doesn’t open at all.
It needs a Mac with Apple silicon and macOS 26 or later. Look under [[Apple menu › About This Mac]].

## Opening a film

? Tunnel isn’t allowed to read it.
macOS keeps drives and some folders closed until you allow it. Open [[System Settings › Privacy & Security › Files and Folders]] and switch on for Tunnel what the film is on: Removable Volumes, Network Volumes, or your cloud service.

? It doesn’t look like a film Tunnel can read.
The file may not have finished downloading, or is damaged. If it’s smaller than it should be, copy it again. [What Tunnel plays](../formats/) lists every format.

? It isn’t there any more.
The film was moved, renamed or deleted, or its drive is unplugged. If you moved the whole folder, show Tunnel the new place: [[Settings › Folders]], then ⋯ and [[Change Folder…]].

? The drive isn’t connected.
Plug it in. If you clicked [[Play when it’s connected]], the film starts by itself.

## While it plays

? A film stops and waits.
It comes from the cloud, a server or a NAS, and the connection is slower than the film. Tunnel lets it catch up and goes on. For big films, put the NAS on a cable, or keep the film on your Mac: the pages for [Google Drive](../google-drive/), [Dropbox](../dropbox/) and [OneDrive](../onedrive/) say how.

? A film from my own Mac isn’t smooth.
See whether another app is very busy, in Activity Monitor. If the film is AV1 in 4K, an M1 or M2 has a lot to do. If it’s neither, [tell us](#still-stuck): that’s something we want to mend.

? There’s no sound.
See whether Tunnel is muted ({M}), then whether the sound goes to the right speakers, in Control Center. If the film’s sound is of a kind Tunnel doesn’t play, a line says so at the start.

? After a pause, the first seconds are silent on my Bluetooth headphones.
They fall asleep when they hear nothing. Tunnel keeps them awake for two minutes after you pause. After a longer break, move the pointer a moment before you press play: that wakes them.

? The voices are too quiet.
Set [[Dialogue Boost]] to Medium. [How it works](../sound/).

? Sound and picture don’t match.
Press {[} or {]} until they do. [More about Lip Sync](../lip-sync/).

? The subtitles come too early or too late.
Choose [[Sync to the Speech]] behind the speech bubble. [More about it](../subtitles/#bring-them-back-in-step).

## The library

? A film has the wrong poster, or none.
Control-click it and choose [[Fix the Match…]]. [All about matches](../match/).

? A film is missing.
[Five things to look at](../match/#when-a-film-isnt-there-at-all), in order.

? My films are dimmed.
Their drive is away, or their cloud service isn’t open. They stay in the library, and play as soon as it’s back.

? Tunnel says the library was damaged.
It has put back the copy it made on the day before. Your films were never touched. If there was no copy yet, add your folders again. Tunnel still knows where you stopped.

## On the TV

? The TV isn’t in the list, or the film doesn’t start there.
[Watch on your TV](../tv/) has what to look at, step by step. This part is new, and we’d be glad to hear how it goes on yours.

## Still stuck

[Tell us on GitHub](https://github.com/siddharthrath1999/Tunnel/issues/new/choose), or write to [hello@tunnellabs.online](mailto:hello@tunnellabs.online). These help most:

- What you did, and what happened instead
- Tunnel’s version, from [[Tunnel › About Tunnel]]
- Your Mac and its version of macOS
- What kind of film it is, and where it is

Please don’t send us films. A picture of the screen is often enough.
