name: Box
group: Where films live
title: Films from Box
search: Play films from Box on a Mac
line: Through Box’s own Mac app.
lede: Box keeps its folder on your Mac through its own app, Box Drive, and Tunnel plays from there.
also: cloud stream
about: Watch films from Box on your Mac with Tunnel, through Box Drive: setting up, and keeping a folder offline.
icon: box.png
---
: You need | Box Drive, Box’s own Mac app
: Playing | Depends on Box’s app
: Your password | Stays with Box

film: guides/box | Tunnel’s steps for adding Box tick themselves off, one after another, until Choose a Folder waits

## Connect Box

+ Get Box’s own Mac app
It’s free, from [box.com](https://www.box.com/resources/downloads). Open what you downloaded and follow it. If you use Box on this Mac already, go on to step 3.

+ Open it and sign in
Use the account that has your films. Box then stands in Finder’s sidebar.

+ In Tunnel, choose Box
Click [[Add Films and Shows]] at the foot of the sidebar, then [[Box]]. If Box isn’t on this Mac yet, the same button shows these steps, and ticks each one as you finish it.
picture: guides/box-1 | Tunnel’s page Add Films and Shows, with the pointer on Box

+ Choose the folder with your films
Pick the folder in your Box and press [[Add]]. macOS may ask whether Tunnel may use files managed by Box. Say [[Allow]]: without it, Tunnel can’t see your films.
picture: guides/box-2 | Box is here: both steps are ticked, and Choose a Folder waits

> We haven’t tried Box with a real account yet. It keeps its folder the way the others do, so it should work, but a film may need to come down first. [Tell us how it went.](https://github.com/siddharthrath1999/Tunnel/issues/new/choose)

## Good to know

- **Tunnel never sees your Box password.** You sign in to Box’s own app. Tunnel only plays from the folder it keeps on your Mac, so there’s no account to link and nothing to pay.
- **Keep a folder on your Mac.** In Finder, control-click the folder and choose to keep it offline. Its films play from your Mac then. Box does this for whole folders, not for single films.
- **A small cloud on the poster.** It tells you at a glance that a film lives in the cloud. Open the poster and it says which one.

= The details | What we know so far.

## How Tunnel treats a cloud folder

Everything in the folder is on your Mac by name, though most of it may not be there yet. macOS marks those files, and has the service’s app fetch one when something reads it. Tunnel leaves them alone until you press play.

Whether Box Drive hands over a film in pieces or only as a whole, we don’t know yet. If it’s in pieces, a film starts in moments. If it’s as a whole, it plays once all of it is here.

## Quality

A film plays as it is, whatever the connection. If it comes in slower than it plays, Tunnel stops for a moment and goes on by itself.

= If something isn’t right

? What if Box isn’t running?
Your films stay in the library. When you play one, Tunnel says that Box isn’t open and offers to open it.

? Where can I read more about Box’s app?
On Box’s page about [making content available offline](https://support.box.com/hc/en-us/articles/360043697574-Making-Content-Available-Offline).

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
