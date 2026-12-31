name: Google Drive
group: Where films live
title: Films from Google Drive
search: Play films from Google Drive on a Mac without downloading them
line: Starts in moments, comes in as you watch.
lede: Watch what’s in your Google Drive without downloading it first. It starts in moments, and the rest comes in as you watch.
also: gdrive cloud stream buffering
about: Watch films from Google Drive on your Mac in full quality, without downloading them first: setting up, offline films and what to do when it stops.
icon: google-drive.png
---
: You need | Google Drive for desktop, a free app
: Playing | Starts in moments, comes in as you watch
: Your password | Stays with Google

film: guides/google-drive | Tunnel’s steps for adding Google Drive tick themselves off, one after another, until Choose a Folder waits

## Connect Google Drive

+ Get Google Drive’s own Mac app
It’s free, from [google.com/drive/download](https://www.google.com/drive/download/). Open what you downloaded and follow it. If you use Google Drive on this Mac already, go on to step 3.

+ Open it and sign in
Use the Google account that has your films. Google Drive then stands in Finder’s sidebar. If it asks how to keep your files, [[Stream files]] leaves them in the cloud and takes almost no room. [[Mirror files]] keeps a copy of everything on your Mac.

+ In Tunnel, choose Google Drive
Click [[Add Films and Shows]] at the foot of the sidebar, then [[Google Drive]]. If Google Drive isn’t on this Mac yet, the same button shows these steps, and ticks each one as you finish it.
picture: guides/google-drive-1 | Tunnel’s page Add Films and Shows, with the pointer on Google Drive

+ Choose the folder with your films
Your own files are in the folder called My Drive. Pick the folder with your films and press [[Add]]. macOS may ask whether Tunnel may use files managed by Google Drive. Say [[Allow]]: without it, Tunnel can’t see your films.
picture: guides/google-drive-2 | Google Drive is here: both steps are ticked, and Choose a Folder waits

+ Press play
Your films stand on the shelf with all the others. A small cloud on the poster tells you which ones live there, and an open poster says Google Drive.
picture: guides/google-drive-3 | Tunnel’s films, some with a small cloud on the poster. The one that’s open says Google Drive

## Good to know

- **Tunnel never sees your Google Drive password.** You sign in to Google Drive’s own app. Tunnel only plays from the folder it keeps on your Mac, so there’s no account to link and nothing to pay.
- **Only what you watch comes down.** Tunnel never fetches a film by itself. It shows its poster and story, and leaves the film in the cloud until you press play.
- **For a train or a plane.** In Finder, control-click the film, then [[Offline access › Available offline]]. It plays from your Mac then.
- **A big film needs a quick line.** Tunnel always plays the film as it is, at its full quality. If your connection is slower than the film, it stops now and then to let it catch up.

= The details | What happens between Google and your screen.

## How Google Drive hands over a film

Everything in your Google Drive folder is on your Mac by name, though most of it isn’t there yet. When Tunnel reads a piece of a film, macOS asks Google Drive’s app for it, and Google Drive fetches just that piece. Tunnel reads about 40 seconds ahead of what you see, so there’s something in hand when the connection dips.

A jump goes to a part that may not be here yet. Then it takes a few seconds.

## When the line is slower than the film

Tunnel never lowers a film’s quality. If it runs dry, it stops for a moment, waits until enough is there, and goes on by itself. Each time it happens, it waits for a little more.

As a rule of thumb: a 4K film of 60 GB needs about 70 megabits a second, one of 15 GB about 17, and a 1080p film of 4 GB about 5.

## What stays on your Mac

What was fetched is kept by Google Drive’s app, which clears it out when it needs the room. Tunnel keeps no copy. If you chose [[Mirror files]], everything is on your Mac already, and films play like any others.

## What Tunnel reads without being asked

Nothing of a film. It knows the names and sizes, and takes posters from TMDB if you switched that on. Small files beside a film, such as a poster or an `.nfo` file, are read once they’re on your Mac. [Silent previews](../home/#how-the-silent-previews-are-made) fetch small pieces only after you’ve said yes.

= If something isn’t right

? What if Google Drive isn’t running?
Your films stay in the library. When you play one, Tunnel says that Google Drive isn’t open and offers to open it.

? Do I need the browser?
No. Once the app is signed in, everything happens in Tunnel.

? Where can I read more about Google’s app?
On Google’s page about [streaming and mirroring files](https://support.google.com/drive/answer/13401938).

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
