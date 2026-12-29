#!/usr/bin/env python3
"""Artwork for the drawings: wide cards (16:9) and posters (2:3) with their titles lettered on them, from scenes of
Blender Studio's open films (scenes.sh) and our own made-up films (testdata/demo/art). Titles over the open films'
scenes are made up, but for the films' own. Writes build/round-5/art/<key>-wide.jpg and <key>-poster.jpg.
  design/round-5/art.py"""
import pathlib, subprocess, html
root = pathlib.Path(__file__).resolve().parents[2]
work = root / "build/round-5"; out = work / "art"; out.mkdir(parents=True, exist_ok=True)
demo = root / "testdata/demo/art"

F = {  # lettering styles
 "didot": "font-family:Didot;letter-spacing:.02em", "didotcaps": "font-family:Didot;text-transform:uppercase;letter-spacing:.14em",
 "futura": "font-family:Futura;font-weight:500;text-transform:uppercase;letter-spacing:.2em", "futurabold": "font-family:Futura;font-weight:700;letter-spacing:-.01em",
 "din": "font-family:'DIN Condensed';font-weight:700;text-transform:uppercase;letter-spacing:.03em;line-height:.88",
 "impact": "font-family:Impact;text-transform:uppercase;letter-spacing:.01em;line-height:.92", "basker": "font-family:Baskerville;font-style:italic;font-weight:600",
 "gill": "font-family:'Gill Sans';font-weight:300;text-transform:uppercase;letter-spacing:.24em", "rock": "font-family:Rockwell;font-weight:700",
 "bodoni": "font-family:'Bodoni 72';font-weight:700;letter-spacing:-.01em;line-height:.95", "hoefler": "font-family:'Hoefler Text';font-weight:900;font-style:italic",
 "clar": "font-family:'Superclarendon';font-weight:900;line-height:.95", "caslon": "font-family:'Big Caslon'", "copper": "font-family:Copperplate;font-weight:700",
 "type": "font-family:'American Typewriter';font-weight:600", "phos": "font-family:Phosphate;text-transform:uppercase;letter-spacing:.02em", "iowan": "font-family:'Iowan Old Style';font-weight:700",
}
# key: title as lettered, style, size on a 640-wide card, colour, scene, focus of the wide cut, focus of the poster, poster's scene if another
S = {
 "spring": ("Spring", "didot", 92, "#fff4dc", "spring", "50% 40%", "36% 50%", "girl"),
 "sprite": ("Sprite<br>Fright", "clar", 62, "#ffe04d", "sprite", "50% 50%", "36% 50%", None),
 "charge": ("Charge", "futura", 58, "#c9fff0", "charge", "50% 40%", "28% 50%", None),
 "steel": ("Tears of Steel", "din", 86, "#eaf2ff", "steel", "50% 50%", "56% 50%", None),
 "llama": ("Caminandes", "phos", 70, "#ffffff", "llama", "50% 50%", "50% 50%", None),
 "fog": ("Above the Fog", "caslon", 64, "#e8efff", "fog", "50% 50%", "56% 50%", None),
 "fern": ("Deep Fern", "gill", 46, "#d9fffb", "fern", "50% 50%", "72% 50%", None),
 "lowcloud": ("Low Cloud", "basker", 72, "#ffffff", "lowcloud", "50% 50%", "72% 50%", None),
 "cotton": ("Cotton Season", "hoefler", 60, "#fffbe8", "cotton", "50% 50%", "60% 50%", None),
 "meadow": ("The Long<br>Meadow", "iowan", 58, "#fff6cf", "meadow", "50% 50%", "22% 50%", None),
 "snail": ("Slow Road", "rock", 66, "#ffe681", "snail", "50% 50%", "67% 50%", None),
 "camp": ("Campfire<br>Rules", "type", 54, "#ffcf87", "camp", "50% 50%", "57% 50%", None),
 "night": ("Night Shift", "impact", 80, "#b6ff7a", "night", "50% 50%", "38% 50%", None),
 "desk": ("The Draughtsman", "didotcaps", 40, "#ffd9b0", "desk", "50% 50%", "40% 50%", None),
 "green": ("Green Room", "futurabold", 70, "#d5fff2", "green", "50% 50%", "24% 50%", None),
 "master": ("Harbour Master", "copper", 54, "#ffe4b8", "master", "50% 50%", "57% 50%", None),
 "signal": ("Last Signal", "gill", 46, "#ffdfb5", "signal", "50% 50%", "62% 50%", None),
 "canal": ("Canal Street", "bodoni", 74, "#ffffff", "canal", "50% 50%", "46% 50%", None),
 "circuit": ("Night Circuit", "din", 88, "#ff9df0", "circuit", "50% 50%", "38% 50%", None),
 "lookout": ("The Lookout", "impact", 76, "#fff1d6", "lookout", "50% 50%", "28% 50%", None),
 "room": ("Room Nine", "didotcaps", 50, "#ffe7bd", "room", "50% 50%", "74% 50%", None),
 "rail": ("Northern Line", "futura", 40, "#ffffff", "rail", "50% 50%", "42% 50%", None),
 "cliff": ("Cliffside", "caslon", 82, "#ffffff", "cliff", "50% 50%", "88% 50%", None),
 "bush": ("One Green<br>Thing", "clar", 52, "#fff3cf", "bush", "50% 50%", "50% 50%", None),
 "sun": ("Second Sun", "gill", 48, "#ffffff", "sun", "50% 50%", "60% 50%", None),
}
D = { "ferry": "Midnight Ferry (2026)", "north": "Northbound (2026)", "copper": "Salt and Copper (2023)", "fires": "Signal Fires (2022)", "garden": "The Glass Garden (2024)", "light": "The Last Lighthouse (2025)",
      "moons": "Paper Moons (2024)", "diner": "Golden Hour Diner (2023)", "carto": "The Cartographers" }

def sheet(kind, w, h, across):
    cells = []
    for key, (title, style, size, colour, scene, wide, tall, other) in S.items():
        src = work / "scenes" / f"{(other if kind == 'poster' and other else scene)}.jpg"
        px = size if kind == "wide" else size * .74
        words = title if kind == "wide" else title.replace(" ", "<br>") if "<br>" not in title and len(title) > 8 else title
        place = "left:34px;right:34px;bottom:50px" if kind == "wide" else "left:20px;right:20px;bottom:34px;text-align:center"
        cells.append((key, f'<img src="{src}" style="object-position:{wide if kind == "wide" else tall}"><i></i><b style="{F[style]};font-size:{px}px;color:{colour};{place}">{words}</b>'))
    for key, name in D.items():
        if kind == "wide": cells.append((key, f'<img src="{demo}/{name}-fanart.jpg"><i class="soft"></i><img class="logo" src="{demo}/{name}-clearlogo.png">'))
        else: cells.append((key, f'<img src="{demo}/{name}-poster.jpg">'))
    rows = -(-len(cells) // across)
    page = work / f"{kind}.html"
    page.write_text(f'''<meta charset="utf-8"><style>body{{margin:0;background:#000;width:{w*across}px;height:{h*rows}px;display:grid;grid-template-columns:repeat({across},{w}px);grid-auto-rows:{h}px}}
div{{position:relative;overflow:hidden}}img{{position:absolute;inset:0;width:100%;height:100%;object-fit:cover}}
i{{position:absolute;inset:0;background:linear-gradient(to top,rgba(0,0,0,.74),rgba(0,0,0,.34) 38%,transparent 66%)}}i.soft{{background:linear-gradient(to top,rgba(0,0,0,.6),transparent 55%)}}
b{{position:absolute;font-weight:400;line-height:1;text-shadow:0 2px 14px rgba(0,0,0,.45)}}img.logo{{inset:auto;left:34px;bottom:48px;width:auto;height:auto;max-width:330px;max-height:110px;filter:drop-shadow(0 2px 10px rgba(0,0,0,.5))}}</style>'''
        + "".join(f"<div>{inner}</div>" for _, inner in cells))
    shot = work / f"{kind}.png"
    subprocess.run(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", f"--user-data-dir={work}/chrome",
        f"--window-size={w*across},{h*rows}", "--force-device-scale-factor=1", f"--screenshot={shot}", page.as_uri()], check=True, stderr=subprocess.DEVNULL, timeout=90)
    args = ["/opt/homebrew/bin/ffmpeg", "-v", "error", "-y", "-i", str(shot)]
    split = f"[0]split={len(cells)}" + "".join(f"[s{i}]" for i in range(len(cells))) + ";" + ";".join(f"[s{i}]crop={w}:{h}:{(i%across)*w}:{(i//across)*h}[c{i}]" for i in range(len(cells)))
    args += ["-filter_complex", split]
    for i, (key, _) in enumerate(cells): args += ["-map", f"[c{i}]", "-frames:v", "1", "-q:v", "3", str(out / f"{key}-{kind}.jpg")]
    subprocess.run(args, check=True)
    print(kind, len(cells))

sheet("wide", 640, 360, 6)
sheet("poster", 400, 600, 9)
