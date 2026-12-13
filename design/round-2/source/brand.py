"""Tunnel's brand files, from the hand-drawn mark and name (D29).

    python3 brand.py     writes design/brand/:

- tunnel-on-dark.svg, tunnel-on-light.svg: the mark and the name side by side.
  They draw themselves once (the line, the light, then the name), like the app,
  and show finished for anyone who turns motion off. For the GitHub page.
- mark-greyscale.svg, tunnel-greyscale.svg: the mark, and the drawing lockup, in Notion's greys
  (they work on light and dark pages).
- social-preview.svg: the picture GitHub shows when the page is shared (1280 x 640).
"""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen
import name
from sketch import A_LINE

OUT = os.path.normpath(os.path.join(HERE, "../../brand"))
CREAM, INK, LAMP, CORE = "#F2E8D8", "#2A2622", "#FFB54A", "#FFF4DD"
f = lambda v: f"{v:.2f}".rstrip("0").rstrip(".")

# The lockup in the mark's 100-point units: the mark's box, then the name.
NAME_X = 82 + name.GAP
BOX = (12, 12, NAME_X + name.WIDTH * name.NAME_SCALE + 6 - 12, 76)   # x, y, width, height


def pen_d(pts, every=3):
    pts = pts[::every] + [pts[-1]]
    return "M" + " L".join(f"{f(x)} {f(y)}" for x, y in pts)


def glow_defs(gid, core=CORE, lamp=LAMP):
    return (f'<radialGradient id="{gid}"><stop offset="0" stop-color="{core}"/><stop offset="0.38" stop-color="{lamp}" stop-opacity="0.95"/>'
            f'<stop offset="1" stop-color="{lamp}" stop-opacity="0"/></radialGradient>')


def lockup(ink, animated=True, glow=(CORE, LAMP), banner=False):
    mark_d, mark_pts, _ = name.mark(1.0)
    letters = name.strokes(NAME_X, 0, 1.0, name.NAME_SCALE)
    total = sum(length for _, _, length in letters)
    css = ""
    defs = [glow_defs("light", *glow)]
    body = ['<circle class="light" cx="50" cy="71" r="11" fill="url(#light)"/>']
    if animated:
        # the pen: 2.2 s for the line, the light from 2.0 s, then the name in 1.9 s. All the pen's
        # strokes live in one mask over all the ink, attached by a single style rule.
        pens = [f'<path class="pen" style="animation-duration: 2.2s" d="{pen_d(mark_pts)}" pathLength="1" fill="none" '
                'stroke="#fff" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>']
        ink_paths = [f'<path d="{mark_d}"/>']
        t = 2.35
        for d, pts, length in letters:
            dur = max(0.12, 1.9 * length / total)
            pens.append(f'<path class="pen" style="animation-delay: {t:.2f}s; animation-duration: {dur:.2f}s" d="{pen_d(pts, 2)}" '
                        'pathLength="1" fill="none" stroke="#fff" stroke-width="5.6" stroke-linecap="round" stroke-linejoin="round"/>')
            ink_paths.append(f'<path d="{d}"/>')
            t += dur + 0.05
        defs.append(f'<mask id="pen" maskUnits="userSpaceOnUse">{"".join(pens)}</mask>')
        body.append(f'<g id="ink" fill="{ink}">{"".join(ink_paths)}</g>')
        # Finished by default: the mask that hides and redraws the lines is attached only by a viewer
        # that can animate (and hasn't turned motion off), so a still preview is never blank. The mask
        # rule comes first in the block: a reader that doesn't know @media drops just that rule.
        css = ('<style>@media (prefers-reduced-motion: no-preference){#ink{mask:url(#pen)}'
               '.pen{stroke-dasharray:1 1.1;animation-name:draw;animation-timing-function:cubic-bezier(.45,.05,.3,1);animation-fill-mode:both}'
               '.light{transform-box:fill-box;transform-origin:center;animation:light .7s cubic-bezier(.3,1.4,.5,1) 2s both}}'
               '@keyframes draw{from{stroke-dashoffset:1.02}to{stroke-dashoffset:0}}'
               '@keyframes light{from{opacity:0;transform:scale(.3)}to{opacity:1;transform:scale(1)}}'
               '</style>')
    else:
        body.append(f'<path d="{mark_d}" fill="{ink}"/>')
        body += [f'<path d="{d}" fill="{ink}"/>' for d, _, _ in letters]
    x, y, w, h = BOX
    if banner:  # wide margins, so a full-width image shows the lockup centred and modest (Notion)
        x, y, w, h = x - w * 0.6, y - 10, w * 2.2, h + 20
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{f(x)} {f(y)} {f(w)} {f(h)}" width="{f(w * 4)}" height="{f(h * 4)}" role="img">'
            f'<title>Tunnel</title>{css}<defs>{"".join(defs)}</defs>{"".join(body)}</svg>\n')


def mark_greyscale():
    # a bolder line (like the app icon's) and a tight square, so it holds at Notion's 20-point sidebar size
    pts = gen.polyline(A_LINE)
    mark_d, _ = gen.brush(pts, 4.6, seed=1, land=0.018, down=0.2, lift=0.08, lift_to=0.5)
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="13 13 74 74" width="512" height="512" role="img"><title>Tunnel</title>'
            f'<defs>{glow_defs("light", "#A3A29E", "#BDBCB8")}</defs>'
            f'<circle cx="50" cy="71" r="11.5" fill="url(#light)"/><path d="{mark_d}" fill="#8F8E8A"/></svg>\n')


def social_preview():
    s = 3.1                                   # lockup scale on the 1280 x 640 card
    x, y, w, h = BOX
    ox, oy = (1280 - w * s) / 2 - x * s, 150 - y * s
    mark_d, _, _ = name.mark(s, ox, oy)
    letters = name.strokes(ox + NAME_X * s, oy, s, name.NAME_SCALE)
    paths = f'<path d="{mark_d}" fill="{CREAM}"/>' + "".join(f'<path d="{d}" fill="{CREAM}"/>' for d, _, _ in letters)
    font = "-apple-system, 'SF Pro Display', 'Helvetica Neue', Helvetica, Arial, sans-serif"
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1280 640" width="1280" height="640">'
            f'<defs>{glow_defs("light")}<radialGradient id="room" cx="0.3" cy="0.45" r="0.75"><stop offset="0" stop-color="#2A1D0E"/>'
            '<stop offset="0.55" stop-color="#121014"/><stop offset="1" stop-color="#09090B"/></radialGradient></defs>'
            '<rect width="1280" height="640" fill="url(#room)"/>'
            f'<circle cx="{f(ox + 50 * s)}" cy="{f(oy + 71 * s)}" r="{f(11 * s)}" fill="url(#light)"/>{paths}'
            f'<text x="640" y="470" text-anchor="middle" font-family="{font}" font-size="40" font-weight="500" fill="#E4E4E7">A free video player for your Mac</text>'
            f'<text x="640" y="526" text-anchor="middle" font-family="{font}" font-size="25" fill="#A1A1AA">Plays almost anything · No account, no ads, no tracking · Open source</text>'
            '</svg>\n')


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    files = {"tunnel-on-dark.svg": lockup(CREAM), "tunnel-on-light.svg": lockup(INK),
             "mark-greyscale.svg": mark_greyscale(), "social-preview.svg": social_preview(),
             "tunnel-greyscale.svg": lockup("#8F8E8A", glow=("#A3A29E", "#BDBCB8"), banner=True)}
    for file, svg in files.items():
        open(os.path.join(OUT, file), "w").write(svg)
        print(f"wrote design/brand/{file} ({len(svg) // 1024} KB)")
    # still versions for checking and for places that can't animate
    for file, svg in (("tunnel-on-dark-still.svg", lockup(CREAM, False)), ("tunnel-on-light-still.svg", lockup(INK, False))):
        open(os.path.join(os.environ.get("BRAND_STILLS", OUT), file), "w").write(svg)
