#!/usr/bin/env python3
"""Writes the .idx that goes with a .sub (a program stream of DVD subtitles), for test clips.
usage: vobsub-index.py FILE.sub WIDTHxHEIGHT LANGUAGE...   (one language per stream, in order)"""
import sys

path, size, languages = sys.argv[1], sys.argv[2], sys.argv[3:]
data = open(path, "rb").read()
found = {i: [] for i in range(len(languages))}
pack = at = 0
while at + 14 <= len(data):
    if data[at:at + 4] == b"\0\0\1\xba":
        pack, at = at, at + 14 + (data[at + 13] & 7)
        continue
    if data[at:at + 3] != b"\0\0\1" or data[at + 3] == 0xB9:
        break
    length = 6 + int.from_bytes(data[at + 4:at + 6], "big")
    if data[at + 3] == 0xBD and data[at + 7] & 0x80:  # the first piece of a picture has its time
        p = data[at + 9:at + 14]
        pts = (p[0] >> 1 & 7) << 30 | p[1] << 22 | (p[2] >> 1) << 15 | p[3] << 7 | p[4] >> 1
        found[data[at + 9 + data[at + 8]] - 0x20].append((pts // 90, pack))
    at += length
start = 0
print("# VobSub index file, v7 (do not modify this line!)")
print("size: " + size)
# The sixteen colours FFmpeg's encoder numbers its pictures by.
print("palette: 000000, 0000ff, 00ff00, ff0000, ffff00, ff00ff, 00ffff, ffffff, "
      "808000, 8080ff, 800080, 80ff80, 008080, ff8080, 555555, aaaaaa")
for i, language in enumerate(languages):
    print(f"\nid: {language}, index: {i}")
    for ms, position in found[i]:
        ms -= start
        print(f"timestamp: {ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02}:{ms % 1000:03}, filepos: {position:09x}")
