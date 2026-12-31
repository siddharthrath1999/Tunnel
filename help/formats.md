name: What Tunnel plays
group: Good to know
title: What Tunnel plays
search: Video, audio and subtitle formats Tunnel plays on a Mac: MKV, HEVC, AV1, Dolby Vision, DTS
line: Files, picture, sound and subtitles, all listed.
lede: Almost any film file you own, as it is. There’s nothing to convert and nothing to install beside it.
also: codec codecs container mkv mp4 avi hevc h265 x265 h264 x264 av1 vp9 dts truehd flac unsupported iso dvd blu-ray bluray convert
about: Every file type, picture, sound and subtitle format Tunnel plays on Apple silicon Macs, including MKV, HEVC, AV1, Dolby Vision, TrueHD, DTS and PGS.
---
## In short

| You have | It plays |
| Files | MKV, MP4, MOV, M4V, WebM, AVI and DivX, WMV, MPG and VOB, FLV, TS and M2TS |
| Picture | H.264, HEVC, AV1 and VP9 up to 4K, and the old ones: MPEG-2, Xvid, DivX, Windows Media |
| HDR | HDR10, HLG and Dolby Vision. [More about HDR](../hdr/) |
| Sound | Dolby Digital, Dolby Digital Plus with Atmos, TrueHD, DTS and DTS-HD, FLAC, AAC, MP3 and more |
| Subtitles | SRT, ASS, SSA and WebVTT. Those of Blu-rays, DVDs and TV broadcasts too |

Not sure about a file? Drop it on Tunnel. If something in it can’t play, Tunnel says what, and plays the rest.

## Old recordings look better

film: player/tv | A TV recording with a line going across it: torn into stripes on one side, clean on the other | Caminandes 3: Llamigos · [Blender Studio](https://studio.blender.org), made into a TV recording for this

TV recordings and many DVDs store every picture as two halves. Shown as they are, things that move get stripes like a comb. Tunnel makes whole pictures out of them by itself.

= The details | Every format, and who decodes it.

## Picture

| Format | Who decodes it |
| H.264, HEVC | Your Mac’s media chip, in 8 and 10 bits |
| AV1 | The chip on M3 and later. On M1 and M2, Tunnel, with dav1d |
| VP9, VP8 | Tunnel, with FFmpeg |
| MPEG-1, MPEG-2 | Tunnel |
| Xvid, DivX (MPEG-4) | Tunnel |
| Windows Media, VC-1 | Tunnel |
| ProRes, Motion JPEG, Flash | Tunnel |

What the chip decodes takes very little power. The rest is work for the processor. For films in 1080p no Mac with Apple silicon breaks a sweat.

## Sound

| Format | How it plays |
| AAC, HE-AAC, Dolby Digital | Apple’s part of macOS plays it |
| Dolby Digital Plus | The same, with Dolby Atmos |
| Dolby TrueHD | Without loss, in up to 7.1. Atmos in it plays as 7.1 |
| DTS, DTS-HD | In up to 7.1. DTS:X in it plays as DTS-HD |
| FLAC, Apple Lossless, LPCM | Without loss |
| Opus, Vorbis, MP3, MP2, Windows Media | Yes |

Every speaker keeps its place. On stereo speakers, macOS folds surround sound down to two.

## Subtitles

In the film or in a file beside it: SRT, WebVTT, ASS and SSA with all their styling, Blu-ray (PGS) and DVD (VobSub). In the film also those of TV broadcasts (DVB) and DivX (XSUB). [All about subtitles](../subtitles/).

## Which files join the library

`mkv` `mp4` `m4v` `mov` `avi` `divx` `webm` `ts` `m2ts` `mts` `wmv` `asf` `mpg` `mpeg` `flv` `f4v`

`vob` files open one by one. They stay out of the library, because a DVD cuts a film into several.

## What it doesn’t play yet

- **Films with copy protection,** such as those from the iTunes Store or a shop-bought disc. Only the maker’s own player may open them.
- **Whole disc folders and images** (`BDMV`, `VIDEO_TS`, `.iso`). The `.m2ts` files inside a Blu-ray folder open one by one.
- **Live streams,** and pages you watch on.
- **RealMedia, OGM, 3GP, MXF** and a few more old kinds.

= If something isn’t right

? There’s sound but no picture.
Then a line over the player says which format it is. If there’s no such line, [tell us](https://github.com/siddharthrath1999/Tunnel/issues/new/choose): that shouldn’t happen.

? A big AV1 film isn’t smooth.
On M1 and M2 the processor has to do that work. Films in 4K with a lot of data can be too much for it while other apps are busy too.

? Can Tunnel convert films?
No. It plays them as they are, and never changes a file.
