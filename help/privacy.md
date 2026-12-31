name: What goes online
group: Good to know
title: What goes online
search: Privacy in Tunnel: a video player for Mac without account, ads or tracking
line: Everything Tunnel ever sends, and to whom.
lede: Tunnel works without the internet, and nobody counts what you watch. Here’s everything it ever sends, and to whom.
also: tracking telemetry data analytics internet online firewall offline account
about: Exactly what Tunnel for Mac sends over the internet, to whom and when: no account, no tracking, and a switch for everything.
---
## In one breath

There’s no account. There are no ads. Tunnel tells nobody what you own, what you watch or how you use it, not even us.

It goes online only for what you switch on or ask for. In [[Settings › Privacy]] you see each of these with On or Off beside it.

## What you can switch on

| For | What’s sent | To | At first |
| Posters and details | A title, its year, and your language | TMDB. For what it doesn’t know, TVmaze and AniList | Off |
| More scores | Your own key, and TMDB’s numbers for your titles | MDBList | Off |
| Missing intros | Nothing about you: the whole list is fetched | IntroDB | Off |
| Updates | Nothing about you: a list of versions is read | Tunnel’s page on GitHub | Off, asks once |
| Previews of films in the cloud | Small pieces of your own films are fetched | Your own cloud service | Off, asks once |

Never sent: a file’s name, a folder’s name, what you’ve watched, or when.

## What only happens when you ask

- **You open a web link or a server.** Tunnel talks to that address, and to no other.
- **You play a film from a cloud folder.** The service’s own app brings it in. Tunnel never sees your password.
- **You make subtitles in a new language.** macOS may fetch that language from Apple, once. The film stays on your Mac.
- **You send a film to your TV.** It goes straight there, over your own network, and only that TV gets the address.

## What’s kept on your Mac

Your library, where you stopped, what you’ve seen, My List and your settings. All of it is in folders of your own on your Mac, and you can [remove it](../updates/#remove-tunnel).

= The details | Addresses, passwords, and what every website sees.

## The addresses

If you use a firewall that asks, these are the ones Tunnel may talk to:

| Address | For |
| `api.themoviedb.org` `image.tmdb.org` | Posters and details |
| `api.tvmaze.com` `static.tvmaze.com` | Shows TMDB doesn’t know |
| `graphql.anilist.co` `s4.anilist.co` | Anime TMDB doesn’t know |
| `api.mdblist.com` | More scores |
| `data.introdb.app` | The list of intros |
| `siddharthrath1999.github.io` `github.com` | The list of versions, and new versions |

As with any website you visit, the other side sees your internet address. Tunnel can’t change that, and adds nothing to it.

## How long things are kept

Nothing from TMDB is kept longer than six months: that’s in its rules, and Tunnel fetches it anew then. Switch off posters and details, and the button [[Remove…]] takes away all that came from the internet. Your own posters and NFO files stay.

## Passwords and keys

- **Passwords for servers** are kept in your Mac’s keychain, if you let Tunnel remember them.
- **A NAS** is connected by macOS itself, in its own window. Tunnel never sees that password.
- **Your MDBList key** is in a file only your user account can read.
- **Links** are forgotten when the film closes.

## Protected on the way

Everything in the table above goes over protected connections. From the web, Tunnel only plays `https` links, and plain `http` ones from your own network at home. If an FTP server can’t protect its connection, Tunnel says so and waits for your yes.

## You don’t have to believe us

All of Tunnel’s code [is public](https://github.com/siddharthrath1999/Tunnel). Anyone can read what it sends, or watch it with a tool like Little Snitch.

= If something isn’t right

? macOS asks whether Tunnel may find devices on my network.
That’s for finding your NAS or your TV, when you open their windows. If you use neither, say no, and nothing else is missing.

? macOS asks whether Tunnel may accept incoming connections.
That’s for watching on a TV, which fetches the film from your Mac. It only comes when you use it.

? Does this website count me?
It has no cookies and no tracking scripts.
