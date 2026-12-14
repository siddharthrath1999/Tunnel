#!/bin/bash
# Makes testdata/subs for the subtitle checks (TUNNEL_PROBE=subtitles and =subtitles-make),
# from prototype 7's spoken film: a two-hour film with spoken lines, its true subtitles,
# one copy 2.4 s early and one timed for a 25 fps release. (Make those first with
#   swift run -c release --package-path prototypes/p7-features P7Features make-clips)
#   testdata/subs/Spoken Word.mkv       a link to the film
#   testdata/subs/Spoken Word.en.srt    the early copy, beside it, as people keep subtitles
#   testdata/subs/Short Talk.mkv        the film's first 75 seconds, for making subtitles quickly
#   testdata/subs/Quiet Words.mkv       the same 75 seconds, its sound marked English, with Spanish
#                                       subtitles inside it (written below, one sentence over two
#                                       lines), for translating subtitles (TUNNEL_PROBE=subtitles-translate)
# Made on the Mac with Homebrew's ffmpeg: no downloads.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
P7="$ROOT/testdata/p7"
OUT="$ROOT/testdata/subs"
FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
[ -f "$P7/p7-film.mkv" ] || { echo "Make prototype 7's clips first (see this script's header)." >&2; exit 1; }
mkdir -p "$OUT"
ln -sfn "../p7/p7-film.mkv" "$OUT/Spoken Word.mkv"
cp "$P7/p7-film-download-early.srt" "$OUT/Spoken Word.en.srt"
"$FFMPEG" -nostdin -hide_banner -loglevel error -y -i "$P7/p7-film.mkv" -t 75 -c copy "$OUT/Short Talk.mkv"
mkdir -p "$OUT/source"
cat > "$OUT/source/quiet-words.es.srt" <<'SRT'
1
00:00:03,000 --> 00:00:05,402
Me debes una explicación y un abrigo nuevo.

2
00:00:08,027 --> 00:00:10,555
El mercado vende las mejores manzanas del condado.

3
00:00:12,472 --> 00:00:15,112
Esperemos hasta la mañana antes de decidir.

4
00:00:18,275 --> 00:00:20,117
Gracias por quedarte conmigo esta noche.

5
00:00:20,574 --> 00:00:23,006
Otra vez dejé el paraguas en el teatro.

6
00:00:26,125 --> 00:00:28,390
Hay siete nombres grabados en la campana.

7
00:00:30,094 --> 00:00:32,314
La radio captó una voz anoche.

8
00:00:32,937 --> 00:00:35,306
Esta es la última fotografía del pueblo viejo.

9
00:00:37,029 --> 00:00:38,300
No estamos perdidos,

10
00:00:38,400 --> 00:00:39,917
solo vamos por el camino largo.

11
00:00:40,777 --> 00:00:42,880
Voy a necesitar mucho más café.

12
00:00:45,087 --> 00:00:47,518
Otra vez dejé el paraguas en el teatro.

13
00:00:50,663 --> 00:00:52,977
El huerto se inundó el año en que naciste.

14
00:00:54,268 --> 00:00:56,451
Deberíamos separarnos y buscar en el ala este.

15
00:00:59,234 --> 00:01:01,229
Alguien ha estado leyendo mis cuadernos.

16
00:01:04,135 --> 00:01:05,909
Encontré la carta debajo del suelo de madera.

17
00:01:07,669 --> 00:01:09,886
El viejo molino todavía gira cuando el río está alto.

18
00:01:11,981 --> 00:01:13,755
Encontré la carta debajo del suelo de madera.
SRT
"$FFMPEG" -nostdin -hide_banner -loglevel error -y -i "$OUT/Short Talk.mkv" -i "$OUT/source/quiet-words.es.srt" \
    -map 0:v -map 0:a -map 1:0 -c copy -metadata:s:a:0 language=eng -metadata:s:s:0 language=spa "$OUT/Quiet Words.mkv"
echo "made the subtitle test films in $OUT"
