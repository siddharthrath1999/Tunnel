name: Skip Intro, Credits and Up Next
group: Watching
title: Skip Intro, Credits and Up Next
search: Skip intros and credits in your own films and shows on a Mac
line: Past the intro, past the credits, on to the next one.
lede: One button takes you past the opening, on to the next episode or out of the credits. It always waits in the same corner.
also: autoplay binge recap opening credits next episode post-credits
about: How Tunnel skips intros, recaps and credits in your own films and shows on a Mac, how Up Next works, and how it finds the right moment by itself.
---
film: skip | A map unfolds as an episode begins. The pointer clicks Skip Intro at the bottom right, and the story starts

## Skip an intro or a recap

When an episode’s opening starts, [[Skip Intro]] comes up at the bottom right. Click it, or press {Return}.

If an episode begins with a look back and its file says where, you get [[Skip Recap]] first.

> The first time you play an episode, the button may take some seconds. Tunnel is [listening for the opening](#how-listening-works). From then on it knows.

## Go on to the next episode

film: next | The credits roll. At the bottom right, Next episode fills up slowly, with Watch credits beside it | Caminandes 2: Gran Dillama · [Blender Studio](https://studio.blender.org)

When the credits start, the next episode is offered in the same corner.

- **Do nothing,** and it starts by itself after ten seconds.
- **[[Next episode]]** or {Return} goes there at once.
- **[[Watch credits]]** lets this one play to its very end, so you never miss a last scene.

## Skip a film’s credits

film: credits | A film’s credits. A line says there’s one more scene to come, and the pointer clicks Skip to Scene | Tears of Steel · [Blender Studio](https://studio.blender.org)

Films have a button too. When another scene is still to come, Tunnel tells you, and [[Skip to Scene]] takes you right there. Otherwise [[Skip Credits]] closes the film and ticks it as watched.

The button steps aside after a moment. Move the pointer, and it’s back.

## Let it happen by itself

Open [[Tunnel › Settings › Playback]] and look under Episodes.

picture: settings-episodes | Settings: Skip intros and recaps automatically, Play the next episode automatically, and Count down for 5, 10, 15 or 20 seconds

| Setting | What it does | At first |
| Skip intros and recaps automatically | Jumps past them, and a small note says so | Off |
| Play the next episode automatically | Counts down at the credits. When it’s off, the offer waits for your click | On |
| Count down for | 5, 10, 15 or 20 seconds | 10 seconds |
| Find missing intros with IntroDB | [Fills the gaps](#introdb-for-the-gaps) with a list made by viewers | Off |

## Help Tunnel find them

- **Keep a season together,** in one folder. Tunnel finds an intro by comparing episodes, so it needs two at least.
- **Number the episodes,** like `Harbour Lights S01E02.mkv`. More in [How to name files](../names/).

That’s all. There’s no account, and nothing to switch on.

= The details | How it works, for when you want to know.

## Where the times come from

Tunnel asks four sources, the surest first. For each part it takes the first answer.

| Source | What it knows | What you get |
| 1. The file’s chapters | The recap, the intro and the credits, if somebody named them | A button, or skips by itself if you like |
| 2. Listening | The intro and the credits that a season shares | A button, or skips by itself if you like |
| 3. Looking | Where a film’s credits start, and the scenes after them | A button |
| 4. IntroDB’s list | What’s still missing, if you switched it on | Only ever a button |

Chapters count when their name says what they are: `Intro`, `Opening`, `OP`, `Previously on`, `Recap`, `Credits`, `Ending`, `ED` or `Outro`. A name like `Chapter 3` says nothing.

## How listening works

art: tune | Three episodes begin in their own way. The stretch of sound they share, in amber, is the intro, wherever it comes.

Tunnel turns the sound of an episode’s opening into a row of tiny fingerprints, twenty for every second. Then it looks for a stretch that another episode of the season has too.

- **What it hears:** the first quarter of an episode and its last fifth, at most ten minutes of each.
- **What counts:** a shared stretch of 15 seconds to 2 minutes.
- **How it makes sure:** the nearest episode gives the button its first times. Others follow, until two agree to within a second and a half.
- **How it stays out of the way:** the film you’re watching comes first. When it runs short of what it needs, listening waits.
- **What it keeps:** the fingerprints and the times, on your Mac. So an episode is listened to only once.

In a real episode we timed, played for the first time, the button was ready after 14 seconds.

## How a film’s credits are found

A film has no other episodes to compare. So while it plays, Tunnel looks at one picture every few seconds from its last part, and your Mac tells it where there’s writing. Where writing fills most of the pictures and hardly a scene follows, the credits have begun. A longer stretch of film after that is a scene to come.

The reading is done by the text recognition that’s built into macOS. No picture leaves your Mac.

It can be late, and in the films we tried it was never early: up to 3 seconds late in three open films, and 40 in one whose credits start as single names over the picture.

## IntroDB, for the gaps

[IntroDB](https://introdb.app) is a free list of intros and credits, made by viewers. When Tunnel can’t find an intro itself, the show’s page asks you once whether to use it.

- **Nobody learns what you watch.** Tunnel fetches the whole list, about 2 MB, at most once a week. It looks your episode up on your Mac.
- **It never skips by itself.** Most times come from one person, so the last word is yours.
- **It goes by the show’s number on IMDb,** which Tunnel gets along with posters and details from the internet.
- **Switch it off,** and the list is deleted.

Contains data from IntroDB (introdb.app), available under the [ODbL](https://opendatacommons.org/licenses/odbl/1-0/).

## Films that aren’t on your Mac

| Where the film is | Chapters | Listening and looking |
| On this Mac, on a drive or a NAS | Yes | Yes |
| In the cloud, on a server or behind a link | Yes | No |

Listening means reading other episodes too. From far away, that would bring in films you never asked for. So Tunnel reads only the one you’re watching.

= If something isn’t right

? No button comes up.
Some episodes have no intro to find. If yours has one, check that another episode of the season is in the same folder, and that both names have numbers like `S01E02`. For a single episode, [IntroDB’s list](#introdb-for-the-gaps) can help.

? The button comes a little early or late.
A second or two can happen. If it’s further off, [tell us which show](https://github.com/siddharthrath1999/Tunnel/issues/new/choose): it helps us make listening better.

? The next episode isn’t offered.
Tunnel looks in the same folder for the next number. Check the names, and that the next season’s first episode is there too if this was the last one.

? I always want to see the credits.
Switch off [[Play the next episode automatically]] in [[Settings › Playback]]. The offer still comes, but it waits for you.
