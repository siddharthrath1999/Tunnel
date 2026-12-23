#!/usr/bin/env python3
"""Writes a small MPEG transport stream whose H.264 pictures are stored the way many TV
channels send them: as two separate fields, each its own coded picture (PAFF). No free encoder
makes these, so this writes the simplest ones there are: every block's pixels as they are
(I_PCM). Usage: field-stream.py OUT.ts [seconds]"""
import sys

WIDTH, HEIGHT, RATE, GROUP = 320, 192, 25, 25


class Bits:
    def __init__(self):
        self.out, self.value, self.count = bytearray(), 0, 0

    def u(self, n, value):
        for i in range(n - 1, -1, -1):
            self.value = self.value << 1 | (value >> i & 1)
            self.count += 1
            if self.count == 8:
                self.out.append(self.value)
                self.value = self.count = 0

    def ue(self, value):
        n = (value + 1).bit_length()
        self.u(2 * n - 1, value + 1)

    def align(self):
        while self.count:
            self.u(1, 0)

    def end(self):
        self.u(1, 1)
        self.align()
        return bytes(self.out)


def unit(header, body):
    out, zeros = bytearray([0, 0, 0, 1, header]), 0
    for b in body:
        if zeros == 2 and b <= 3:
            out.append(3)
            zeros = 0
        out.append(b)
        zeros = zeros + 1 if b == 0 else 0
    return bytes(out)


def sps():
    b = Bits()
    b.u(8, 77), b.u(8, 0), b.u(8, 40)  # Main profile, level 4
    b.ue(0), b.ue(0), b.ue(0), b.ue(4)  # id, 4-bit frame numbers, order in the slices, 8 bits of it
    b.ue(1), b.u(1, 0), b.ue(WIDTH // 16 - 1), b.ue(HEIGHT // 32 - 1)
    b.u(1, 0), b.u(1, 0), b.u(1, 1)  # fields allowed, but not mixed within a picture
    b.u(1, 0), b.u(1, 0)  # no cropping, nothing on how to show it
    return unit(0x67, b.end())


def pps():
    b = Bits()
    b.ue(0), b.ue(0), b.u(1, 0), b.u(1, 0), b.ue(0), b.ue(0), b.ue(0)
    b.u(1, 0), b.u(2, 0), b.ue(0), b.ue(0), b.ue(0), b.u(1, 1), b.u(1, 0), b.u(1, 0)
    return unit(0x68, b.end())


def field(frame, bottom):
    first, place = frame % GROUP == 0 and not bottom, frame % GROUP
    b = Bits()
    b.ue(0), b.ue(7), b.ue(0), b.u(4, place % 16), b.u(1, 1), b.u(1, bottom)
    if first:
        b.ue(frame // GROUP % 2)
    b.u(8, (2 * place + bottom) % 256)
    b.u(2, 0) if first else b.u(1, 0)
    b.ue(0), b.ue(1)  # same quality everywhere, no smoothing
    # A bright bar crossing a slope: each field shows its own moment, as a TV camera's do.
    # Along the top, the film's time in 24ths of a second, as scripts/make-format-clips.sh marks it.
    moment, number = 2 * frame + bottom, frame * 24 // RATE
    for row in range(HEIGHT // 32):
        for column in range(WIDTH // 16):
            b.ue(25)  # I_PCM
            b.align()
            for y in range(16):
                line = 2 * (row * 16 + y) + bottom
                for x in range(16):
                    at = column * 16 + x
                    if line < 21:
                        b.out.append(235 if number >> column // 2 & 1 else 16)
                    else:
                        b.out.append(220 if (at - moment * 2) % WIDTH < 24 else 40 + (at + line) % 128)
            b.out += bytes([100 + column * 2 if row else 128]) * 64 + bytes([150 - row * 4 if row else 128]) * 64
    return unit(0x65 if first else 0x61, b.end())


def crc(data):
    c = 0xFFFFFFFF
    for byte in data:
        c ^= byte << 24
        for _ in range(8):
            c = (c << 1 ^ 0x04C11DB7 if c & 0x80000000 else c << 1) & 0xFFFFFFFF
    return c.to_bytes(4, "big")


class Stream:
    def __init__(self, path):
        self.file, self.counters = open(path, "wb"), {}

    def packets(self, pid, payload, clock=None, key=False):
        start = True
        while payload:
            n = self.counters[pid] = (self.counters.get(pid, -1) + 1) % 16
            extra = b""
            if start and clock is not None:
                extra = bytes([0x10 | (0x40 if key else 0)]) + (clock << 15 | 0x7E00).to_bytes(6, "big")
            room = 184 - (len(extra) + 1 if extra else 0)
            body, payload = payload[:room], payload[room:]
            if len(body) < room or extra:
                fill = room - len(body)
                if not extra and fill == 1:
                    extra = None
                elif not extra:
                    extra, fill = b"\0", fill - 2
                part = b"\0" if extra is None else bytes([len(extra) + fill]) + extra + b"\xff" * fill
                self.file.write(bytes([0x47, start << 6 | pid >> 8, pid & 255, 0x30 | n]) + part + body)
            else:
                self.file.write(bytes([0x47, start << 6 | pid >> 8, pid & 255, 0x10 | n]) + body)
            start = False

    def table(self, pid, body):
        body = body[:1] + (0xB000 | len(body) - 3 + 4).to_bytes(2, "big") + body[3:]
        data = b"\0" + body + crc(body)
        self.packets(pid, data + b"\xff" * (184 - len(data)))


def stamp(mark, time):
    return bytes([mark << 4 | (time >> 30 & 7) << 1 | 1, time >> 22 & 255, (time >> 15 & 127) << 1 | 1,
                  time >> 7 & 255, (time & 127) << 1 | 1])


def main():
    out, seconds = Stream(sys.argv[1]), int(sys.argv[2]) if len(sys.argv) > 2 else 8
    head = b"\0\0\0\1\x09\x10"
    for frame in range(seconds * RATE):
        if frame % GROUP == 0:
            out.table(0, bytes([0, 0, 0, 0, 1, 0xC1, 0, 0, 0, 1, 0xF0, 0]))
            out.table(0x1000, bytes([2, 0, 0, 0, 1, 0xC1, 0, 0, 0xE1, 0, 0xF0, 0, 0x1B, 0xE1, 0, 0xF0, 0]))
        for bottom in (0, 1):
            time = 900_000 + 3600 * frame + 1800 * bottom
            key = frame % GROUP == 0 and not bottom
            data = head + (sps() + pps() if key else b"") + field(frame, bottom)
            out.packets(0x100, b"\0\0\1\xe0\0\0\x80\x80\x05" + stamp(2, time + 3600) + data, time, key)


main()
