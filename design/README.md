# Design

Tunnel's design work. Each round is a design canvas: one `canvas.json` index plus one `.dc.html` file per board, under `round-N/project/`.

## Round 1 (December 2026): approved

- **Brand:** the name story, the mark, colours (dark, with one warm accent called Lamp), type and tone of voice, and three app icon directions.
- **Key screens:** home, film and show pages; the player with Skip Intro; the audio and subtitles menu; Up Next at the credits; a drive that isn't connected; a drive pulled out mid-film; a file that won't play; no internet; first run.
- **Player prototype:** a clickable player.

Approved as decision D25: dark, cinematic and Mac-native, with a clean, effortless player. That means just the film, one thin timeline with the time left, one row of plain white icons with the title in the middle, and Skip Intro or Up Next always in the same bottom-right spot. The app icon direction is still open.

The canvas itself is a private Claude artifact linked from the project's Notion. Every film title, name and artwork in it is invented.

## Round 2 (December 2026): the logo, A chosen (D29)

Four hand-drawn directions for Tunnel's mark, following decision D27: one imperfect pen line drawing a tunnel toward a warm light. Each draws itself when Tunnel opens, and its light breathes while something loads. Each board shows the mark drawing itself, in the Dock from 128 down to 16 pixels, in greyscale for Notion, next to the name for GitHub, and while loading.

- **A · One line in** (recommended): one pen line draws three arches, a tunnel getting deeper, ending at the light.
- **B · The open door:** one bold arch with dawn coming through it.
- **C · The lit T:** Tunnel's T, its stem a doorway full of light.
- **D · Into the light:** a spiral winding into a warm centre.

`round-2/source/` holds the hand-placed lines and the brush that draws them.

The owner chose A. It is the app icon, draws itself on the welcome window, and breathes while a film loads. The name is written by the same hand, with the same pen, and `brand/` holds the files made from both: the name and mark together for light and dark pages (they draw themselves once, and show finished for anyone who turns motion off), the mark and the drawing name in Notion's greys, and the picture GitHub shows when the page is shared.

For small sizes, such as the website's top bar, `round-2/source/lockup_small.py` draws the name and mark again with a thicker pen, looser letters and more space between them, so they still read at 32 pixels high: `brand/tunnel-small-on-dark.svg`.

## Round 3 (December 2026): the website, approved and built (D37)

The website, redrawn after the owner's notes: say "video player" at a glance, no film twice, real films instead of made-up ones, a Mac on the Download button, GitHub's mark, and more depth and calmer motion.

- **The first screen:** a small "Free video player for Mac" label, "video player" picked out in the words below, Download for Mac with a Mac drawn in Tunnel's own pen, Source on GitHub, and the player rising onto the first screen, playing Spring, with the film's own light glowing around it. The film's name sits under it, the way a gallery names a picture. Its Tweaks try a second headline.
- **The player, up close:** a different film, Charge, with the preview gliding along the timeline.
- **A reel of real films:** short clips of Blender Studio's open films. The one in focus plays sharp, the others sit back softly blurred, and each is named underneath.
- **Skip Intro and Up Next:** Up Next on Caminandes, a real series. Skip Intro stays on our own made-up show: the open films have no shared intro for Tunnel to find.
- **Every screen, with depth:** Home, Films, a show's page and the Audio and Subtitles panel, layered in space, each coming into focus in turn.
- **The small things:** three drawn Macs for the button (no Apple logo: Apple keeps it for itself and its licensed partners), GitHub's mark as GitHub allows it, and how things move.

The films are Blender Studio's open films (© Blender Foundation, Creative Commons Attribution), fetched by `scripts/fetch-open-films.sh`; `round-3/clips.md` says where each clip was cut. The app's screens show our made-up demo library.

After round 3 the owner asked for more, and for it to be built straight away rather than drawn first. The website now opens with "The video player your films deserve", shows Apple's logo on Download and the formats' own logos (the owner's choice, D38; their owners are named in the footer and `LEGAL.md`), puts each focused film's format over it, and adds a list of every format, where your films can live, and a grid of everything else Tunnel does.

The owner then found the website's player didn't look like Tunnel's, and saw it shake and flicker. Every picture of the player is now a clip the app draws itself over the open films (`scripts/make-player-clips.sh`, and `scripts/make-loops.sh` for the subtitle scenes); nothing on the page moves with the scroll or blurs a playing film; and each film's format tag is true (Charge is now the 4K file).
