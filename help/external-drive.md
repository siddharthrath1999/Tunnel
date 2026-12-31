name: An external drive
group: Where films live
title: Films on an external drive
search: A film library on an external drive for Mac that remembers unplugged films
line: Plug in, watch, unplug. Films wait for it.
lede: A drive in a drawer is a fine place for films. Tunnel remembers what’s on it, even while it’s unplugged.
also: usb hard disk ssd thunderbolt ntfs exfat unplugged offline
about: Keep films on a USB or Thunderbolt drive and watch them in Tunnel for Mac. The library remembers them while the drive is unplugged.
icon: drive.svg
---
: You need | A drive that opens in Finder
: Playing | Starts at once
: Unplugged | Its films wait in your library

film: guides/external-drive | Tunnel’s library: Add Films and Shows is clicked, then the drive by its name, and its films join the library

## Add the drive

+ Plug it in
Wait until it shows in Finder. Drives made for Windows work too: Tunnel only reads.

+ In Tunnel, choose your drive
Click [[Add Films and Shows]] at the foot of the sidebar. Your drive is there by its name.
picture: guides/external-drive-1 | The pointer on the drive, on the page Add Films and Shows

+ Choose the folder, or take it all
Pick the folder with your films, or press [[Add]] straight away for everything on the drive.

+ Unplug it whenever you like
Eject it in Finder first, as always. Its films stay in your library in grey, and Tunnel tells you which drive to plug in when you want one.
picture: shots/drive-away | Tunnel asks for the drive Film Archive, which holds Northbound

## Good to know

- **Known by itself, not by its place.** Another port, another cable, another day: Tunnel knows the drive again.
- **Your place is kept.** Stop halfway, unplug, plug in next week, and carry on from there.
- **A sleeping drive.** Some drives rest after a while. The first film then takes a few seconds, while it wakes up.

= The details | How a drive is known, and what happens if it’s pulled.

## Which drives

Every drive that macOS can open: APFS, Mac OS Extended, exFAT, FAT32, and NTFS from Windows. Tunnel only reads, so it makes no difference that macOS can’t write to NTFS.

## How Tunnel knows a drive again

By a number that’s written on the drive, not by its name or its port. You can rename it. If two of your drives have the same name, Tunnel adds the size and when each was last connected.

## Unplugged in the middle of a film

The film pauses, and Tunnel says which drive it needs. Plug it in, even in another port, and the film goes on from there. If you eject the drive in Finder during a film, Tunnel lets go of the file first, so macOS won’t complain.

## How fast a drive needs to be

Any drive will do. Even a big 4K film needs about 10 megabytes a second, and an old hard disk manages 80.

= If something isn’t right

? My drive isn’t on the page.
Is it in Finder? If not, macOS can’t see it either: try another cable or port. If it is, wait a few seconds. The page looks again by itself.

? macOS asks about files on a removable volume.
Say [[Allow]]. If you said no before, change it in [[System Settings › Privacy & Security › Files & Folders]].

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
