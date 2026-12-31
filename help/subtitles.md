name: Subtitles
group: Watching
title: Subtitles
search: Subtitles in Tunnel for Mac: add files, sync them to the speech, change their look
line: Which ones show, how they look, and bringing them back in step.
lede: Tunnel finds them, remembers which ones you like, and puts them back in step when they run early or late.
also: captions closed cc srt ass ssa vtt sync delay offset out of sync font size colour color position forced sdh
about: How subtitles work in Tunnel for Mac: choosing a track, adding a file, syncing subtitles to the speech, their font, size and place, and which formats play.
---
## Switch them on

picture: panel-subtitles | The Audio and Subtitles panel over a film: sound on the left, subtitles on the right

Click the speech bubble in the bar, and pick a language. {C} switches them off and on again.

Tunnel remembers your choice for that film. In a show, it’s for all the episodes.

Missed only one line? {W} plays the last ten seconds again, with subtitles for just that moment.

## Add a file

Put the file beside the film with the same name, and Tunnel finds it by itself:

`Northbound (2026).mkv`
`Northbound (2026).en.srt`

Is it somewhere else? Choose [[Add a Subtitle File…]] in the panel. Tunnel remembers it for that film.

## Bring them back in step

film: player/sync | Subtitles come 2.4 seconds early. One click on Sync to the Speech, and they’re in time with the voices

When the words come before or after the voices, choose [[Sync to the Speech]]. Tunnel listens to the film, finds where people talk, and moves the subtitles there. It tells you how far, and remembers it.

There’s nothing to set. It also mends files that drift further and further off, because they were made for a version that runs a little faster.

## Make them look right

Choose [[Font, Size and Position…]] in the panel, or open [[Settings › Subtitles]]. The film changes while you choose.

picture: settings-look | Settings for how subtitles look, with an example over a film

| Setting | To choose from |
| Font | Every font on your Mac, those that read well first |
| Size | Small, Standard, Large, Largest |
| Colour | White, cream, grey, yellow, green, blue, or any other |
| Edge | Outline, Thick, Shadow, None |
| Box behind | None, See-through, Solid |
| Height | From the bottom edge to the middle |

## None in your language?

Then your Mac can make them, from the film’s other subtitles or by listening. [Make and translate subtitles](../make-subtitles/) shows how.

= The details | Which ones come up by themselves, and which kinds there are.

## Which subtitles show at first

[[Settings › Subtitles › Show subtitles]] decides, until you pick something in a film.

- **Automatic** shows them when the film asks for them, for example where somebody speaks another language. It also shows them when the sound isn’t in your language.
- **Off** shows none.
- **A language** shows that one wherever a film has it.

With [[Prefer subtitles for the deaf (SDH)]] on, Tunnel takes the ones that also say who’s speaking and what can be heard.

## The kinds it plays

| Kind | In the film | As a file beside it |
| SRT, WebVTT | Yes | `.srt` `.vtt` |
| ASS and SSA, styled | Yes, exactly as they were made | `.ass` `.ssa` |
| Blu-ray (PGS) | Yes | `.sup` |
| DVD (VobSub) | Yes | `.idx` with its `.sub` |
| TV broadcasts (DVB), DivX (XSUB) | Yes | No |

Your own look goes for plain text. Styled subtitles and a disc’s keep the look their makers gave them, signs and songs included.

## Names Tunnel understands

What stands between the film’s name and the ending says what the file is:

| Name | Tunnel shows it as |
| `Film.srt` | A file beside the film |
| `Film.en.srt` | English |
| `Film.English.forced.srt` | English, only for the parts in another language |

If you have a film in two versions, name each file after the version it’s for: they can differ by a second or two.

## How syncing works

Tunnel goes through the soundtrack once and notes, for every hundredth of a second, whether somebody speaks. Then it tries the subtitles against that at every shift of up to ten minutes, and at every usual picture rate, and takes the one place where they fit clearly best. A film of two hours takes some seconds.

If nothing fits clearly, it says so and changes nothing. That happens when a file belongs to another cut of the film, or when advertisements were cut out of it: one shift can’t mend that. A few lines alone aren’t enough either, it needs three.

It works for files. Subtitles inside the film were timed with it already.

= If something isn’t right

? The subtitles I added don’t show in the list.
Check that the name begins exactly like the film’s, and that the ending is one from the table above. A DVD’s `.sub` needs its `.idx` beside it.

? Sync to the Speech is greyed out.
It’s only there for a subtitle file, and only while that file is showing. Pick the file in the list first.

? Tunnel says they don’t seem to match.
Then the file is most likely for another version of the film. Look for one made for yours, or let your Mac [make them](../make-subtitles/).

? The letters look strange.
The file was saved in an old way of writing letters. Tunnel reads the usual ones, UTF-8 and UTF-16, and the old one for Western Europe. For others, such as old Russian, Greek or Arabic files, open the file in a text editor that can choose, such as LibreOffice, and save it as UTF-8.

? Changing the font does nothing.
The subtitles are styled ones or a disc’s, which keep their own look. If the film has plain ones too, pick those.
