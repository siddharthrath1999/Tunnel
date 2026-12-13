"""Writes Tunnel's app icon as an Icon Composer document (app/Resources/AppIcon.icon).

Two layers on a dark gradient: the hand-drawn line (direction A, drawn a little
bolder so it holds at small sizes) in front, and the warm light behind it.
macOS renders the Liquid Glass look, the dark and the clear versions from them.
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen
from sketch import A_LINE

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "../../../app/Resources/AppIcon.icon"))
S, O = 8.6, 512 - 50 * 8.6          # the 100-point drawing, centred on the 1024-point canvas

def to_canvas(pts):
    return [(x * S + O, y * S + O) for x, y in pts]

def svg(body, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
            f'{"<defs>" + defs + "</defs>" if defs else ""}{body}</svg>\n')

def main():
    os.makedirs(f"{OUT}/Assets", exist_ok=True)
    line, _ = gen.brush(to_canvas(gen.polyline(A_LINE)), 4.3 * S, seed=1, land=0.018, down=0.2, lift=0.08, lift_to=0.5, step=1.0 * S)
    open(f"{OUT}/Assets/line.svg", "w").write(svg(f'<path d="{line}" fill="#F2E8D8"/>'))
    cx, cy = 50 * S + O, 71 * S + O
    glow_defs = ('<radialGradient id="core"><stop offset="0" stop-color="#FFF4DD"/><stop offset="0.36" stop-color="#FFB54A" stop-opacity="0.95"/>'
                 '<stop offset="1" stop-color="#FFB54A" stop-opacity="0"/></radialGradient>'
                 '<radialGradient id="bloom"><stop offset="0" stop-color="#FFB54A" stop-opacity="0.32"/><stop offset="1" stop-color="#FFB54A" stop-opacity="0"/></radialGradient>')
    open(f"{OUT}/Assets/glow.svg", "w").write(svg(
        f'<circle cx="{cx:.1f}" cy="{cy - 40:.1f}" r="300" fill="url(#bloom)"/><circle cx="{cx:.1f}" cy="{cy:.1f}" r="118" fill="url(#core)"/>', glow_defs))
    doc = {
        "fill": {"linear-gradient": ["extended-srgb:0.16471,0.16471,0.18824,1.00000",
                                     "extended-srgb:0.04314,0.04314,0.05490,1.00000"]},
        "groups": [  # back to front: the light, then the line over it
            {"layers": [{"image-name": "glow.svg", "name": "Light", "glass": False}],
             "shadow": {"kind": "none", "opacity": 0}},
            {"layers": [{"image-name": "line.svg", "name": "Line"}],
             "shadow": {"kind": "neutral", "opacity": 0.5},
             "translucency": {"enabled": True, "value": 0.2}},
        ],
        "supported-platforms": {"squares": ["macOS"]},
    }
    json.dump(doc, open(f"{OUT}/icon.json", "w"), indent=2)
    print("wrote", OUT)

if __name__ == "__main__":
    main()
