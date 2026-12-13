import sys, subprocess, json
sys.path.insert(0, ".")
import gen
CREAM, LAMP, CORE = "#F2E8D8", "#FFB54A", "#FFF4DD"
# Simplified small versions: fewer, bolder lines.
A_SMALL = ("M 15 84 C 14.6 70, 15.6 58, 16 50 C 16.6 28, 31.6 14.5, 50.4 15 C 69 15.5, 83.4 29, 84 50 C 84.3 60, 84.5 72, 84.2 80 "
           "C 84 83.5, 81 84.6, 77 84.4 C 72.5 84.2, 70.4 82.6, 68.8 79 C 67.6 75, 68 70, 67.8 64 C 67.6 54, 60 46.6, 50.2 46.6 "
           "C 40.4 46.6, 32.6 54, 32.5 64 C 32.4 71, 32.8 77, 32.6 84")
B_SMALL = "M 22 84 C 21.6 68, 21.8 54, 22.6 45 C 24.6 25, 37.5 14, 51 14.3 C 65 14.6, 77.4 26, 78 45 C 78.5 55, 78.3 69, 78.6 84"
T_BAR_S = "M 12 23 C 31 21.6, 63 22.4, 88 20.8"
T_DOOR_S = "M 33 88 C 32.8 72, 33 58, 33.2 46 C 33.5 33, 41 26, 50.2 25.8 C 59.4 25.7, 66.6 32.6, 66.8 46 C 67 58, 66.8 72, 67.2 88"
def small():
    st = {}
    st["A"] = [gen.brush(gen.polyline(A_SMALL), 8.5, seed=1, land=0.02, down=0.12, lift=0.06, lift_to=0.6, waver=0.05, drift_k=0.06)]
    st["B"] = [gen.brush(gen.polyline(B_SMALL), 11, seed=2, down=0.06, waver=0.04, land=0.03, lift=0.06, lift_to=0.6, drift_k=0.04)]
    st["C"] = [gen.brush(gen.polyline(T_BAR_S), 12, seed=3, land=0.04, lift=0.12, lift_to=0.55, down=0, waver=0.03, drift_k=0.03),
               gen.brush(gen.polyline(T_DOOR_S), 8.5, seed=4, land=0.02, down=0.1, lift=0.05, lift_to=0.65, waver=0.04, drift_k=0.04)]
    sp = gen.spiral(52, 52, 38, 9, 1.45, 200, stretch=1.06, drift=(2, 2), wobble=0.5)
    st["D"] = [gen.brush(sp, 9, seed=6, lift=0.4, lift_to=0.55, down=0.1, waver=0.04, drift_k=0.04)]
    return st, sp
if __name__ == "__main__":
    st, sp = small()
    json.dump({k: [(d, round(L, 1)) for d, L in v] for k, v in st.items()}, open("strokes-small.json", "w"))
    end = sp[-1]
    lights = {"A": '<circle cx="50" cy="74" r="17" fill="url(#g)"/>',
              "B": '<clipPath id="bc"><path d="M 23 86 L 23 45 C 25 25, 38 15, 51 15.3 C 64.6 15.6, 77 27, 77.5 45 L 78 86 Z"/></clipPath><ellipse cx="50" cy="88" rx="36" ry="44" fill="url(#g)" clip-path="url(#bc)"/>',
              "C": '<clipPath id="tc"><path d="M 35 90 L 35 46 C 35.3 34.5, 42 28, 50.2 27.8 C 58.4 27.7, 64.6 34, 64.8 46 L 65.2 90 Z"/></clipPath><ellipse cx="50" cy="86" rx="22" ry="46" fill="url(#g)" clip-path="url(#tc)"/>',
              "D": f'<circle cx="{end[0]:.1f}" cy="{end[1]:.1f}" r="15" fill="url(#g)"/>'}
    defs = (f'<radialGradient id="g"><stop offset="0" stop-color="{CORE}"/><stop offset="0.4" stop-color="{LAMP}" stop-opacity="0.95"/><stop offset="1" stop-color="{LAMP}" stop-opacity="0"/></radialGradient>'
            '<linearGradient id="ib" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2A2A30"/><stop offset="1" stop-color="#0B0B0E"/></linearGradient>')
    syms = "".join(f'<symbol id="s{k}" viewBox="0 0 100 100">{lights[k]}' + "".join(f'<path d="{d}" fill="{CREAM}"/>' for d, _ in st[k]) + "</symbol>" for k in "ABCD")
    symsg = "".join(f'<symbol id="g{k}" viewBox="0 0 100 100">' + "".join(f'<path d="{d}" fill="#2F2F2F"/>' for d, _ in st[k]) + "</symbol>" for k in "ABCD")
    body = ['<rect width="400" height="400" fill="#3A3A40"/>']
    for r, k in enumerate("ABCD"):
        y0 = 12 + r * 96; x = 12
        for size in (64, 32, 16):
            y = y0 + (64 - size)
            body.append(f'<rect x="{x}" y="{y}" width="{size}" height="{size}" rx="{size*0.225}" fill="url(#ib)"/><use href="#s{k}" x="{x+size*0.13}" y="{y+size*0.13}" width="{size*0.74}" height="{size*0.74}"/>')
            x += size + 14
        body.append(f'<rect x="{x}" y="{y0+20}" width="120" height="44" rx="6" fill="#FFFFFF"/><use href="#g{k}" x="{x+10}" y="{y0+30}" width="20" height="20"/><use href="#g{k}" x="{x+44}" y="{y0+33}" width="16" height="16"/><text x="{x+70}" y="{y0+46}" font-family="-apple-system" font-size="13" fill="#2F2F2F">Tunnel</text>')
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="400" height="400" viewBox="0 0 400 400"><defs>{defs}{syms}{symsg}</defs>{"".join(body)}</svg>'
    open("small.svg", "w").write(svg)
    subprocess.run(["qlmanage", "-t", "-s", "400", "-o", ".", "small.svg"], capture_output=True)
    print("ok")
