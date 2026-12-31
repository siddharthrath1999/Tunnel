name: A NAS or shared folder
group: Where films live
title: Films from a NAS or another computer
search: Play films from a NAS (Synology, QNAP) or shared folder on a Mac
line: A box of drives at home, or another computer.
lede: A NAS is a box of drives that everyone at home can use, made by Synology, QNAP and others. Another Mac or a Windows PC can share a folder in the same way.
also: synology qnap smb nfs afp network share shared windows plex buffering
about: Play films from a Synology or QNAP NAS, another Mac or a Windows PC in Tunnel for Mac: switching on sharing, signing in, and smooth 4K over Wi-Fi.
icon: nas.svg
---
: You need | Both on the same network at home
: Have ready | A name and password for that NAS or computer
: Playing | Straight from there, nothing is copied

film: guides/nas | Tunnel’s window for a NAS or shared folder: Living Room NAS is found on the network, and Connect is clicked

## Connect to it

+ Switch sharing on, where the films are
Most NAS boxes share from the start. Here’s where to look:
| Where | What to click |
| Synology | [[Control Panel › File Services › SMB]], then [[Enable SMB service]] |
| QNAP | [[Control Panel › Network & File Services]], then the one for Windows networking (SMB) |
| Another Mac | [[System Settings › General › Sharing]], switch on [[File Sharing]], and add the folder under its ⓘ |
| A Windows PC | Right-click the folder, [[Show more options › Give access to › Specific people]] |

+ In Tunnel, choose NAS or Shared Folder
Click [[Add Films and Shows]] at the foot of the sidebar, then [[NAS or Shared Folder]]. macOS asks whether Tunnel may look for devices on your network. Say [[Allow]].
picture: guides/nas-1 | The pointer on NAS or Shared Folder

+ Pick yours, and press Connect
It shows by its name. If it doesn’t, type its address: `nas.local`, or its number, such as `smb://192.168.1.20/Films`.
picture: guides/nas-2 | Living Room NAS and Office Mac, each with a Connect button, and a field for an address

+ Sign in, once
macOS asks for a name and password. It means the ones you use on the NAS or that computer, not your Apple Account. Let macOS remember them, and it won’t ask again.

+ Choose the folder with your films
Pick the shared folder, then the one with your films, and press [[Add]].

> We’ve checked this with a stand-in on one Mac, not yet with a real NAS. [Tell us how it went.](https://github.com/siddharthrath1999/Tunnel/issues/new/choose)

## Good to know

- **Tunnel never sees that password.** macOS does the connecting, in its own window, and keeps the password in your keychain.
- **When it’s off or asleep.** Its films stay in your library. Switch it on, and they play again.
- **Cable or Wi-Fi?** Most films play well over Wi-Fi. A full 4K Blu-ray copy is happier when the NAS is on a cable and your Mac is near the router.

= The details | Addresses, speeds, and what happens when it goes away.

## Which addresses work

| Type | For |
| `nas.local` | Any NAS or computer on your network, by its name |
| `smb://192.168.1.20/Films` | The usual kind of sharing, with a number and a folder |
| `nfs://nas.local/volume1/films` | NFS, on some NAS boxes and Linux computers |
| `afp://nas.local` | Apple’s older kind, for an old NAS |

macOS does the connecting and the reading. Tunnel speaks none of these itself, so whatever Finder can open, Tunnel can too. If you’ve connected in Finder already, choose the folder in Tunnel like any other.

## How fast it needs to be

| Film | Needs about |
| 1080p, 4 to 10 GB | 5 to 12 megabits a second |
| 4K, 15 to 25 GB | 17 to 30 megabits a second |
| A full 4K Blu-ray copy, 60 to 90 GB | 70 to 100, with peaks above that |

Good Wi-Fi manages the first two anywhere in the room. For the last one, a cable at the NAS makes the difference.

## How Tunnel evens out the bumps

It reads about 40 seconds ahead, between 64 and 256 MB, and keeps a little of what’s behind you. If the NAS doesn’t answer for a moment, the film plays on from memory. If that runs out, it waits, and goes on by itself. While you watch, everything else that would read from the NAS makes way.

## New films

macOS doesn’t say when somebody else copies a film to the NAS. So Tunnel looks by itself: when you come back to it, and every ten minutes, but never while a film plays from there.

## If it goes away

A NAS that’s switched off in the middle of a film pauses it. Tunnel tries to connect again by itself, and the film goes on where it stopped.

= If something isn’t right

? It isn’t on the list.
Check that both are on the same network, and not one of them on a guest Wi-Fi. Then look in [[System Settings › Privacy & Security › Local Network]]: Tunnel should be on. You can always type the address, which the NAS’s own page or your router shows.

? macOS says the name or password is wrong.
Use an account made on the NAS or computer itself. For a Windows PC, that’s the account’s password, not the PIN you unlock it with.

? Can I watch from outside my home?
Shared folders are made for home. From elsewhere, use [SFTP](../server/) if your NAS offers it.

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
