name: Lip Sync
group: Watching
title: Lip Sync
search: Fix sound that’s out of sync with the picture on a Mac
line: When lips and voices don’t match.
lede: When mouths and voices don’t match, move the sound until they do. Tunnel remembers it.
also: audio delay offset desync out of sync bluetooth
about: Fix audio that’s out of sync in films on a Mac: move the sound earlier or later with two keys in Tunnel, for one film or for your wireless speakers.
---
film: player/lips | Lip Sync in the Audio and Subtitles panel. Three clicks on plus, and the sound comes 0.15 seconds later

## Two keys

Watch somebody speak, and press:

| Press | When |
| {[} | The voice comes too late. Moves the sound earlier |
| {]} | The voice comes too soon. Moves the sound later |

Each press is a twentieth of a second, and you hear it at once. The film doesn’t stop.

The same is in the panel behind the speech bubble, under Audio: [[−]] and [[+]] beside [[Lip Sync]]. A click on the number in the middle puts it back to [[In time]].

## For this film, or for these speakers?

Once you’ve moved the sound, two choices appear below it:

- **[[This film]]** when the film itself is off. Other films stay as they are.
- **[[These speakers]]** when everything is late on them, as with some wireless ones. It counts for every film, but only while those speakers are in use.

Tunnel keeps both, and adds them up. So a film that’s off is still right on speakers that are late.

= The details | How far it goes, and what moves along.

## How far it goes

Up to five seconds either way, in steps of 0.05 seconds.

## What moves along

Subtitles stay with the picture. Only those that were fitted to the voices move with them: the ones your Mac made by listening, and a file you brought in step with [[Sync to the Speech]].

If you send the film [to your TV](../tv/), what you set for the film goes along. What you set for the Mac’s speakers doesn’t.

## Wireless headphones and speakers

They play a little late by nature. macOS knows by how much, and Tunnel already makes up for it. You only need Lip Sync when a pair is later than it says.

## How exact it is

We checked it with a ticking clock in four kinds of sound: every tick came within half a thousandth of a second of where it should, with no gap and no click at a change.

= If something isn’t right

? It’s right at the start and off later.
Then the sound runs at another speed than the picture, which moving it can’t mend. The file itself was put together wrongly: look for another copy.

? It’s only off in one place.
Jump a little back with {←}. If it’s always the same place, the file has a fault there.

? The subtitles are off, not the voices.
That’s something else: [bring the subtitles back in step](../subtitles/#bring-them-back-in-step).
