name: A web link
group: Where films live
title: Films from a web link
search: Play a video file from a link (URL) on a Mac without downloading it
line: Paste a link to a film’s file, and watch.
lede: Paste a link to a film’s file, and watch it. No download, and nothing left behind on your Mac.
also: url http https stream youtube m3u8 hls
about: Paste a link to a film’s file into Tunnel for Mac and watch it without downloading: which links work, links that run out and private servers.
icon: link.svg
---
: You need | A link to the file itself
: Playing | Starts in moments, comes in as you watch
: Afterwards | Tunnel forgets the link, not your place

film: guides/web-link | Tunnel’s window Open Web Link: a link is typed, and Play is clicked

## Open a link

+ Copy the link to the film
Where there’s a Download button, control-click it and choose [[Copy Link]]. A good link often ends in the film’s kind of file, like `.mkv` or `.mp4`.

+ Open the window for it
Choose [[File › Open Web Link…]] in Tunnel, or press {⌘ U}. It’s on the page Add Films and Shows as well.

+ Paste, and press Play
The window stays until the film plays, so if something’s wrong with the link you can put it right there.
picture: guides/web-link-1 | A link in Tunnel’s window, with the pointer on Play

## Good to know

- **What works.** Links to a file: from your own server, a friend’s, or a site that lets you download films.
- **What doesn’t.** Pages you watch on, like YouTube’s or Netflix’s. They hold a player, not a file. Live streams don’t work either.
- **If it asks for a name and password.** Tunnel asks you only when the server does, and keeps neither.
- **Not in the library.** A film from a link plays, and Tunnel remembers where you stopped. For films you want on the shelf, use one of the other places.

= The details | What a link needs, and how Tunnel reads it.

## What the server has to allow

Tunnel reads a film in pieces, so the server must hand out pieces (it’s called range requests). Nearly all do. If one doesn’t, Tunnel says so, because no jump would work.

It begins with the first megabyte. That tells how big the film is and what’s in it. Then it reads on in stretches of 1 to 8 MB, about 40 seconds ahead of you. If one breaks off, only the rest of it is asked for again.

## Protected links only

From the web, Tunnel plays `https` links only. Your own network at home is the exception: `http://192.168.1.20/film.mkv` works.

## Links that run out

Some links lead on to another that works for an hour or so. If that one runs out in the middle of a film, Tunnel goes back to the link you pasted and gets a new one.

## What’s remembered

Your place in the film, by its name and size. The link itself is forgotten when the film closes, and it doesn’t show up in [[Open Recent]].

= If something isn’t right

? Tunnel says the link is a web page.
Then it leads to a page about the film, not to the film. Look for a Download button there and copy that link.

? It worked yesterday and doesn’t today.
Many sites make links that run out. Fetch a new one from the same place: Tunnel still knows where you stopped.

? The link begins with http, without the s.
Such links aren’t protected on the way, so Tunnel only plays them from your own network at home.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
