name: A wrong or missing title
group: Your library
title: A wrong or missing title
search: Fix a wrong poster or a missing film in Tunnel’s library on a Mac
line: Put a wrong poster right in two clicks.
lede: Tunnel reads a file’s name and looks for the film. When it isn’t sure, it asks you. When it’s wrong, two clicks put it right.
also: metadata wrong identify unmatched missing tmdb imdb poster fix
about: Fix wrong posters, wrong films and missing titles in Tunnel for Mac: Needs a Look, Fix the Match and names that always work.
---
## When Tunnel isn’t sure

film: library/look | The page Needs a Look: files with hopeless names, each with Tunnel’s guess and a button that says yes

Some names say too little. Those films wait on a page called [[Needs a Look]], in the sidebar. It’s only there when something waits.

For each of them Tunnel has its best guess:

- **[[Yes, That’s It]]** puts it in its place. For a show that’s one click for all its episodes.
- **[[Something Else…]]** lets you look it up yourself.
- **[[Leave It]]** keeps the name as it is, with a picture from the film.

Clicked too fast? [[Undo]] is right there.

## When it has the wrong film

1. **Control-click the film** and choose [[Fix the Match…]]. It’s at the foot of the film’s page as well.
2. **Pick the right one.** If it isn’t there, type its title, with the year if you know it.

Poster, story and cast change at once. Tunnel remembers your choice, also when it learns to read names better one day.

## When a film isn’t there at all

Go through this in order:

1. **Is it under [[Needs a Look]]?** Look in the sidebar.
2. **Is it hidden among versions?** Two files with the same title and year are [one film with a small menu](../versions/).
3. **Is its folder in the library?** [[Settings › Folders]] shows them all. [[Look for New Films Now]] looks once more.
4. **Is it the right kind of file?** [These are the ones Tunnel takes](../add-films/#which-files-it-takes).
5. **Did you remove it?** [[Put Them Back]], in the same place, brings back everything you took out.

= The details | How a name becomes a film.

## Reading the name

Tunnel takes away what isn’t title: quality, source, sound, the group’s name in brackets, site names. What’s left is the title, and often a year. For an episode it looks for `S01E02` or `1x02`. When the name says nothing, the folder’s may.

`[BD] Paper.Moons.2024.1080p.x265-GRP.mkv`

becomes Paper Moons, 2024. More in [How to name files](../names/).

## Finding the film

With posters and details from the internet switched on, Tunnel asks TMDB for that title and year. It doesn’t simply take the first answer. It compares title and year, forgives a slip of the finger or a missing apostrophe, and looks at how well known a film is. If the year may belong to the title, it [asks for both together](../names/#films) too.

For shows that TMDB doesn’t know, it asks TVmaze, and AniList for anime. If nothing fits well enough, it asks you. A wrong poster is worse than none.

What goes out is a title and its year. Never a file’s name, never your folders.

## What your own files say goes first

If there’s an `.nfo` file beside the film, as Kodi, Jellyfin and Emby write them, its title, story and cast come before anything from the internet. The same goes for [your own artwork](../artwork/).

## Two more buttons in Fix the Match

- **[[Match Automatically]]** forgets your choice, and lets Tunnel look again.
- **[[Use No Match]]** takes only what the file itself says. Good for home videos.

= If something isn’t right

? TMDB knows no film called that.
Try its original title, or fewer words. Very new or very small films may not be there yet.

? The poster stayed when I changed the match.
A picture that lies beside the film always goes first, and so does one you chose yourself. [Change Artwork…](../artwork/) shows both.

? One show stands there twice.
Its folders have different names. Use [[Fix the Match…]] on both and pick the same show.
