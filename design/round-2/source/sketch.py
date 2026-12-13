import sys, json, subprocess, math
sys.path.insert(0, ".")
import gen

CREAM, LAMP, CORE = "#F2E8D8", "#FFB54A", "#FFF4DD"

# Centre lines, drawn by hand in a 100 x 100 box (C has its own box).
A_LINE = ("M 17.5 81 C 17 70, 18.5 60, 18.6 50 C 19 31, 33 17.5, 50.5 18 C 67 18.6, 81.2 31.5, 81.6 50.2 "
          "C 81.8 60, 82.3 70, 82 77.5 C 81.8 80.5, 79.5 81.2, 77 81 C 74.5 80.8, 72.5 81, 71.4 80.6 "
          "C 70.2 80.2, 70.1 78, 70.2 75.5 C 70.3 69, 70 63, 70.2 58 C 70.4 46.5, 61.5 37, 50 37.2 "
          "C 38.6 37.4, 29.8 46.8, 30 58.4 C 30.2 65, 29.8 71, 30 76 C 30.1 79, 31.2 80.8, 33.4 80.9 "
          "C 35.6 81, 37.4 80.6, 38.8 80.4 C 40 80.2, 40.3 78.6, 40.2 76.5 C 40.1 73, 39.9 70, 40 67 "
          "C 40.2 61, 44.6 56.4, 50.2 56.5 C 55.8 56.6, 60 61.2, 60.1 67.2 C 60.2 71.4, 59.8 75, 60 78")
B_ARCH = "M 22.5 80 C 22 67, 22.2 54, 23 45 C 25 26.5, 37.5 16, 51.2 16.3 C 65.6 16.7, 76.8 28, 77.6 45 C 78.1 55, 77.8 67, 78.3 79"
B_FLOOR = "M 13 85.2 C 30 84.4, 60 85.6, 87 84.6"
C_WORD = ("M 10 22 C 10.5 30, 10.6 40, 11 47 C 11.3 51, 14 51.5, 17 49.5 C 18.5 45, 19 40, 19.6 35.5 "
          "C 19.5 42, 19 49, 23.5 50.3 C 27 51, 28.6 46, 29.4 35.5 C 29 41, 28.8 47, 29.6 50.5 "
          "C 31 45, 32 38, 33.5 35.5 C 35 33.2, 39.5 33.2, 41 36 C 42 39, 41.6 45, 41.8 50.5 "
          "C 42 45, 42.3 39, 43.5 36 C 45 33.2, 49.8 33.2, 51.2 36 C 52.2 39, 51.8 45, 52 50.2 "
          "C 53 51, 55 50.5, 57 48 C 60 44.5, 63 40, 61.5 36.5 C 60 33.5, 55.5 35, 55.3 40 "
          "C 55 46, 57.5 50.8, 62 50.6 C 64.5 50.4, 66 49, 67 47 C 69.5 42, 72.5 30, 72.5 22 "
          "C 72.4 17, 69.5 17, 69 22 C 68.5 30, 69 40, 69.8 47 C 70.3 51, 73.5 51.5, 76 49")
C_CROSS = "M 5.5 31 C 10 30.4, 14.5 30.2, 19 30.6"
T_BAR = "M 13.5 24 C 31 22.4, 62 23.2, 86.5 21.6"
T_DOOR = "M 35.6 85 C 35.3 70, 35.6 56, 35.8 45 C 36 34, 42 27.8, 50.2 27.6 C 58.4 27.5, 64 33.6, 64.2 45 C 64.4 56, 64.1 70, 64.6 85"

def strokes():
    out = {}
    out["A"] = [gen.brush(gen.polyline(A_LINE), 3.4, seed=1, land=0.018, down=0.2, lift=0.08, lift_to=0.45)]
    out["B"] = [gen.brush(gen.polyline(B_ARCH), 6.6, seed=2, down=0.1, waver=0.05, land=0.04, lift=0.1), gen.brush(gen.polyline(B_FLOOR), 2.4, seed=5, land=0.2, lift=0.25)]
    out["C"] = [gen.brush(gen.polyline(T_BAR), 7.4, seed=3, land=0.05, lift=0.2, lift_to=0.4, down=0.0, waver=0.035, drift_k=0.05), gen.brush(gen.polyline(T_DOOR), 4.2, seed=4, land=0.03, down=0.2, lift=0.08, lift_to=0.5)]
    sp = gen.spiral(52, 53, 40, 2.6, 2.35, 200, stretch=1.08, drift=(3, 2.5), wobble=0.8)
    out["D"] = [gen.brush(sp, 3.8, seed=6, lift=0.62, lift_to=0.32, down=0.2)]
    return out, sp

def light(cx, cy, r, gid):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#{gid})"/>'

def symbols(st, sp, ink, glow_id):
    end = sp[-1]
    s = []
    s.append(f'<symbol id="A{ink[1:]}" viewBox="0 0 100 100">{light(50, 71, 11, glow_id)}' + "".join(f'<path d="{d}" fill="{ink}"/>' for d, _ in st["A"]) + "</symbol>")
    s.append(f'<symbol id="B{ink[1:]}" viewBox="0 0 100 100"><clipPath id="bclip{ink[1:]}"><path d="M 23 84 L 23 45 C 25 26.5, 37.5 16, 51.2 16.3 C 65.6 16.7, 76.8 28, 77.6 45 L 78 84 Z"/></clipPath>'
             f'<ellipse cx="50" cy="86" rx="34" ry="40" fill="url(#{glow_id})" clip-path="url(#bclip{ink[1:]})"/>' + "".join(f'<path d="{d}" fill="{ink}"/>' for d, _ in st["B"]) + "</symbol>")
    s.append(f'<symbol id="C{ink[1:]}" viewBox="0 0 100 100"><clipPath id="tclip{ink[1:]}"><path d="M 36.5 87 L 36.6 45 C 36.9 35, 42.6 28.8, 50.2 28.6 C 57.8 28.5, 63.1 34.4, 63.3 45 L 63.7 87 Z"/></clipPath>'
             f'<ellipse cx="50" cy="84" rx="19" ry="42" fill="url(#{glow_id})" clip-path="url(#tclip{ink[1:]})"/>' + "".join(f'<path d="{d}" fill="{ink}"/>' for d, _ in st["C"]) + "</symbol>")
    s.append(f'<symbol id="D{ink[1:]}" viewBox="0 0 100 100">{light(round(end[0], 1), round(end[1], 1), 10, glow_id)}' + "".join(f'<path d="{d}" fill="{ink}"/>' for d, _ in st["D"]) + "</symbol>")
    return "".join(s)

def sheet(name, st, sp):
    defs = (f'<radialGradient id="g"><stop offset="0" stop-color="{CORE}"/><stop offset="0.38" stop-color="{LAMP}" stop-opacity="0.95"/><stop offset="1" stop-color="{LAMP}" stop-opacity="0"/></radialGradient>'
            '<radialGradient id="gg"><stop offset="0" stop-color="#8E8D8A"/><stop offset="0.45" stop-color="#B9B8B5" stop-opacity="0.8"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>'
            '<linearGradient id="ib" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2A2A30"/><stop offset="1" stop-color="#0B0B0E"/></linearGradient>')
    syms = symbols(st, sp, CREAM, "g") + symbols(st, sp, "#2F2F2F", "gg")
    k = name
    body = [f'<rect width="1000" height="320" fill="#1B1B1F"/>',
            f'<rect x="10" y="10" width="300" height="300" rx="18" fill="#0B0B0E"/><use href="#{k}F2E8D8" x="30" y="30" width="260" height="260"/>',
            f'<rect x="330" y="10" width="200" height="200" rx="14" fill="#FFFFFF"/><use href="#{k}2F2F2F" x="350" y="30" width="160" height="160"/>']
    x = 560
    for size in (128, 64, 32, 16):
        y = 10 + (128 - size)
        if size <= 32: body.append(f'<rect x="{x - 4}" y="{y - 4}" width="{size + 8}" height="{size + 8}" fill="#3A3A40"/>')
        body.append(f'<rect x="{x}" y="{y}" width="{size}" height="{size}" rx="{size*0.225}" fill="url(#ib)"/><use href="#{k}F2E8D8" x="{x + size*0.12}" y="{y + size*0.12}" width="{size*0.76}" height="{size*0.76}"/>')
        x += size + 18
    # tiny greyscale (Notion's sidebar size)
    body.append(f'<rect x="560" y="170" width="140" height="60" rx="8" fill="#FFFFFF"/><use href="#{k}2F2F2F" x="572" y="182" width="36" height="36"/><use href="#{k}2F2F2F" x="620" y="190" width="20" height="20"/><use href="#{k}2F2F2F" x="652" y="194" width="14" height="14"/>')
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1000" height="320" viewBox="0 0 1000 320"><defs>{defs}{syms}</defs>{"".join(body)}</svg>'
    open(f"sheet-{k}.svg", "w").write(svg)

if __name__ == "__main__":
  st, sp = strokes()
  for k in "ABCD":
      sheet(k, st, sp)
      subprocess.run(["qlmanage", "-t", "-s", "1000", "-o", ".", f"sheet-{k}.svg"], capture_output=True)
  json.dump({k: [(d, round(L, 1)) for d, L in v] for k, v in st.items()}, open("strokes.json", "w"))
  print("sizes:", {k: [len(d) for d, _ in v] for k, v in st.items()})
