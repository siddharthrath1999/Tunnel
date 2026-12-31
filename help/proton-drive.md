name: Proton Drive
group: Where films live
title: Films from Proton Drive
search: Play films from Proton Drive on a Mac
line: Through Proton’s own Mac app.
lede: Proton Drive keeps its folder on your Mac through its own app, and Tunnel plays from there.
also: cloud stream
about: Watch films from Proton Drive on your Mac with Tunnel, through Proton’s own app: setting up, and keeping films on your Mac.
icon: proton-drive.svg
---
: You need | Proton Drive’s Mac app
: Playing | Depends on Proton’s app
: Your password | Stays with Proton

film: guides/proton-drive | Tunnel’s steps for adding Proton Drive, ticked off until Choose a Folder waits

## Connect Proton Drive

+ Get Proton Drive’s own Mac app
It’s free, from [proton.me/drive/download](https://proton.me/drive/download). Open what you downloaded and follow it. If you use Proton Drive on this Mac already, go on to step 3.

+ Open it and sign in
Use the account that has your films. Proton Drive then stands in Finder’s sidebar.

+ In Tunnel, choose Proton Drive
Click [[Add Films and Shows]] at the foot of the sidebar, then [[Proton Drive]]. If Proton Drive isn’t on this Mac yet, the same button shows these steps, and ticks each one as you finish it.
picture: guides/proton-drive-1 | Tunnel’s page Add Films and Shows, with the pointer on Proton Drive

+ Choose the folder with your films
Pick the folder in your Proton Drive and press [[Add]]. macOS may ask whether Tunnel may use files managed by Proton Drive. Say [[Allow]]: without it, Tunnel can’t see your films.
picture: guides/proton-drive-2 | Proton Drive is here: both steps are ticked, and Choose a Folder waits

> We haven’t tried Proton Drive with a real account yet. It keeps its folder the way the others do, so it should work, but a film may need to come down first. [Tell us how it went.](https://github.com/siddharthrath1999/Tunnel/issues/new/choose)

## Good to know

- **Tunnel never sees your Proton Drive password.** You sign in to Proton Drive’s own app. Tunnel only plays from the folder it keeps on your Mac, so there’s no account to link and nothing to pay.
- **The cloud beside a name in Finder.** It means that file is only in the cloud. Open or download it once in Finder, and it stays on your Mac until room runs short.
- **A small cloud on the poster.** It tells you at a glance that a film lives in the cloud. Open the poster and it says which one.

= The details | What we know so far.

## How Tunnel treats a cloud folder

Everything in the folder is on your Mac by name, though most of it may not be there yet. macOS marks those files, and has the service’s app fetch one when something reads it. Tunnel leaves them alone until you press play.

Proton Drive opens its locks on your Mac, in its own app. Whether it hands over a film in pieces or only as a whole, we don’t know yet. If it’s as a whole, it plays once all of it is here.

## Quality

A film plays as it is, whatever the connection. If it comes in slower than it plays, Tunnel stops for a moment and goes on by itself.

= If something isn’t right

? What if Proton Drive isn’t running?
Your films stay in the library. When you play one, Tunnel says that Proton Drive isn’t open and offers to open it.

? Where can I read more about Proton’s app?
On Proton’s page about [on-demand sync](https://proton.me/support/proton-drive-macos-on-demand-sync).

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
