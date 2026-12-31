name: HDR, Dolby Vision and Atmos
group: Good to know
title: HDR, Dolby Vision and Dolby Atmos
search: Play HDR10, Dolby Vision and Dolby Atmos files on a Mac
line: What your screen and speakers get.
lede: Your best copies, shown and heard as well as your Mac can. You don’t have to set anything.
also: hdr10 hlg dolby vision atmos spatial audio brightness colours colors washed xdr edr surround
about: How Tunnel plays HDR10, HLG, Dolby Vision profiles 5, 7 and 8, and Dolby Atmos on Apple silicon Macs, on HDR screens and ordinary ones.
---
## On an HDR screen

A MacBook Pro’s screen, a Pro Display XDR or another HDR screen shows more light and more colour. HDR10, HLG and Dolby Vision films use all of it, without a switch to look for.

If macOS has a switch for it, it’s in [[System Settings › Displays › High Dynamic Range]].

## On any other screen

HDR films play there too. macOS brings their light and colour into what the screen can show, so they don’t look grey and washed out, as they do in some players.

## Is my film in HDR?

Its page says so, under [[Quality]]: “4K · Dolby Vision”, for instance. To see all of them, choose [[Quality]] on the page Films.

## Dolby Atmos

Films with Dolby Digital Plus and Atmos play with Atmos, on speakers and headphones for which macOS offers it. For other surround sound, macOS offers Spatial Audio with AirPods, as in other apps.

> [Dialogue Boost and Night Mode](../sound/) turn Atmos into ordinary surround while they’re on.

= The details | Profiles, layers, and what we haven’t been able to try.

## Which kinds of HDR

| Kind | How it plays |
| HDR10 | As HDR10 |
| HLG | As HLG |
| Dolby Vision 5 (streaming services) | As Dolby Vision |
| Dolby Vision 8.1 and 8.4 | As Dolby Vision |
| Dolby Vision 7 (Blu-ray), in one track | As Dolby Vision, turned into 8.1 while it plays |
| Dolby Vision 7, in two tracks | As HDR10 for now |

Dolby Vision 7 comes in two layers. Apple’s part of macOS can’t read it, so Tunnel turns it into 8.1 as it plays: the main picture and Dolby’s notes for every scene stay, the thin second layer goes. Your file isn’t changed.

## What Tunnel does, and what macOS does

Tunnel reads the film, and finds out what’s in it: colours, brightness and Dolby’s notes. It hands them to Apple’s own video system, which is made for Dolby Vision and knows your screen. It’s the only public way to real Dolby Vision on a Mac.

Subtitles lie in a layer of their own above the film, in ordinary white. So they don’t glare on an HDR screen.

## Dolby Atmos, exactly

| Where Atmos comes from | What you hear |
| Dolby Digital Plus (streaming services) | Atmos, rendered by Apple |
| Dolby TrueHD (Blu-ray) | Its full 7.1 sound without loss, but without the extra height |

In TrueHD, only Dolby’s own decoder can render what comes from above. It isn’t open to free apps like Tunnel.

## What we haven’t tried

We’ve compared colours picture by picture, and by eye on a screen without HDR. We haven’t had an XDR screen, AirPods or a real set of Atmos speakers in front of us. If something looks or sounds wrong on yours, [please tell us](https://github.com/siddharthrath1999/Tunnel/issues/new/choose).

= If something isn’t right

? A Dolby Vision film says only HDR10.
Most likely it keeps Dolby’s notes in a second track. That’s [a known gap](https://github.com/siddharthrath1999/Tunnel/issues/5), and rare in MKV files.

? The film is too dark.
HDR films are made for dark rooms. On a MacBook, turn the brightness up, or draw the curtains. On an outside screen, see whether [[High Dynamic Range]] is on in [[System Settings › Displays]].

? There are no preview pictures on the timeline.
In Dolby Vision 5 there’s no ordinary picture underneath to show, so you see the time alone.
