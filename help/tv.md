name: Watch on your TV
group: Watching
title: Watch on your TV
search: Play MKV and other films from a Mac on an Apple TV or AirPlay TV
line: With AirPlay, from your Mac to the big screen.
lede: Send a film from your Mac to an Apple TV, or to a TV with AirPlay. Your Mac becomes the remote control.
also: airplay cast chromecast stream mirror apple tv samsung lg sony television
about: Send MKV, HEVC, Dolby Vision and other films from your Mac to an Apple TV or AirPlay TV with Tunnel, in full quality, without mirroring your screen.
---
: You need | An Apple TV, or a TV with AirPlay
: Where | Both on the same network at home
: Your Mac | Stays on, with its lid open

film: guides/tv | A film plays in Tunnel. The pointer clicks the TV button, the film goes to the TV, and Tunnel’s window becomes its remote control | Spring · [Blender Studio](https://studio.blender.org)

## From your Mac to the big screen

+ Start the film in Tunnel
Play it on your Mac as always. You can send it to the TV at any moment.

+ Click the TV button
It’s in the player’s controls. {A} does the same. Your Mac lists the TVs it can find: click yours.
picture: guides/tv-1 | The TV button in the player’s controls

+ Say yes, if your Mac asks
The TV fetches the film from Tunnel. If your Mac’s firewall is on, it may ask once whether Tunnel may accept connections. Click [[Allow]].

+ Your Mac is the remote now
Play, jump, change the volume, skip the intro, start the next episode, or choose subtitles and sound. It all happens on the TV.
picture: guides/tv-2 | Tunnel’s window while a film is on the TV: its title and story, and the usual controls

+ Come back when you like
Click [[Play on This Mac]]. The film goes on here, at the same place.

> This is new in 1.11. We’ve tried it in Apple’s own player on a Mac, but not yet on a real TV. [Tell us how it went.](https://github.com/siddharthrath1999/Tunnel/issues/new/choose)

## Good to know

- **The picture stays as good as it is.** Films in H.264 and HEVC go over untouched, with HDR, Dolby Vision and Dolby Atmos. Your TV shows what it can. Anything a TV can’t read is converted while it plays.
- **It stays at home.** The film goes straight from your Mac to the TV, over your own network. Nothing is uploaded, and only that TV gets the address.
- **Sound the way you set it.** Dialogue Boost, Night Mode and Lip Sync go along. The film is then converted to surround sound a TV can play.
- **What stays on the Mac.** Playing faster or slower, stepping picture by picture, and picture in picture.

= The details | What the TV gets.

## Not your screen, but the film

Mirroring shows the TV what’s on your Mac’s screen, squeezed a second time. Tunnel sends the film itself. The TV fetches it in pieces of about six seconds, as it would from a streaming service. Only this service is your Mac.

## What’s sent as it is, and what’s converted

| In the film | On the TV |
| H.264, HEVC, with HDR and Dolby Vision | As it is |
| AV1, VP9, MPEG-2, Xvid and others | Converted to H.264 or HEVC by your Mac’s media chip |
| Dolby Digital, Dolby Digital Plus with Atmos, AAC | As it is |
| TrueHD, DTS, FLAC and others in surround | Dolby Digital Plus 5.1 |
| Text subtitles | Sent beside the picture, in the TV’s look |
| Picture subtitles (Blu-ray, DVD) | Drawn into the picture, which is converted for that |

Nothing is written to your disk. Each piece is made when the TV asks for it.

## If the network is too slow

A very big film may be more than your Wi-Fi can carry to the TV. Tunnel then sends it in 1080p, and in 720p if it must. A cable at the TV or the Mac helps most.

## Who can see it

While a film is on the TV, Tunnel answers on your own network only. Its address holds a long random word that’s made anew for every film. Whoever doesn’t know it gets no answer.

= If something isn’t right

? My TV isn’t in the list.
Check that the TV and the Mac are on the same network, and that AirPlay is switched on in the TV’s settings. A VPN on the Mac can hide the TV too.

? The TV is there, but the film doesn’t start.
Open [[System Settings › Network › Firewall › Options]] and let Tunnel accept incoming connections. If your router keeps guests apart from everyone else, both have to be on the main network.

? Subtitles look different on the TV.
Text subtitles are shown in the TV’s own style. On an Apple TV you can change it in [[Settings › Accessibility › Subtitles & Captioning]].

? The film stopped when I closed the Mac.
The Mac sends the film while you watch. Leave it on, with its lid open. Its screen may go dark.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
