"""The lockup for small sizes, such as the website's top bar (about 34 pixels tall).

At that size the everyday lockup's name is only about 8 pixels high, with a pen under
1.5 pixels, so it reads as cramped. This one is written by the same hand from the same
lines, the way a type designer makes a caption size: the name larger beside the mark
(1.08 instead of 0.8), its letters a little further apart, and the pen a little heavier
(4.4 instead of 3.4) for the mark and the name alike.

    python3 lockup_small.py    writes design/brand/tunnel-small-on-dark.svg
"""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen
import name
from sketch import A_LINE

OUT = os.path.normpath(os.path.join(HERE, "../../brand/tunnel-small-on-dark.svg"))
CREAM, LAMP, CORE = "#F2E8D8", "#FFB54A", "#FFF4DD"
PEN = 4.4       # the everyday lockup's 3.4, heavier for small sizes
LETTERS = 1.08  # the name's size beside the mark (the everyday lockup's 0.8)
TRACK = 1.1     # a little more room between the letters
GAP = 14        # between the mark's line (which ends at x 82) and the T
f = lambda v: f"{v:.2f}".rstrip("0").rstrip(".")


def letters(x0):
    out, seed = [], 11
    for _, dx, letter in name.LETTERS:
        for line in letter:
            pts = name.centripetal([(x0 + dx * LETTERS * TRACK + x * LETTERS, 80 - (80 - y) * LETTERS) for x, y in line])
            run = sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))
            d, _ = gen.brush(pts, PEN, seed=seed, land=0.08, land_from=0.6, down=0.16, lift=0.14, lift_to=0.62,
                             waver=0.05, drift_k=0.08, cycles=run / 160, step=1.0)
            out.append((d, pts))
            seed += 1
    return out


def main():
    mark_pts = list(gen.polyline(A_LINE))
    mark_d, _ = gen.brush(mark_pts, PEN, seed=1, land=0.018, down=0.2, lift=0.08, lift_to=0.45, step=1.15)
    words = letters(82 + GAP)
    xs = [x for _, pts in words for x, _ in pts] + [x for x, _ in mark_pts]
    ys = [y for _, pts in words for _, y in pts] + [y for _, y in mark_pts]
    pad = PEN / 2 + 2
    x, y = min(xs) - pad, min(ys) - pad
    w, h = max(xs) + pad - x, max(ys) + pad - y
    ink = "".join(f'<path d="{d}"/>' for d, _ in words)
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{f(x)} {f(y)} {f(w)} {f(h)}" width="{f(w * 4)}" height="{f(h * 4)}" role="img">'
           f'<title>Tunnel</title><defs><radialGradient id="light"><stop offset="0" stop-color="{CORE}"/>'
           f'<stop offset="0.38" stop-color="{LAMP}" stop-opacity="0.95"/><stop offset="1" stop-color="{LAMP}" stop-opacity="0"/>'
           f'</radialGradient></defs><circle cx="50" cy="71" r="11" fill="url(#light)"/>'
           f'<path d="{mark_d}" fill="{CREAM}"/><g fill="{CREAM}">{ink}</g></svg>')
    with open(OUT, "w") as out:
        out.write(svg)
    print(f"wrote {OUT}: {f(w)} x {f(h)} units, {len(svg)} bytes")


if __name__ == "__main__":
    main()
