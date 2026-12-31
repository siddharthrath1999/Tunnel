name: Dropbox
group: Where films live
title: Films from Dropbox
search: Play films from Dropbox on a Mac without downloading them
line: Starts in moments, comes in as you watch.
lede: Films in your Dropbox start in moments, and the rest comes in as you watch.
also: cloud stream buffering
about: Watch films from Dropbox on your Mac in full quality, without downloading them first: setting up, offline films and what to do when it stops.
icon: dropbox.png
---
: You need | Dropbox’s Mac app, free
: Playing | Starts in moments, comes in as you watch
: Your password | Stays with Dropbox

film: guides/dropbox | Tunnel’s steps for adding Dropbox tick themselves off, one after another, until Choose a Folder waits

## Connect Dropbox

+ Get Dropbox’s own Mac app
It’s free, from [dropbox.com/install](https://www.dropbox.com/install). Open what you downloaded and follow it. If you use Dropbox on this Mac already, go on to step 3.

+ Open it and sign in
Use the account that has your films. Dropbox then stands in Finder’s sidebar.

+ In Tunnel, choose Dropbox
Click [[Add Films and Shows]] at the foot of the sidebar, then [[Dropbox]]. If Dropbox isn’t on this Mac yet, the same button shows these steps, and ticks each one as you finish it.
picture: guides/dropbox-1 | Tunnel’s page Add Films and Shows, with the pointer on Dropbox

+ Choose the folder with your films
Pick the folder in your Dropbox and press [[Add]]. macOS may ask whether Tunnel may use files managed by Dropbox. Say [[Allow]]: without it, Tunnel can’t see your films.
picture: guides/dropbox-2 | Dropbox is here: both steps are ticked, and Choose a Folder waits

## Good to know

- **Tunnel never sees your Dropbox password.** You sign in to Dropbox’s own app. Tunnel only plays from the folder it keeps on your Mac, so there’s no account to link and nothing to pay.
- **Only what you watch comes down.** Tunnel never fetches a film by itself. The film stays in Dropbox until you press play.
- **For a train or a plane.** In Finder, control-click the film and choose [[Make available offline]]. A green tick says it’s on your Mac.
- **Jumping ahead.** A jump to a part that isn’t here yet takes a few seconds, while Dropbox brings it in.
- **A small cloud on the poster.** It tells you at a glance that a film lives in the cloud. Open the poster and it says which one.

= The details | What happens between Dropbox and your screen.

## How Dropbox hands over a film

Everything in your Dropbox folder is on your Mac by name, though most of it isn’t there yet. When Tunnel reads a piece of a film, macOS asks Dropbox’s app for it, and Dropbox fetches just that piece. Tunnel reads about 40 seconds ahead of what you see, so there’s something in hand when the connection dips.

A jump goes to a part that may not be here yet. Then it takes a few seconds.

## When the line is slower than the film

Tunnel never lowers a film’s quality. If it runs dry, it stops for a moment, waits until enough is there, and goes on by itself. Each time it happens, it waits for a little more.

As a rule of thumb: a 4K film of 60 GB needs about 70 megabits a second, one of 15 GB about 17, and a 1080p film of 4 GB about 5.

## What stays on your Mac

What was fetched is kept by Dropbox’s app, which clears it out when it needs the room. Tunnel keeps no copy. We tried it with a film of 110 MB: it played after 3 seconds, with 19 MB of it here.

## What Tunnel reads without being asked

Nothing of a film. It knows the names and sizes, and takes posters from TMDB if you switched that on. Small files beside a film, such as a poster or an `.nfo` file, are read once they’re on your Mac. [Silent previews](../home/#how-the-silent-previews-are-made) fetch small pieces only after you’ve said yes.

= If something isn’t right

? What if Dropbox isn’t running?
Your films stay in the library. When you play one, Tunnel says that Dropbox isn’t open and offers to open it.

? Where can I read more about Dropbox’s app?
On Dropbox’s page about [keeping files on your Mac](https://help.dropbox.com/sync/access-files-offline).

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
