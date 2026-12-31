name: How to name files
group: Your library
title: How to name films and shows
search: How to name film and TV show files so posters are found (Mac)
line: Names that always work, and what Tunnel makes of the others.
lede: Tunnel reads a film’s name to find its poster and story. It copes with most names as they are. These always work.
also: rename filename naming convention metadata s01e02 episode numbering
about: File names that Tunnel for Mac always understands: films with a year, shows with S01E02, subtitles by language, and what it does with messy ones.
---
: For a film | Its title, then the year
: For an episode | The show, then S01E02
: Already a mess? | Try it first. Most are fine

film: guides/names | The page Needs a Look: three titles with hopeless names, each with Tunnel’s best guess, and a click says yes

## Names that always work

+ A film: title and year
The year tells apart two films with the same name. A folder of its own is nice, not needed.
tree:
Films/
  Northbound (2026)/
    Northbound (2026).mkv
  Paper Moons (2024).mp4

+ A show: seasons in folders
What matters is the S01E02 in the name. `1x02` works too.
tree:
Shows/
  The Cartographers/
    Season 1/
      The Cartographers S01E01.mkv
      The Cartographers S01E02.mkv
    Season 2/

+ Subtitles: the film’s name again
Put the file beside the film, with the language’s letters at the end. Tunnel offers it by itself.
tree:
Northbound (2026)/
  Northbound (2026).mkv
  Northbound (2026).en.srt
  Northbound (2026).es.srt

+ When Tunnel isn’t sure
Those titles wait on a page called [[Needs a Look]], with Tunnel’s best guess. Say yes, or search for the right one yourself.
picture: guides/names-1 | A guess on the page Needs a Look, with the pointer on Yes

## Good to know

- **Extra words don’t matter.** Tunnel skips words like 1080p, BluRay or a group’s name in brackets.
- **Your own poster.** Put `poster.jpg` in the film’s folder, and `fanart.jpg` for the wide picture. They come before anything from the web.
- **NFO files.** If another app wrote `.nfo` files beside your films, Tunnel reads their titles and stories.
- **A year in the title is fine.** Harbour 2077 finds its film, whether or not the file says when it was made.
- **Renaming is safe.** Tunnel notices, and keeps your place in the film.

= The details | Every pattern Tunnel reads.

## Episodes

| In the name | Read as |
| `Show S01E02` | Season 1, episode 2 |
| `Show 1x02` | The same |
| `Show S01E02E03` or `S01E02-E03` | Two episodes in one file, shown as the first |
| `Show - 02` | Episode 2, as anime is often named |
| `Show Ep 02` or `Episode 2` | Episode 2. The season comes from the folder |
| `03 - Low Tide` in `Season 2` | Season 2, episode 3 |

Season folders may be called Season 1, S1, or the word for it in German, Spanish, Portuguese or Italian. If the file doesn’t say the show’s name, the folder above does.

## Films

The title is what comes before the year. If there’s no year, it’s what comes before the first word about quality. If a tidy folder holds an untidy file, the folder wins:

`Northbound (2026)/nb.x265.mkv`

Some titles have a year in them. Three things help Tunnel tell which year is which:

- With two years in a name, the last one is when the film was made: `Paper Queen 1984 2020`.
- A year still to come is always part of the title: `Harbour 2077`.
- With one year and no brackets, Tunnel looks for a film from that year first, then for one with the year in its title: `Paper Queen 1984`. Shows work the same way.

Brackets settle it: a year in brackets is always when it was made.

## What’s skipped

Quality, source and sound (`2160p`, `BluRay`, `DTS`), editions, languages, a group’s name in brackets, web addresses, and names of services at the end.

## Subtitles

After the film’s name comes the language, as letters or in English: `.en`, `.eng`, `.English`. Then, if it applies, `.forced` for the lines in a foreign language only, or `.sdh` for the deaf.

`Northbound (2026).en.sdh.srt`

## Films in two files

`CD1` and `CD2`, or `Part 1` and `Part 2` at the end, are two parts of one film, not two versions of it.

= If something isn’t right

? A film has the wrong poster.
Control-click it and choose [[Fix the Match…]], then pick the right one. Tunnel remembers it.

? Two versions of one film?
Keep both, with the same title and year. They become [one title with a small menu](../versions/).

? It’s something else.
Look at [Something’s wrong](../trouble/). It has more to try, and says how to reach us.
