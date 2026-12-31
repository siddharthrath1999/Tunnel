name: Versions and extras
group: Your library
title: Several versions of a film, and its extras
search: Several versions of one film, trailers and extras in a Mac film library
line: A film twice, its trailers and deleted scenes.
lede: Keep a film twice, its trailers and the films that follow it. Tunnel puts each where it belongs.
also: duplicates 4k 1080p extended directors director’s cut trailer bonus extras deleted scenes
about: Keep a 4K and a 1080p copy, a director’s cut, trailers and deleted scenes under one title in Tunnel for Mac: names, folders and which one plays.
---
: Two versions of a film | The same title and year
: Extras | A folder called Trailers, for one
: A film series | Tunnel finds it by itself

film: guides/versions | A film’s page: the menu beside Play lists its three versions, and further down is a row of trailers and deleted scenes

## Put them side by side

+ Two versions: the same title and year
They become one title, on one drive or on several. What comes after the year is yours to choose, like the quality or the cut.
tree:
Northbound (2026)/
  Northbound (2026) - 2160p HDR.mkv
  Northbound (2026) - 1080p.mkv
  Northbound (2026) - Extended Cut.mkv

+ Pick one beside Play
[[Play]] takes the one you were watching, or the best picture within reach. The small menu beside it has the others, and Tunnel remembers what you pick. Episodes work the same way.
picture: guides/versions-1 | The menu beside Play, with three versions of a film

+ Extras: a folder beside the film
Folders called Trailers, Behind the Scenes, Deleted Scenes, Featurettes, Interviews or Extras work. So does an ending in the name, like `-trailer` or `-deleted`.
tree:
Northbound (2026)/
  Northbound (2026).mkv
  Northbound (2026)-trailer.mkv
  Deleted Scenes/
    The Dinner.mkv
  Behind the Scenes/
    The Last Sleeper North.mkv

+ A series has its own page
With posters and details from the internet switched on, films of one series know each other. Click the series’ name on a film’s page. [[Play Next]] goes on where you are, and one quiet line says which films you don’t have. [More about series](../series/)
picture: guides/series-1 | The page of a film series, with its films in order and Play Next

+ Another poster, if you like
Click [[Change Artwork…]] at the foot of a film’s page. Pick one from TMDB or any picture on your Mac. The first one is always the original, so you can go back. [More about artwork](../artwork/)
picture: guides/artwork-1 | Change Artwork: the original poster and others to choose from

## Good to know

- **Subtitles belong to a file.** Two versions can differ by a second or two. Name each subtitle file after the version it’s for.
- **Your place in the film.** Copies of the same length share it. Cuts of different lengths each keep their own. Once you’ve watched one, the film counts as watched.
- **Your files stay as they are.** Tunnel moves, renames and deletes nothing, and a poster you choose isn’t written into your folders.
- **Series from NFO files.** If another app wrote the series into an `.nfo` file, Tunnel uses that, without the internet.

= The details | Which files belong together, and which one plays.

## When two files are one film

When title and year are the same. Or when TMDB knows both names as the same film, and their lengths are close. A 3D copy and a cut of another length count too. Films without a year stay apart.

A file that’s much shorter than the other, under half an hour, is taken for something that came with the film.

## Which one Play takes

1. The one you’re in the middle of.
2. The one you chose last.
3. The best picture among those that can play right now. If the 4K copy is on a drive in the drawer, it takes the one in the cloud.

Two files of the same length share your place in the film, so you can start on one and go on with the other.

## All the names for extras

| Folder | Or an ending |
| Trailers | `-trailer` |
| Behind the Scenes, Making Of | `-behindthescenes` |
| Deleted Scenes | `-deleted` |
| Featurettes | `-featurette` |
| Interviews | `-interview` |
| Bloopers, Outtakes, Gag Reel | Only as a folder |
| Extras, Bonus, Special Features | `-extra` |

These are the names Plex, Jellyfin, Kodi and Infuse use as well. The folder belongs inside the film’s own folder.

= If something isn’t right

? Two copies still show as two films.
Give both the same title and the same year. Without a year, Tunnel can’t be sure they’re one film.

? A trailer shows up as a film.
Put it in a folder called Trailers inside the film’s own folder, or end its name with `-trailer`.

? A film isn’t in its series.
It may be matched with the wrong film. Control-click it and choose [[Fix the Match…]].

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
