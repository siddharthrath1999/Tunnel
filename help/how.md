name: How Tunnel works
group: Good to know
title: How Tunnel works
search: How Tunnel works: a native Mac video player with its own engine, FFmpeg and Apple’s media chips
line: A look under the bonnet.
lede: A look under the bonnet, for the curious. Two halves: one reads any film there is, the other shows it the way Apple’s own apps do.
also: open source github licence license requirements intel m1 m2 m3 m4 m5 iphone ipad windows technology ffmpeg rust swift
about: Inside Tunnel for Mac: a Rust engine on FFmpeg, Apple’s hardware decoding, HDR and sync, subtitles with libass, and why it uses so little power.
---
art: way | Every film goes this way. In amber: what Tunnel does itself

## Two halves

**The engine reads.** It opens the file, wherever it is, and takes it apart: picture, sound, subtitles, chapters. It’s written in Rust, and builds on FFmpeg, which knows nearly every format there has ever been.

**Apple’s part shows.** Your Mac has a chip only for video. Tunnel hands it the picture, and leaves colours, HDR and the timing of sound and picture to macOS. That’s why a film looks as it does in Apple’s own apps, and why it uses so little of your battery.

What the chip can’t decode, the engine does, and passes on finished pictures. For you there’s no difference.

## The app around it

Library, player and settings are made for the Mac, in Swift and SwiftUI. No web page in a window, no borrowed controls. With the controls hidden, Tunnel draws nothing but the film.

## Your files stay yours

The library is a small database on your Mac: names, places, posters. Tunnel only reads your films. It has no way to write to a server at all.

= The details | Piece by piece.

## What it’s made of

| Part | Made with |
| Reading files, and formats Apple doesn’t know | [FFmpeg](https://ffmpeg.org), without any of its GPL parts, and [dav1d](https://code.videolan.org/videolan/dav1d) for AV1 |
| Picture and sound on screen | Apple’s AVFoundation, VideoToolbox and Metal |
| Subtitles | [libass](https://github.com/libass/libass), with every style as it was made |
| Finding intros, syncing subtitles | Tunnel’s own code |
| Voices, speech, translation, reading credits | What’s built into macOS |
| Servers | macOS’s own ssh and libcurl |
| The library | SQLite |
| Updates | [Sparkle](https://sparkle-project.org) |

## Why jumps are quick

As you jump, the engine goes to the nearest full picture before that place, decodes from there without showing it, and starts on the exact picture you asked for. If you press the key five times fast, it makes one jump out of them.

## Why nothing stutters

The sound is the clock. Every picture has a time, and is shown when the sound gets there. The film is always read some seconds ahead, more from a slow drive. When a network can’t keep up, Tunnel stops for a moment and says so, and doesn’t play on in jerks.

Before every release, 17 kinds of film play in full screen while a second program counts on the screen itself whether a picture is missing.

## What Tunnel needs

- A Mac with Apple silicon: M1 or later.
- macOS 26 Tahoe or later.
- About 40 MB of room. Posters and previews come on top, the previews at most 1 GB.

## For developers

Tunnel is open source under the MPL-2.0. The [code is on GitHub](https://github.com/siddharthrath1999/Tunnel), with [how it’s built](https://github.com/siddharthrath1999/Tunnel/blob/main/docs/architecture.md) and [every decision on the way](https://github.com/siddharthrath1999/Tunnel/blob/main/notes/Decisions.md).

= Questions

? Why isn’t there a version for Intel Macs?
Tunnel leans on the media chip and on parts of macOS that only Macs with Apple silicon have.

? Is there one for iPhone, iPad or Apple TV?
Not yet. You can [send films to an Apple TV](../tv/) from your Mac.
