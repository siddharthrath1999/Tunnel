"""Tunnel's name, written by the same hand as the mark (direction A, D29).

Each letter is a few centre lines placed by hand, in the mark's own 100-point
units: the baseline at 80, the x-height at 50, the T and the l reaching 34-37.
The pen is the mark's pen (3.4 wide, the same landing and lift), so the name and
the mark read as one person's writing. A smooth curve runs through the points
(centripetal Catmull-Rom), then `gen.brush` turns it into a brush stroke.

    python3 name.py     writes names.json and a check sheet (name-sheet.png)
"""
import json, math, os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen
from sketch import A_LINE

PEN = 3.4

# Strokes per letter, in pen order; x from the letter's own left edge.
LETTERS = [
    ("T", 0, [[(0, 37.4), (7, 36.5), (15, 36.0), (21.5, 35.6), (26.5, 34.8)],
              [(13.4, 36.4), (13.2, 50), (13.4, 65), (13.7, 80.2)]]),
    ("u", 31, [[(0, 50.6), (0.2, 61), (0.7, 71.5), (3.2, 78.2), (7.8, 80.6), (12.4, 78.8), (15.1, 72.4), (16, 62), (16.2, 50.4)],
               [(16.3, 50.6), (16.4, 65), (16.7, 80.3)]]),
    ("n", 55, [[(0.1, 49.9), (0, 65), (0.3, 80.4)],
               [(0.4, 63), (1.6, 55.6), (4.8, 51.2), (9, 49.9), (13.1, 51.7), (15.5, 57.2), (16.1, 66), (16.4, 80.2)]]),
    ("n", 79, [[(0, 50.2), (0.2, 65.5), (0.2, 80.2)],
               [(0.3, 62.4), (1.8, 55.2), (5.1, 51), (9.2, 50), (13.3, 52), (15.4, 57.6), (15.9, 66.5), (16.1, 80.4)]]),
    ("e", 103, [[(1.6, 66.4), (6.4, 66.1), (11.4, 65.6), (15.8, 64.6), (15.3, 58.2), (12.4, 52.4), (8, 50.2), (3.5, 52.3),
                 (0.7, 58.4), (0.3, 66.4), (1.6, 73.8), (5.2, 78.9), (9.6, 80.6), (13.4, 79.4), (16.2, 76.4)]]),
    ("l", 126, [[(0.6, 34.2), (0.4, 50), (0.5, 66), (1.1, 75.2), (3.6, 79.6), (7.4, 80.3)]]),
]
WIDTH = 134   # the name's advance, in its own units
GAP = 15      # between the mark's line (which ends at x 82) and the T in a lockup
NAME_SCALE = 0.8  # the name beside the mark: letters at 0.8, the pen unchanged


def centripetal(points, per=18):
    """A smooth line through the points (centripetal Catmull-Rom: no loops at corners)."""
    p = list(points)
    p = [(2 * p[0][0] - p[1][0], 2 * p[0][1] - p[1][1])] + p + [(2 * p[-1][0] - p[-2][0], 2 * p[-1][1] - p[-2][1])]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        t0 = 0.0
        t1 = t0 + max(1e-6, math.dist(p0, p1)) ** 0.5
        t2 = t1 + max(1e-6, math.dist(p1, p2)) ** 0.5
        t3 = t2 + max(1e-6, math.dist(p2, p3)) ** 0.5
        last = i == len(p) - 3
        for k in range(per + (1 if last else 0)):
            t = t1 + (t2 - t1) * k / per
            def mix(a, b, ta, tb):
                u = (t - ta) / (tb - ta)
                return (a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u)
            a1, a2, a3 = mix(p0, p1, t0, t1), mix(p1, p2, t1, t2), mix(p2, p3, t2, t3)
            b1, b2 = mix(a1, a2, t0, t2), mix(a2, a3, t1, t3)
            out.append(mix(b1, b2, t1, t2))
    return out


def strokes(x0=0.0, y0=0.0, scale=1.0, letters=1.0):
    """The name's strokes: (outline path, centre line points, length), in pen order.
    `letters` sizes the letters around the baseline (y 80) while the pen stays `scale` wide."""
    out = []
    seed = 11
    for _, dx, letter in LETTERS:
        for line in letter:
            pts = centripetal([(x0 + (dx * letters + x * letters) * scale, y0 + (80 - (80 - y) * letters) * scale) for x, y in line])
            run = sum(math.dist(a, b) for a, b in zip(pts, pts[1:])) / scale
            # the mark's wobble per length of line, so short letters don't get lumpy
            d, length = gen.brush(pts, PEN * scale, seed=seed, land=0.08, land_from=0.6, down=0.16, lift=0.14, lift_to=0.62,
                                  waver=0.05, drift_k=0.08, cycles=run / 160, step=1.0 * scale)
            out.append((d, pts, length))
            seed += 1
    return out


def mark(scale=1.0, x0=0.0, y0=0.0):
    """Direction A's line at the same scale (for lockups and checks)."""
    pts = [(x0 + x * scale, y0 + y * scale) for x, y in gen.polyline(A_LINE)]
    d, length = gen.brush(pts, PEN * scale, seed=1, land=0.018, down=0.2, lift=0.08, lift_to=0.45, step=1.15 * scale)
    return d, pts, length


def check_sheet(path):
    glow = ('<radialGradient id="g"><stop offset="0" stop-color="#FFF4DD"/><stop offset="0.38" stop-color="#FFB54A" stop-opacity="0.95"/>'
            '<stop offset="1" stop-color="#FFB54A" stop-opacity="0"/></radialGradient>')
    body = ['<rect width="1500" height="1500" fill="#0B0B0E"/><rect y="750" width="1500" height="750" fill="#FFFFFF"/>']
    for top, ink in ((0, "#F2E8D8"), (750, "#2A2622")):
        s = 5.2
        md, _, _ = mark(s, 40, top - 20)
        body.append(f'<circle cx="{40 + 50 * s:.1f}" cy="{top - 20 + 71 * s:.1f}" r="{11 * s:.1f}" fill="url(#g)"/><path d="{md}" fill="{ink}"/>')
        for d, _, _ in strokes(40 + (82 + GAP) * s, top - 20, s, NAME_SCALE):
            body.append(f'<path d="{d}" fill="{ink}"/>')
        # small sizes: the lockup about 64 and 32 pixels tall, the name alone about 24 and 16
        x = 50
        for h in (64, 32):
            sc = h / 64
            md, _, _ = mark(sc, x, top + 560 - 18 * sc)
            body.append(f'<circle cx="{x + 50 * sc:.1f}" cy="{top + 560 - 18 * sc + 71 * sc:.1f}" r="{11 * sc:.1f}" fill="url(#g)"/><path d="{md}" fill="{ink}"/>')
            for d, _, _ in strokes(x + (82 + GAP) * sc, top + 560 - 18 * sc, sc, NAME_SCALE):
                body.append(f'<path d="{d}" fill="{ink}"/>')
            x += (82 + GAP + WIDTH * NAME_SCALE) * sc + 80
        for h in (24, 16):
            sc = h / 46
            for d, _, _ in strokes(x, top + 600 - 34 * sc, sc):
                body.append(f'<path d="{d}" fill="{ink}"/>')
            x += WIDTH * sc + 60
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="1500" height="1500" viewBox="0 0 1500 1500"><defs>{glow}</defs>{"".join(body)}</svg>'
    open(path, "w").write(svg)
    subprocess.run(["qlmanage", "-t", "-s", "1500", "-o", os.path.dirname(path), path], capture_output=True)


if __name__ == "__main__":
    out = os.environ.get("NAME_SHEET_DIR", HERE)
    check_sheet(os.path.join(out, "name-sheet.svg"))
    json.dump([(d, round(L, 1)) for d, _, L in strokes()], open(os.path.join(HERE, "names.json"), "w"))
    print("strokes:", len(strokes()), "sheet:", os.path.join(out, "name-sheet.svg.png"))
