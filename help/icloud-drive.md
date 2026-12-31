name: iCloud Drive
group: Where films live
title: Films from iCloud Drive
search: Play films from iCloud Drive on a Mac
line: Part of your Mac already.
lede: It’s part of your Mac already. There’s no app to get, only a folder to choose.
also: apple cloud stream
about: Watch films from iCloud Drive on your Mac with Tunnel: switching it on, keeping films downloaded and why a film can leave your Mac.
icon: icloud-drive.png
---
: You need | iCloud Drive switched on
: Playing | At once, if the film is on your Mac
: Your password | Stays with Apple

film: guides/icloud-drive | Tunnel’s two steps for iCloud Drive: turn it on, and choose the folder

## Choose the folder

+ See that iCloud Drive is on
Open [[System Settings]], click your name, then [[iCloud]], then [[Drive]].

+ Put your films in it
In Finder, click [[iCloud Drive]] in the sidebar, make a folder there, and drag your films in. Mind the room: iCloud’s free plan holds 5 GB, about one film.

+ In Tunnel, choose iCloud Drive
Click [[Add Films and Shows]] at the foot of the sidebar, then [[iCloud Drive]].
picture: guides/icloud-drive-1 | Tunnel’s page Add Films and Shows, with the pointer on iCloud Drive

+ Choose the folder with your films
Pick it and press [[Add]]. macOS may ask whether Tunnel may use files managed by iCloud Drive. Say [[Allow]]: without it, Tunnel can’t see your films.
picture: guides/icloud-drive-2 | iCloud Drive is here, and Choose a Folder waits

> We haven’t yet tried a film that was only in iCloud and not on the Mac. It should come down first, and then play. [Tell us how it went.](https://github.com/siddharthrath1999/Tunnel/issues/new/choose)

## Good to know

- **Keep a film on your Mac.** In Finder, control-click it and choose [[Keep Downloaded]]. It plays at once then, and without a connection.
- **Why a film can leave your Mac.** With [[Optimize Mac Storage]] on, macOS keeps older files only in iCloud when room runs short. They come back when you open them.
- **A small cloud on the poster.** It tells you at a glance that a film lives in the cloud. Open the poster and it says which one.

= The details | What we know so far.

## How Tunnel treats a cloud folder

Everything in the folder is on your Mac by name, though most of it may not be there yet. macOS marks those files, and has the service’s app fetch one when something reads it. Tunnel leaves them alone until you press play.

iCloud Drive is part of macOS, so there’s no other app involved. Whether a film that’s only in iCloud plays while it comes in, or only once it’s here, we haven’t been able to try. To be safe, use [[Keep Downloaded]].

## Quality

A film plays as it is, whatever the connection. If it comes in slower than it plays, Tunnel stops for a moment and goes on by itself.

= If something isn’t right

? My Desktop and Documents are in iCloud too.
Then folders on them count as iCloud Drive. Add them the same way.

? Where can I read more?
On Apple’s page about [files in iCloud Drive](https://support.apple.com/guide/mac-help/work-with-folders-and-files-in-icloud-drive-mchl1a02d711/mac).

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
