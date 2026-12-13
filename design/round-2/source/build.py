"""Builds the logo round's canvas boards from the checked drawings."""
import json, sys, os
sys.path.insert(0, ".")
import gen

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")  # the round folder; boards go in project/
os.makedirs(f"{ROOT}/project", exist_ok=True)
CREAM, GREY_INK = "#F2E8D8", "#37352F"
FONT = "-apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', Arial, sans-serif"
DISPLAY = "-apple-system, BlinkMacSystemFont, 'SF Pro Display', 'Helvetica Neue', Arial, sans-serif"

big = json.load(open("strokes.json")); small = json.load(open("strokes-small.json"))
sp_big = gen.spiral(52, 53, 40, 2.6, 2.35, 200, stretch=1.08, drift=(3, 2.5), wobble=0.8)
sp_small = gen.spiral(52, 52, 38, 9, 1.45, 200, stretch=1.06, drift=(2, 2), wobble=0.5)

LINES = {  # centre lines the pen follows when drawing: (path, mask width, class)
    "A": [("M 17.5 81 C 17 70, 18.5 60, 18.6 50 C 19 31, 33 17.5, 50.5 18 C 67 18.6, 81.2 31.5, 81.6 50.2 C 81.8 60, 82.3 70, 82 77.5 C 81.8 80.5, 79.5 81.2, 77 81 C 74.5 80.8, 72.5 81, 71.4 80.6 C 70.2 80.2, 70.1 78, 70.2 75.5 C 70.3 69, 70 63, 70.2 58 C 70.4 46.5, 61.5 37, 50 37.2 C 38.6 37.4, 29.8 46.8, 30 58.4 C 30.2 65, 29.8 71, 30 76 C 30.1 79, 31.2 80.8, 33.4 80.9 C 35.6 81, 37.4 80.6, 38.8 80.4 C 40 80.2, 40.3 78.6, 40.2 76.5 C 40.1 73, 39.9 70, 40 67 C 40.2 61, 44.6 56.4, 50.2 56.5 C 55.8 56.6, 60 61.2, 60.1 67.2 C 60.2 71.4, 59.8 75, 60 78", 8, "tn-pen")],
    "B": [("M 22.5 80 C 22 67, 22.2 54, 23 45 C 25 26.5, 37.5 16, 51.2 16.3 C 65.6 16.7, 76.8 28, 77.6 45 C 78.1 55, 77.8 67, 78.3 79", 14, "tn-pen1"),
          ("M 13 85.2 C 30 84.4, 60 85.6, 87 84.6", 6, "tn-pen2")],
    "C": [("M 13.5 24 C 31 22.4, 62 23.2, 86.5 21.6", 13, "tn-pen1"),
          ("M 35.6 85 C 35.3 70, 35.6 56, 35.8 45 C 36 34, 42 27.8, 50.2 27.6 C 58.4 27.5, 64 33.6, 64.2 45 C 64.4 56, 64.1 70, 64.6 85", 9, "tn-pen2")],
    "D": [(gen.pts_to_d(sp_big), 9, "tn-pen")],
}
SPIRAL_LINE = gen.pts_to_d(sp_big)

def light(k, size_small, p, grey=False, solid=False, cls="", delay="", uid=""):
    fill = "#A8A7A4" if solid else (f"url(#{p}-grey)" if grey else f"url(#{p}-lamp)")
    style = f' style="animation-delay: {delay}"' if delay else ""
    c = f' class="{cls}"' if cls else ""
    if k == "A":
        g = '<circle cx="50" cy="74" r="17"' if size_small else '<circle cx="50" cy="71" r="11"'
        if solid: g = '<circle cx="50" cy="73" r="10"'
        return f'<g{c}{style}>{g} fill="{fill}"></circle></g>', ""
    if k == "D":
        e = (sp_small if size_small else sp_big)[-1]
        r = 8 if solid else (15 if size_small else 10)
        return f'<g{c}{style}><circle cx="{e[0]:.1f}" cy="{e[1]:.1f}" r="{r}" fill="{fill}"></circle></g>', ""
    if k == "B":
        clip = ("M 23 86 L 23 45 C 25 25, 38 15, 51 15.3 C 64.6 15.6, 77 27, 77.5 45 L 78 86 Z" if size_small
                else "M 23 84 L 23 45 C 25 26.5, 37.5 16, 51.2 16.3 C 65.6 16.7, 76.8 28, 77.6 45 L 78 84 Z")
        ell = '<ellipse cx="50" cy="88" rx="36" ry="44"' if size_small else '<ellipse cx="50" cy="86" rx="34" ry="40"'
    else:
        clip = ("M 35 90 L 35 46 C 35.3 34.5, 42 28, 50.2 27.8 C 58.4 27.7, 64.6 34, 64.8 46 L 65.2 90 Z" if size_small
                else "M 36.5 87 L 36.6 45 C 36.9 35, 42.6 28.8, 50.2 28.6 C 57.8 28.5, 63.1 34.4, 63.3 45 L 63.7 87 Z")
        ell = '<ellipse cx="50" cy="86" rx="22" ry="46"' if size_small else '<ellipse cx="50" cy="84" rx="19" ry="42"'
    if solid: ell = ell.replace('cy="86"', 'cy="74"').replace('cy="88"', 'cy="76"')
    defs = f'<clipPath id="{uid}c"><path d="{clip}"></path></clipPath>'
    return f'<g{c}{style}>{ell} fill="{fill}" clip-path="url(#{uid}c)"></ellipse></g>', defs

COUNT = [0]
def mark(k, size, p, mode="static", delay="", label=None):
    """One mark. mode: draw, static, breathe, spark, grey."""
    COUNT[0] += 1; uid = f"{p}{k}{COUNT[0]}"
    sm = size <= 40
    strokes = (small if sm else big)[k]
    ink_fill = GREY_INK if mode == "grey" else CREAM
    defs = ""
    a11y = f'role="img" aria-label="{label}"' if label else 'aria-hidden="true"'
    lt, ldefs = light(k, sm, p, grey=(mode == "grey" and not sm), solid=(mode == "grey" and sm),
                      cls={"draw": "tn-glow", "breathe": "tn-breathe", "spark": "tn-breathe"}.get(mode, ""), delay=delay if mode == "draw" else "", uid=uid)
    defs += ldefs
    ink = "".join(f'<use href="#{p}-{k}{"S" if sm else "L"}{i}" fill="{ink_fill}"></use>' for i, _ in enumerate(strokes))
    extra = ""
    if mode == "draw":
        # Each stroke has its own pen, so drawing one never uncovers another nearby.
        st = f' style="animation-delay: {delay}"' if delay else ""
        parts = []
        for i, (d, w, cls) in enumerate(LINES[k]):
            defs += (f'<mask id="{uid}m{i}" maskUnits="userSpaceOnUse" x="0" y="0" width="100" height="100">'
                     f'<path d="{d}" pathLength="1" class="{cls}"{st} fill="none" stroke="#FFFFFF" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"></path></mask>')
            parts.append(f'<g mask="url(#{uid}m{i})"><use href="#{p}-{k}L{i}" fill="{ink_fill}"></use></g>')
        ink = f'<g class="tn-ink"{st}>{"".join(parts)}</g>'
    if mode == "spark":
        extra = (f'<path d="{SPIRAL_LINE}" pathLength="1" class="tn-spark" fill="none" stroke="#FFB54A" stroke-opacity="0.35" stroke-width="9" stroke-linecap="round"></path>'
                 f'<path d="{SPIRAL_LINE}" pathLength="1" class="tn-spark" fill="none" stroke="#FFE7BC" stroke-width="3.2" stroke-linecap="round"></path>')
    return (f'<svg viewBox="0 0 100 100" width="{size}" height="{size}" {a11y} style="display: block; overflow: visible">'
            + (f"<defs>{defs}</defs>" if defs else "") + lt + ink + extra + "</svg>")

def icon(k, size, p):
    inner = mark(k, size, p, "static")
    inner = inner.replace(f'width="{size}" height="{size}"', 'x="13" y="13" width="74" height="74"', 1).replace(' style="display: block; overflow: visible"', "", 1)
    return (f'<svg viewBox="0 0 100 100" width="{size}" height="{size}" aria-hidden="true" style="display: block">'
            f'<rect width="100" height="100" rx="22.5" fill="url(#{p}-icon)"></rect>{inner}</svg>')

def gradients(p, kinds, with_small):
    shapes = "".join(f'<path id="{p}-{k}L{i}" d="{d}"></path>' for k in kinds for i, (d, _) in enumerate(big[k]))
    if with_small: shapes += "".join(f'<path id="{p}-{k}S{i}" d="{d}"></path>' for k in kinds for i, (d, _) in enumerate(small[k]))
    return ('<svg width="0" height="0" style="position: absolute" aria-hidden="true"><defs>' + shapes +
            f'<radialGradient id="{p}-lamp"><stop offset="0" stop-color="#FFF4DD"></stop><stop offset="0.38" stop-color="#FFB54A" stop-opacity="0.95"></stop><stop offset="1" stop-color="#FFB54A" stop-opacity="0"></stop></radialGradient>'
            f'<radialGradient id="{p}-grey"><stop offset="0" stop-color="#8E8D8A"></stop><stop offset="0.45" stop-color="#B9B8B5" stop-opacity="0.8"></stop><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"></stop></radialGradient>'
            f'<linearGradient id="{p}-icon" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2A2A30"></stop><stop offset="1" stop-color="#0B0B0E"></stop></linearGradient>'
            '</defs></svg>')

HELMET = """<helmet>
<style>
body{margin:0;background:#09090B}
a{color:#FFB54A;text-decoration:none}a:hover{color:#FFD08A}
.tn-pen,.tn-pen1,.tn-pen2{stroke-dasharray:1;stroke-dashoffset:1}
.tn-pen{animation:tn-pen 7s cubic-bezier(.45,.05,.3,1) infinite}
.tn-pen1{animation:tn-pen1 7s cubic-bezier(.45,.05,.3,1) infinite}
.tn-pen2{animation:tn-pen2 7s cubic-bezier(.45,.05,.3,1) infinite}
.tn-ink{animation:tn-ink 7s linear infinite}
.tn-glow,.tn-breathe{transform-box:fill-box;transform-origin:center}
.tn-glow{animation:tn-glow 7s ease-in-out infinite}
.tn-breathe{animation:tn-breathe 2.8s ease-in-out infinite}
.tn-spark{stroke-dasharray:.07 1.2;animation:tn-spark 2.8s cubic-bezier(.5,0,.6,1) infinite}
@keyframes tn-pen{0%{stroke-dashoffset:1}40%,100%{stroke-dashoffset:0}}
@keyframes tn-pen1{0%{stroke-dashoffset:1}27%,100%{stroke-dashoffset:0}}
@keyframes tn-pen2{0%,27%{stroke-dashoffset:1}40%,100%{stroke-dashoffset:0}}
@keyframes tn-ink{0%,88%{opacity:1}96%,100%{opacity:0}}
@keyframes tn-glow{0%,38%{opacity:0;transform:scale(.3)}47%{opacity:1;transform:scale(1.12)}55%{transform:scale(.97)}66%{opacity:.75;transform:scale(.9)}77%{opacity:1;transform:scale(1.05)}88%{opacity:1;transform:scale(1)}96%,100%{opacity:0;transform:scale(.92)}}
@keyframes tn-breathe{0%,100%{opacity:.5;transform:scale(.88)}50%{opacity:1;transform:scale(1.06)}}
@keyframes tn-spark{0%{stroke-dashoffset:.07}100%{stroke-dashoffset:-1.1}}
@media (prefers-reduced-motion:reduce){.tn-pen,.tn-pen1,.tn-pen2,.tn-ink,.tn-glow,.tn-breathe,.tn-spark{animation:none;stroke-dashoffset:0;opacity:1}}
</style>
</helmet>"""

def page(title, w, h, body):
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
{HELMET}
{body}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
  renderVals() {{
    return {{}};
  }}
}}
</script>
</body>
</html>
"""

INFO = {
    "A": dict(name="One line in", idea="A single pen line draws three arches, a tunnel getting deeper, and ends at the light.",
              dock="128 and 64 pixels use the full drawing; 32 and 16 use two arches.",
              load="While a film loads, the light breathes and the line stays still.",
              why="It tells the whole idea in one stroke: going in, toward the light. Hand-drawn, but calm enough to sit in the Dock.",
              watch="Three arches get busy when tiny, so the small sizes use two.", rec=True,
              card="A single pen line draws three arches, a tunnel getting deeper, and ends at the light."),
    "B": dict(name="The open door", idea="One bold arch with dawn coming through it.",
              dock="The same drawing at every size, with a bolder line below 40 pixels.",
              load="While a film loads, the dawn rises and falls.",
              why="The easiest to read, even at 16 pixels, and the warmest of the four.",
              watch="It's closest to round 1's archway, so it's the least surprising.", rec=False,
              card="One bold arch with dawn coming through it. The simplest, and the easiest to read small."),
    "C": dict(name="The lit T", idea="Tunnel's T, with its stem as a doorway full of light.",
              dock="At 32 and 16 pixels, a bolder bar and door.",
              load="While a film loads, the doorway's light breathes.",
              why="A letter Tunnel can own: a monogram on its own, and a natural partner for the name.",
              watch="Without its light it can look like π, so the light is always there, grey in Notion.", rec=False,
              card="Tunnel's T, with its stem as a doorway full of light. A monogram that's still a tunnel."),
    "D": dict(name="Into the light", idea="A spiral that winds into a warm centre.",
              dock="At 32 and 16 pixels, fewer turns.",
              load="While a film loads, a spark travels in along the line.",
              why="The most alive in motion: the travelling light makes a loader nobody else has.",
              watch="Spirals are common; its warm centre is what keeps it Tunnel's.", rec=False,
              card="A spiral that winds into a warm centre. The liveliest loader: the light travels in."),
}
PILL = '<span style="padding: 5px 10px; border-radius: 999px; background: #FFB54A; color: #1A1205; font-size: 12px; font-weight: 600; white-space: nowrap">Recommended</span>'

def main_board():
    p = "m"; cards = []
    for i, k in enumerate("ABCD"):
        inf = INFO[k]
        cards.append(f"""<div style="display: flex; flex-direction: column; gap: 16px; min-width: 0">
<a href="{k}.dc.html" style="display: flex; align-items: center; justify-content: center; height: 336px; border-radius: 24px; background: #141417; border: 1px solid rgba(255,255,255,0.08)" aria-label="Open direction {k}, {inf['name']}">{mark(k, 250, p, "draw", f"{i * 0.35:.2f}s", f"Direction {k}: {inf['name']}")}</a>
<div style="display: flex; align-items: center; gap: 12px"><h2 style="margin: 0; font-family: {DISPLAY}; font-size: 22px; font-weight: 600; letter-spacing: -0.01em">{k} · {inf['name']}</h2>{PILL if inf['rec'] else ''}</div>
<p style="margin: 0; font-size: 15px; line-height: 1.5; color: #D4D4D8">{inf['card']}</p>
<a href="{k}.dc.html" style="font-size: 14px; font-weight: 500">See it in use&nbsp;›</a>
</div>""")
    body = f"""<div style="width: 1600px; height: 1040px; box-sizing: border-box; padding: 56px 64px; background: #09090B; color: #F5F5F7; font-family: {FONT}; display: flex; flex-direction: column; gap: 40px">
{gradients(p, "ABCD", False)}
<div style="display: flex; flex-direction: column; gap: 12px">
<p style="margin: 0; font-size: 13px; letter-spacing: 0.08em; text-transform: uppercase; color: #A1A1AA">Logo · round 1</p>
<h1 style="margin: 0; font-family: {DISPLAY}; font-size: 48px; font-weight: 600; letter-spacing: -0.025em">One line, drawn by hand, toward a warm light</h1>
<p style="margin: 0; font-size: 18px; line-height: 1.5; color: #D4D4D8">Four directions for Tunnel's mark. Each one draws itself when Tunnel opens, and its light breathes while something loads.</p>
</div>
<div style="display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 28px">
{''.join(cards)}
</div>
<p style="margin: 0; max-width: 1000px; font-size: 15px; line-height: 1.5; color: #A1A1AA">Full colour in the app and on GitHub; greyscale in Notion. Once you pick one, I'll redraw its app icon in Apple's Icon Composer, write the name by the same hand, and build the motion into the app.</p>
</div>"""
    return page("Tunnel logo: four directions", 1600, 1040, body)

def panel(title, inner, note, bg="#141417", h=196):
    return f"""<div style="display: flex; flex-direction: column; gap: 12px; min-width: 0">
<h3 style="margin: 0; font-size: 13px; letter-spacing: 0.08em; text-transform: uppercase; color: #A1A1AA">{title}</h3>
<div style="height: {h}px; border-radius: 20px; background: {bg}; border: 1px solid rgba(255,255,255,0.08); display: flex; align-items: center; justify-content: center; gap: 22px; padding: 0 20px">{inner}</div>
<p style="margin: 0; font-size: 14px; line-height: 1.45; color: #A1A1AA">{note}</p>
</div>"""

def detail_board(k):
    p = k.lower(); inf = INFO[k]
    dock = "".join(f'<div style="display: flex; flex-direction: column; align-items: center; gap: 8px">{icon(k, s, p)}<span style="font-size: 12px; color: #71717A">{s}</span></div>' for s in (128, 64, 32, 16))
    dock = f'<div style="display: flex; align-items: flex-end; gap: 22px">{dock}</div>'
    notion = (f'<div style="display: flex; flex-direction: column; gap: 16px; width: 100%">'
              f'<div style="display: flex; align-items: center; gap: 14px">{mark(k, 56, p, "grey")}<span style="font-family: {DISPLAY}; font-size: 30px; font-weight: 700; color: #37352F">Tunnel</span></div>'
              f'<div style="display: flex; align-items: center; gap: 8px; padding: 6px 10px; border-radius: 6px; background: #F1F1EF; width: 140px">{mark(k, 18, p, "grey")}<span style="font-size: 14px; color: #37352F">Tunnel</span></div></div>')
    github = (f'<div style="display: flex; align-items: center; gap: 16px">{mark(k, 72, p, "static")}'
              f'<div style="display: flex; flex-direction: column; gap: 4px"><span style="font-family: {DISPLAY}; font-size: 38px; font-weight: 600; letter-spacing: -0.02em; color: #F5F5F7">Tunnel</span>'
              f'<span style="font-size: 14px; color: #A1A1AA">A free video player for your Mac</span></div></div>')
    loading = mark(k, 150, p, "spark" if k == "D" else "breathe", label=f"Direction {k} while loading")
    body = f"""<div style="width: 1600px; height: 1120px; box-sizing: border-box; padding: 56px 64px; background: #09090B; color: #F5F5F7; font-family: {FONT}; display: flex; flex-direction: column; gap: 32px">
{gradients(p, k, True)}
<div style="display: flex; flex-direction: column; gap: 12px">
<div style="display: flex; align-items: center; gap: 16px"><p style="margin: 0; font-size: 13px; letter-spacing: 0.08em; text-transform: uppercase; color: #A1A1AA">Direction {k}</p><a href="Main.dc.html" style="font-size: 13px">‹ All four</a></div>
<div style="display: flex; align-items: center; gap: 16px"><h1 style="margin: 0; font-family: {DISPLAY}; font-size: 48px; font-weight: 600; letter-spacing: -0.025em">{inf['name']}</h1>{PILL if inf['rec'] else ''}</div>
<p style="margin: 0; font-size: 18px; line-height: 1.5; color: #D4D4D8">{inf['idea']}</p>
</div>
<div style="display: flex; gap: 40px; align-items: flex-start">
<div style="display: flex; flex-direction: column; gap: 12px; flex: 0 0 520px">
<div style="height: 520px; border-radius: 28px; background: #141417; border: 1px solid rgba(255,255,255,0.08); display: flex; align-items: center; justify-content: center">{mark(k, 400, p, "draw", label=f"Direction {k}, {inf['name']}, drawing itself")}</div>
<p style="margin: 0; font-size: 14px; line-height: 1.45; color: #A1A1AA">When Tunnel opens, the pen draws it in about three seconds, then the light comes on.</p>
</div>
<div style="flex: 1 1 0; min-width: 0; display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 28px 24px">
{panel("In the Dock", dock, inf['dock'])}
{panel("In Notion", notion, "Greyscale, to sit with the rest of Notion.", bg="#FFFFFF")}
{panel("On GitHub", github, "Full colour, next to the name.", bg="#0D0D10")}
{panel("While loading", loading, inf['load'])}
</div>
</div>
<div style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 40px">
<div style="display: flex; flex-direction: column; gap: 8px"><h3 style="margin: 0; font-size: 16px; font-weight: 600">Why it works</h3><p style="margin: 0; font-size: 15px; line-height: 1.5; color: #D4D4D8">{inf['why']}</p></div>
<div style="display: flex; flex-direction: column; gap: 8px"><h3 style="margin: 0; font-size: 16px; font-weight: 600">What to watch</h3><p style="margin: 0; font-size: 15px; line-height: 1.5; color: #D4D4D8">{inf['watch']}</p></div>
</div>
</div>"""
    return page(f"Tunnel logo direction {k}: {inf['name']}", 1600, 1120, body)

files = {"Main.dc.html": main_board()}
for k in "ABCD": files[f"{k}.dc.html"] = detail_board(k)
boards = {"Main.dc.html": {"x": 0, "y": 0, "w": 1600, "h": 1040, "title": "Four directions", "is_interactive": True}}
for i, k in enumerate("ABCD"):
    boards[f"{k}.dc.html"] = {"x": 1680 * (i + 1), "y": 0, "w": 1600, "h": 1120, "title": f"{k} · {INFO[k]['name']}", "is_interactive": True}
canvas = {"v": 3, "createdOnFiles": {"v": 1, "at": "2026-12-13T07:45:00Z"}, "title": "Tunnel logo round", "launch": {"view": "canvas"},
          "pages": [], "boards": boards, "order": list(boards), "notes": {"title": {"x": 0, "y": -300, "text": "Logo · round 1", "kind": "title1", "maxW": 8320}}, "designSystems": []}
json.dump(canvas, open(f"{ROOT}/project/canvas.json", "w"), indent=1)
for name, html in files.items():
    open(f"{ROOT}/project/{name}", "w").write(html)
print({n: len(h) for n, h in files.items()})
