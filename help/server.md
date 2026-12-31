name: Your own server
group: Where films live
title: Films from your own server
search: Play films from an SFTP or FTP server on a Mac without downloading
line: By its address, a name and a password.
lede: For films on a computer you reach by its address: a NAS, a rented server, a machine in another room. SFTP and FTP are two ways to get at its files.
also: ftp sftp ssh ftps seedbox remote plex jellyfin
about: Play films straight from an SFTP or FTP server on your Mac with Tunnel: address, fingerprint, SSH keys, one-time codes and ports.
icon: server.svg
---
: You need | Its address, your name and a password
: Which one? | SFTP, if you can choose. It’s protected
: Playing | Straight from there, nothing is copied

film: guides/server | Tunnel’s window for a server: the address, name and password are typed, the folder Films is chosen, and its films join the library

## Connect to it

+ Switch it on, where the films are
A rented server or a Linux computer usually has SFTP already. Elsewhere:
| Where | What to click |
| Synology | [[Control Panel › File Services › FTP]], then [[Enable SFTP service]] |
| QNAP | [[Control Panel › Network & File Services › Telnet/SSH]], then [[Allow SSH connection]] and [[Enable SFTP]]. Only an administrator’s account can sign in |
| Another Mac | [[System Settings › General › Sharing]], then switch on [[Remote Login]] |

+ In Tunnel, choose Server
Click [[Add Films and Shows]] at the foot of the sidebar, then [[Server]].
picture: guides/server-1 | The pointer on Server

+ Type its address, your name and password
The address can be short, like `nas.local`. For FTP, put `ftp://` in front. Tunnel can keep the password in your Mac’s keychain.
picture: guides/server-2 | The address nas.local, a name and a password, typed into Tunnel’s window

+ Say yes to its fingerprint
The first time, Tunnel shows the server’s fingerprint, a line of letters that only this server has. If it’s your own server at home, click [[Trust and Connect]]. If that line ever changes, Tunnel stops and tells you.

+ Choose the folder with your films
Click your way to it, then [[Add This Folder]]. New films you put there turn up by themselves.
picture: guides/server-3 | The folders on the server, and Add This Folder

> We’ve tried this with the SFTP server that’s part of macOS and with a public FTP server, not yet with a real one at home that wants a password. [Tell us how it went.](https://github.com/siddharthrath1999/Tunnel/issues/new/choose)

## Good to know

- **Tunnel only reads.** It has no way to change or delete anything on a server.
- **SFTP or FTP?** SFTP is always protected. FTP can be, and Tunnel tries that first. If the server can’t, Tunnel says so and only goes on when you click [[Connect Anyway]].
- **SSH keys and one-time codes.** If the server knows your Mac’s SSH key, leave the password empty. If it wants a code as well, Tunnel asks for it.
- **Far away is slower.** Every jump in a film travels to the server and back. At home you won’t notice. Across the world it takes some seconds.

= The details | Keys, ports, protection, and what goes over the line.

## Addresses

| Type | Means |
| `nas.local` | SFTP, on its usual port 22 |
| `sftp://me@films.example.com:2222` | SFTP on another port, with your name |
| `ftp://films.example.com` | FTP, port 21. Protected if the server can |
| `ftps://films.example.com` | FTP that’s protected from the first word, port 990 |

A folder can follow at the end: `sftp://nas.local/volume1/films`.

## SFTP

Tunnel uses the ssh that’s part of macOS. So it knows your keys, your `~/.ssh/config` and your list of known servers. There’s one connection per server, closed a while after its last use.

If the fingerprint of a known server changes, Tunnel doesn’t connect. That happens when a server was set up anew. It could also be somebody in between. Make sure before you go on.

## FTP

Tunnel first asks for a protected connection (TLS). If the server has none, your name, password and films would be open to read on the way, and Tunnel says so before it sends anything. An FTP server brings a file in one stream from one place on, so a far jump starts a new one. If the server allows few connections, Tunnel makes do with one.

## What Tunnel can do there

List folders and read files. The orders for writing, renaming and deleting aren’t in it.

## Passwords

In your Mac’s keychain, if you tick that box, and nowhere else. A one-time code is never kept.

= If something isn’t right

? There’s no server by that name.
Check the address for a slip of the finger, and that your Mac is on the right network. The number, like `192.168.1.20`, works when the name doesn’t.

? It uses another port.
Add it after the address: `sftp://nas.local:2222`. Without one, Tunnel takes the usual: 22 for SFTP, 21 for FTP.

? Is this the same as a NAS?
Often it’s the same box, reached another way. At home, [the shared folder](../nas/) is easier. SFTP is for when that isn’t there, or for films far away.

? A film isn’t in the library. Why?
Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file [Tunnel plays](../formats/). Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and [a clearer name](../names/) helps.

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
