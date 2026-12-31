name: Updates, and removing Tunnel
group: Good to know
title: Updates, and removing Tunnel
search: Update Tunnel on a Mac, go back to an older version, or remove it completely
line: New versions, older ones, and leaving no trace.
lede: New versions come by themselves, if you like. And if you leave, you can take everything with you.
also: homebrew brew uninstall delete upgrade version sparkle downgrade changelog reset
about: How Tunnel for Mac updates itself, how updates are checked, how to get an older version, and how to remove Tunnel with everything it keeps.
---
## New versions, by themselves

film: library/updates | At the foot of the sidebar a line appears that says Relaunch to update

After you’ve opened Tunnel for the second time, it asks whether to keep itself up to date. Say [[Yes]], and that’s it. New versions download quietly, and a line in the sidebar says [[Relaunch to update]]. Click it when it suits you, or simply quit Tunnel: the new one is there next time.

It never happens during a film. Your library, your places and your settings stay as they are.

## Look for one yourself

Choose [[Tunnel › Check for Updates…]]. What each version brought is in [What’s new](../../whats-new/).

## Remove Tunnel

1. **Quit Tunnel,** and drag it from Applications to the Trash.
2. **In Finder, choose [[Go › Go to Folder…]],** paste each of these lines, and put the folder it shows in the Trash too:

`~/Library/Application Support/app.tunnel.Tunnel`
`~/Library/Caches/app.tunnel.Tunnel`

Your films and shows aren’t in there. They’re where they always were.

Installed it with Homebrew? For step 1, `brew uninstall --cask tunnel` in Terminal does the same.

> Only want to start again? Quit Tunnel, and remove the two folders but not the app.

= The details | How updates are checked, and what’s in those folders.

## How Tunnel knows an update is real

Every version carries a signature made with a key that only Tunnel’s maker has. The app checks it before anything is put in place. A version that somebody else made, or changed on the way, isn’t installed.

The updating itself is done by [Sparkle](https://sparkle-project.org), which many Mac apps use. Tunnel reads a list of versions on its page at GitHub, about once a day. Nothing about you or your Mac goes with it.

## What’s in the folders

| Folder | What’s in it |
| `Application Support/app.tunnel.Tunnel` | The library and its spare copy, subtitles made on this Mac, artwork you chose |
| `Caches/app.tunnel.Tunnel` | Posters, previews, sound fingerprints. Tunnel makes or fetches these again when they’re gone |

Settings, places and My List are kept where macOS keeps every app’s settings: `~/Library/Preferences/app.tunnel.Tunnel.plist`. Passwords for servers are in your keychain, under Tunnel.

## The spare copy of your library

Once a day Tunnel keeps a copy of its library beside it. If the library’s file is ever damaged, by a full disk for instance, Tunnel puts the copy in its place and tells you.

## If you use Homebrew

[One line](../../install/#homebrew) installs Tunnel. After that Tunnel updates itself, as it does for everybody. There’s nothing to upgrade by hand.

## Older versions

Every version is on [GitHub](https://github.com/siddharthrath1999/Tunnel/releases), with its checksum. To go back, switch off [[Download new versions automatically]] first, then put the older one into Applications.

= If something isn’t right

? The update doesn’t go in.
Tunnel has to be in Applications, not still in the disk image it came in. Drag it there, open it, and look again.

? macOS asks about Tunnel again after an update.
It shouldn’t when Tunnel updates itself. If you downloaded it by hand, go through [the step from the first time](../../install/) once more.

? I use a very old version.
Betas 1 to 5 couldn’t update themselves. [Download Tunnel](../../install/) once more and replace the old one. Your library stays.
