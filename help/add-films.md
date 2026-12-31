name: Add your films
group: Start here
title: Add your films
search: How to add films and shows to Tunnel on a Mac
line: Every place they can be, in two or three clicks each.
lede: Show Tunnel where they are, once. It makes your library from them, and leaves every file where it is.
also: import scan library folder setup get started vob mkv
about: Add films and shows to Tunnel from your Mac, an external drive, Google Drive, Dropbox, OneDrive, iCloud Drive, a NAS, a server or a web link.
---
film: library/sources | The page Add Films and Shows, with a tile for every place films can be

## Choose the place

The first time you open Tunnel, every place is there on one page. Later, click [[Add Films and Shows]] at the foot of the sidebar.

1. **Click where your films are.** A folder on this Mac, a drive, a cloud service, your NAS.
2. **Pick the folder** that holds them. One for films and one for shows is fine, and so is everything together.
3. **Press [[Add]].** Your library builds itself while you watch.

Each place has a page of its own, with pictures:

| Where | Guides |
| On your Mac and its drives | [A folder](../folder/) · [An external drive](../external-drive/) |
| In the cloud | [Google Drive](../google-drive/) · [Dropbox](../dropbox/) · [OneDrive](../onedrive/) · [iCloud Drive](../icloud-drive/) · [Box](../box/) · [Proton Drive](../proton-drive/) |
| On your network and the web | [A NAS or shared folder](../nas/) · [Your own server](../server/) · [A web link](../web-link/) |

## Say yes to posters, if you like

On the first page is a switch called [[Fetch posters and details online]]. With it on, your films get their posters, stories, cast and scores. Tunnel sends only a title and its year, never a file’s name.

Leave it off, and Tunnel uses what lies beside your films, and pictures from the films themselves. You can change your mind in [[Settings › Details and Scores]].

## New films turn up by themselves

Copy a film into one of your folders, and it’s in the library a few seconds after the copy is done. There’s nothing to press.

## Just want to watch one film?

You don’t need a library for that.

- **Drop the file** onto Tunnel’s window, or on its icon in the Dock.
- **Or press** {⌘ O} and pick it.
- **Or in Finder,** Control-click the film and choose [[Open With › Tunnel]].

It plays, and Tunnel remembers where you stopped. It isn’t added to the library.

= The details | What Tunnel looks for, and what it does with it.

## Which files it takes

Tunnel looks through a folder and all the folders inside it, for these kinds of file:

`mkv` `mp4` `m4v` `mov` `avi` `divx` `webm` `ts` `m2ts` `mts` `wmv` `asf` `mpg` `mpeg` `flv` `f4v`

It reads each name to find out which film or episode it is. Most names work as they are; [How to name files](../names/) shows the ones that always do.

`vob` files open with a double click, but don’t join the library: a DVD cuts one film into several of them, mixed with its menus.

## When it looks again

| Place | When new films are noticed |
| Your Mac and its drives | A few seconds after they’re copied. A drive that was away is compared when you plug it in |
| A cloud folder | A few seconds after the service’s app shows them |
| A NAS or shared folder | When you come back to Tunnel, and every ten minutes. Never while a film plays from it |
| A server | When you come back to Tunnel, and now and then while it’s open |

To look at once, choose [[Look for New Films Now]] in [[Settings › Folders]]. To stop it looking by itself, switch off [[Add new films automatically]] there.

## What Tunnel never does

It never moves, renames, changes or deletes a file of yours. The library is a list of its own, kept on your Mac. Remove a film from Tunnel, and the file is still where it was.

= If something isn’t right

? Tunnel isn’t allowed to read my drive.
macOS asks once whether Tunnel may use a drive or a cloud folder. If you said no, open [[System Settings › Privacy & Security › Files and Folders]] and switch it on for Tunnel.

? A film I added isn’t there.
It may wait under [[Needs a Look]] in the sidebar, where Tunnel puts the titles it couldn’t place. Check too that it’s one of the kinds of file above. [More about missing titles](../match/).

? I removed a film and want it back.
Open [[Settings › Folders]] and click [[Put Them Back]] beside Films you removed.

? I moved my films to another drive.
Click the ⋯ beside the folder in [[Settings › Folders]], choose [[Change Folder…]], and show Tunnel the new place. Your places in the films stay.
