#!/usr/bin/env python3
"""The library's new look, drawn twice: A · Full picture and B · Framed. Three windows each: Home, Home further down
with a card opened, and Films with its filters. Writes pages to look at (build/round-5/pages) and the canvas's boards
(build/round-5/project), whose pictures are uploads (assets.json: file name to address).
  design/round-5/art.py first, then design/round-5/build.py"""
import json, pathlib
here = pathlib.Path(__file__).resolve().parent; work = here.parents[1] / "build/round-5"
assets = json.loads((here / "assets.json").read_text()) if (here / "assets.json").exists() else {}
CANVAS = False
def pic(name): return assets.get(name, name) if CANVAS else (work / ("scenes" if name in ("spring.jpg", "charge.jpg") else "art") / name).as_uri()
def wide(key): return pic(f"{key}-wide.jpg")
def tall(key): return pic(f"{key}-poster.jpg")

# ---- icons: plain strokes, as macOS's own symbols
P = {"search": '<circle cx="7" cy="7" r="4.6"/><path d="M10.5 10.5 14 14"/>', "home": '<path d="M2 7.6 8 2.4l6 5.2M3.6 6.6V13.4h8.8V6.6"/>', "film": '<rect x="1.8" y="3" width="12.4" height="10" rx="1.8"/><path d="M4.8 3v10M11.2 3v10M1.8 8h12.4"/>',
 "tv": '<rect x="1.6" y="2.8" width="12.8" height="8.6" rx="1.6"/><path d="M5.4 13.6h5.2"/>', "list": '<path d="M4 2.4h8v11.2L8 10.6l-4 3z"/>', "genre": '<rect x="2" y="2" width="5" height="5" rx="1.3"/><rect x="9" y="2" width="5" height="5" rx="1.3"/><rect x="2" y="9" width="5" height="5" rx="1.3"/><rect x="9" y="9" width="5" height="5" rx="1.3"/>',
 "drive": '<rect x="1.8" y="4" width="12.4" height="8" rx="2"/><path d="M4.4 9.4h4"/><circle cx="11.6" cy="9.4" r=".5"/>', "cloud": '<path d="M4.4 12.4a2.9 2.9 0 0 1-.2-5.8 4 4 0 0 1 7.7-.3 3.1 3.1 0 0 1-.1 6.1z"/>', "folder": '<path d="M1.8 12.4V4.2c0-.7.5-1.2 1.2-1.2h3l1.4 1.6h5.6c.7 0 1.2.5 1.2 1.2v6.6c0 .4-.4.8-.8.8H2.6c-.4 0-.8-.4-.8-.8z"/>',
 "plus": '<path d="M8 2.6v10.8M2.6 8h10.8"/>', "info": '<circle cx="8" cy="8" r="6"/><path d="M8 7.2v4M8 4.9v.1"/>', "check": '<path d="m3 8.6 3.4 3.4L13 4.6"/>', "side": '<rect x="1.6" y="2.8" width="12.8" height="10.4" rx="2.2"/><path d="M6.2 2.8v10.4"/>', "down": '<path d="m4 6 4 4 4-4"/>', "right": '<path d="m6 3.6 4.4 4.4L6 12.4"/>',
 "again": '<path d="M3 8a5 5 0 1 0 1.6-3.7M4.4 1.8v2.8h2.8"/>', "sound": '<path d="M2.4 6.2v3.6h2.2L8 12.6V3.4L4.6 6.2zM10.4 5.8a3 3 0 0 1 0 4.4M12.2 4a5.6 5.6 0 0 1 0 8"/>', "sort": '<path d="M4.6 3v10M2.4 10.8 4.6 13l2.2-2.2M11.4 13V3M9.2 5.2 11.4 3l2.2 2.2"/>', "x": '<path d="m4 4 8 8M12 4l-8 8"/>'}
def icon(name, size=16, width=1.4): return f'<svg aria-hidden="true" width="{size}" height="{size}" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round">{P[name]}</svg>'
PLAY = '<svg aria-hidden="true" width="13" height="13" viewBox="0 0 16 16" fill="currentColor"><path d="M3.4 1.9c0-.9 1-1.4 1.7-.9l9 6.1c.7.4.7 1.4 0 1.8l-9 6.1c-.7.5-1.7 0-1.7-.9z"/></svg>'

CSS = """body{margin:0}button{font:inherit;color:inherit;border:0;background:none;padding:0;cursor:default}
.win{position:relative;width:1440px;height:900px;overflow:hidden;border-radius:14px;color:#fff;font:400 14px/1.35 -apple-system,'SF Pro Text',system-ui,sans-serif;-webkit-font-smoothing:antialiased}
.win *{box-sizing:border-box}.win img{display:block}.shade{position:absolute;inset:0}
.side{position:absolute;left:10px;top:10px;bottom:10px;width:208px;padding:14px 10px 12px;border-radius:20px;display:flex;flex-direction:column;gap:2px;z-index:5}
.lights{display:flex;gap:8px;padding:2px 6px 16px;align-items:center}.lights i{width:12px;height:12px;border-radius:6px}.lights span{margin-left:auto;color:rgba(255,255,255,.6);height:16px}
.find{display:flex;align-items:center;gap:8px;height:32px;padding:0 10px;margin-bottom:12px;border-radius:16px;background:rgba(255,255,255,.09);color:rgba(255,255,255,.62);font-size:13px}
.item{display:flex;align-items:center;gap:11px;height:34px;padding:0 10px;border-radius:10px;color:rgba(255,255,255,.78);font-size:14px;font-weight:500;width:100%;text-align:left}.item svg{opacity:.8}.item.on{background:rgba(255,255,255,.13);color:#fff}.item.on svg{color:#f7b548;opacity:1}.item em{margin-left:auto;font-style:normal;height:14px;opacity:.55}
.label{padding:18px 10px 5px;font-size:11.5px;font-weight:600;color:rgba(255,255,255,.5)}
.row{position:absolute;left:0;right:0}.row h2{margin:0;display:flex;align-items:center;gap:6px;font-size:19px;font-weight:650;letter-spacing:-.01em}.row h2 svg{opacity:.45}
.cards{display:flex}.card{position:relative;flex:none;overflow:hidden;aspect-ratio:16/9;background:#1a1b20}.card img{width:100%;height:100%;object-fit:cover}.card u{position:absolute;left:10px;right:10px;bottom:8px;height:3px;border-radius:2px;background:rgba(255,255,255,.32)}.card u i{display:block;height:3px;border-radius:2px;background:#f7b548}
.under{margin-top:8px;font-size:13px;color:rgba(255,255,255,.62);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.under b{color:rgba(255,255,255,.92);font-weight:550}
.btn{display:inline-flex;align-items:center;gap:9px;height:42px;padding:0 20px;border-radius:21px;font-weight:600;font-size:15px;white-space:nowrap}.btn.play{background:#f7b548;color:#1d1402}.btn.glass,.dot{background:rgba(255,255,255,.14);box-shadow:inset 0 0 0 1px rgba(255,255,255,.1)}.dot{display:inline-flex;align-items:center;justify-content:center;width:42px;height:42px;border-radius:21px}.dot.s{width:36px;height:36px}.btn.s{height:36px;padding:0 17px;font-size:14px}
.facts{display:flex;align-items:center;gap:8px;font-size:14px;color:rgba(255,255,255,.84)}.facts s{text-decoration:none;opacity:.45}.age{padding:1px 6px;border-radius:5px;box-shadow:inset 0 0 0 1px rgba(255,255,255,.45);font-size:12px;font-weight:600}
.tags{display:flex;flex-wrap:wrap;gap:6px}.tag{padding:3px 8px;border-radius:7px;background:rgba(255,255,255,.1);font-size:12px;font-weight:550;color:rgba(255,255,255,.88)}
.pill{display:inline-flex;align-items:center;gap:7px;height:34px;padding:0 13px;border-radius:17px;background:rgba(255,255,255,.09);font-size:13.5px;font-weight:550;color:rgba(255,255,255,.86);white-space:nowrap}.pill svg{opacity:.65}.pill.on{background:#f7b548;color:#1d1402}.pill.on svg{opacity:1}
.menu{position:absolute;z-index:9;border-radius:16px;padding:7px;background:#2a2b32;box-shadow:0 24px 60px rgba(0,0,0,.6),inset 0 0 0 1px rgba(255,255,255,.12)}.menu button{display:flex;align-items:center;gap:9px;width:100%;height:32px;padding:0 11px;border-radius:9px;font-size:13.5px;color:rgba(255,255,255,.88);text-align:left}.menu button i{width:14px;height:14px;color:#f7b548}.menu button em{margin-left:auto;font-style:normal;color:rgba(255,255,255,.55);font-size:12.5px}.menu button.on{background:rgba(255,255,255,.1)}
.grid{position:absolute;display:grid}.film{min-width:0}.film .p{position:relative;aspect-ratio:2/3;overflow:hidden;background:#1a1b20}.film img{width:100%;height:100%;object-fit:cover}.film .t{margin-top:8px;font-size:13px;font-weight:550;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.film .q{font-size:12px;color:rgba(255,255,255,.6);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tick{position:absolute;right:8px;top:8px;width:22px;height:22px;border-radius:11px;background:rgba(10,10,12,.66);display:flex;align-items:center;justify-content:center;color:#f7b548}
"""

def side(chosen, look):
    def item(symbol, name, after=""): return f'<button class="item{" on" if name == chosen else ""}">{icon(symbol)}{name}{after}</button>'
    glass = "background:rgba(24,25,30,.62);backdrop-filter:blur(40px) saturate(1.5);-webkit-backdrop-filter:blur(40px) saturate(1.5);box-shadow:inset 0 0 0 1px rgba(255,255,255,.1),0 12px 40px rgba(0,0,0,.35)" if look == "a" else "background:rgba(255,255,255,.045)"
    return (f'<nav class="side" style="{glass}" aria-label="Library"><div class="lights"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i><span>{icon("side")}</span></div>'
        f'<div class="find">{icon("search", 14)}Films, shows, people</div>'
        + item("home", "Home") + item("film", "Films") + item("tv", "Shows") + item("list", "My List") + item("genre", "Genres", f"<em>{icon('right', 14)}</em>")
        + '<div class="label">Places</div>' + item("drive", "Samsung T7") + item("cloud", "Google Drive") + item("folder", "Movies")
        + f'<div style="margin-top:auto">{item("plus", "Add Films and Shows")}</div></nav>')

def card(key, w, radius, line="", progress=None, dim=False):
    bar = f'<u><i style="width:{progress}%"></i></u>' if progress else ""
    text = f'<div class="under">{line}</div>' if line else ""
    return f'<div style="width:{w}px;flex:none{";opacity:.5" if dim else ""}"><div class="card" style="border-radius:{radius}px"><img src="{wide(key)}" alt="">{bar}</div>{text}</div>'

LOOK = {"a": dict(left=250, card=268, gap=16, radius=12), "b": dict(left=246, card=218, gap=12, radius=16)}
def row(look, title, top, keys, lines=None, progress=None):
    l = LOOK[look]; cards = "".join(card(k, l["card"], l["radius"], (lines or {}).get(k, ""), (progress or {}).get(k)) for k in keys)
    return f'<section class="row" style="top:{top}px"><h2 style="padding-left:{l["left"]}px">{title}{icon("right", 13, 1.9)}</h2><div class="cards" style="gap:{l["gap"]}px;margin:11px 0 0 {l["left"]}px">{cards}</div></section>'

WATCHING = (["charge", "carto", "ferry", "steel", "llama", "north"], {"charge": "<b>Charge</b> · 2 min left", "carto": "<b>S1 · E2</b> True North · 31 min left", "ferry": "<b>Midnight Ferry</b> · 1 h 14 min left", "steel": "<b>Tears of Steel</b> · 5 min left", "llama": "<b>S1 · E3</b> Llamigos · next", "north": "<b>Northbound</b> · 48 min left"}, {"charge": 46, "carto": 38, "ferry": 34, "steel": 58, "north": 62})
STORY = "A shepherd girl and her dog face ancient spirits, to keep the wheel of life turning."

def home(look):
    keys, lines, progress = WATCHING
    if look == "a":
        return ("Home", "#0b0d13", f'''<img src="{pic('spring.jpg')}" alt="" style="position:absolute;left:150px;top:0;width:1530px;height:640px;object-fit:cover;object-position:50% 30%;-webkit-mask-image:linear-gradient(to right,transparent,#000 24%);mask-image:linear-gradient(to right,transparent,#000 24%)">
<div class="shade" style="background:linear-gradient(to top,#0b0d13 31%,rgba(11,13,19,.86) 38%,rgba(11,13,19,.2) 60%,transparent 76%)"></div><div class="shade" style="height:640px;background:linear-gradient(to right,rgba(11,13,19,.62) 14%,rgba(11,13,19,.32) 40%,transparent 62%)"></div>
{side("Home", look)}
<div style="position:absolute;left:250px;top:208px;width:560px;display:flex;flex-direction:column;gap:14px"><h1 style="margin:0 0 6px;font:400 104px/1 Didot,'Bodoni 72',serif;letter-spacing:.01em;color:#fff4dc;text-shadow:0 3px 24px rgba(0,0,0,.35)">Spring</h1>
<div class="facts"><span>Fantasy</span><s>·</s><span>2019</span><s>·</s><span>8 min</span><s>·</s><span class="age">PG</span><s>·</s><span>1080p</span></div>
<p style="margin:0;font-size:16px;line-height:1.45;color:rgba(255,255,255,.86);max-width:400px">{STORY}</p>
<div style="display:flex;gap:10px;margin-top:6px"><button class="btn play">{PLAY}Play</button><button class="btn glass">{icon("info", 17)}More Info</button><button class="dot" aria-label="Add to My List">{icon("plus", 17)}</button></div></div>
<div style="position:absolute;right:36px;top:474px;display:flex;gap:7px;align-items:center"><i style="width:22px;height:5px;border-radius:3px;background:#fff"></i>{'<i style="width:5px;height:5px;border-radius:3px;background:rgba(255,255,255,.42)"></i>' * 4}</div>
{row(look, "Continue Watching", 552, keys[:5], lines, progress)}{row(look, "My List", 804, ["signal", "garden", "canal", "rail", "sun"])}''')
    return ("Home", "#0a0c12", f'''<img src="{pic('spring.jpg')}" alt="" style="position:absolute;left:-60px;top:-120px;width:1560px;height:820px;object-fit:cover;filter:blur(70px) saturate(1.5);opacity:.62">
<div class="shade" style="background:linear-gradient(to top,#0a0c12 26%,rgba(10,12,18,.35) 62%,rgba(10,12,18,.18))"></div>
{side("Home", look)}
<div style="position:absolute;left:246px;top:26px;width:1168px;height:508px;border-radius:28px;overflow:hidden;box-shadow:0 30px 80px rgba(0,0,0,.45)"><img src="{pic('spring.jpg')}" alt="" style="width:1168px;height:508px;object-fit:cover;object-position:50% 40%">
<div class="shade" style="background:linear-gradient(to top,rgba(8,12,24,.86),rgba(8,12,24,.3) 46%,transparent 70%)"></div><div class="shade" style="border-radius:28px;box-shadow:inset 0 0 0 1px rgba(255,255,255,.16)"></div>
<div style="position:absolute;left:38px;bottom:34px;width:560px;display:flex;flex-direction:column;gap:12px"><h1 style="margin:0 0 6px;font:400 92px/1 Didot,'Bodoni 72',serif;letter-spacing:.01em;color:#fff4dc;text-shadow:0 3px 24px rgba(0,0,0,.35)">Spring</h1>
<div class="facts"><span>Fantasy</span><s>·</s><span>2019</span><s>·</s><span>8 min</span><s>·</s><span class="age">PG</span><s>·</s><span>1080p</span></div>
<p style="margin:0;font-size:15.5px;line-height:1.45;color:rgba(255,255,255,.88);max-width:370px">{STORY}</p>
<div style="display:flex;gap:10px;margin-top:6px"><button class="btn play">{PLAY}Play</button><button class="btn glass">{icon("info", 17)}More Info</button><button class="dot" aria-label="Add to My List">{icon("plus", 17)}</button></div></div>
<div style="position:absolute;right:30px;bottom:34px;display:flex;gap:9px;align-items:flex-end">{"".join(f'<img src="{wide(k)}" alt="" style="width:92px;height:52px;object-fit:cover;border-radius:9px;{s}">' for k, s in (("spring", "box-shadow:0 0 0 2px #fff"), ("garden", "opacity:.72"), ("signal", "opacity:.72"), ("rail", "opacity:.72")))}</div></div>
{row(look, "Continue Watching", 562, keys[:6], lines, progress)}{row(look, "My List", 772, ["signal", "garden", "canal", "rail", "sun", "copper"])}''')

TAGS = "".join(f'<span class="tag">{t}</span>' for t in ("4K", "Dolby Vision", "Dolby Atmos", "Audio description", "Subtitles in 6 languages"))
def opened(look):
    second = [("Recently Added", ["lookout", "circuit", "fog", "room", "meadow", "night"]), ("Because You Watched Spring", ["lowcloud", "sprite", "cotton", "fern", "snail", "light"]), ("Science Fiction", ["steel", "green", "sun", "fires", "charge", "circuit"]), ("Films With Ada Quill", ["ferry", "north", "master", "moons", "diner", "desk"]), ("Watch It Again", ["copper", "camp", "cliff", "bush", "sprite", "spring"])]
    if look == "a":
        rows = "".join(row(look, t, 28 + i * 212, k[:5]) for i, (t, k) in enumerate(second[:5]))
        panel = f'''<div style="position:absolute;left:470px;top:190px;width:396px;border-radius:18px;overflow:hidden;background:#1b1e26;box-shadow:0 30px 90px rgba(0,0,0,.75),0 0 0 1px rgba(255,255,255,.14);z-index:6"><div style="position:relative"><img src="{wide('sprite')}" alt="Sprite Fright" style="width:396px;height:223px;object-fit:cover"><span class="dot s" style="position:absolute;right:12px;bottom:12px;background:rgba(10,10,14,.55)">{icon("sound", 16)}</span></div>
<div style="padding:14px 16px 16px;display:flex;flex-direction:column;gap:11px"><div style="display:flex;gap:8px"><button class="btn play s">{PLAY}Play</button><button class="dot s" aria-label="In My List" style="color:#f7b548">{icon("check", 16, 1.8)}</button><button class="dot s" aria-label="Start Over">{icon("again", 16)}</button><button class="dot s" aria-label="More Info" style="margin-left:auto">{icon("down", 16, 1.7)}</button></div>
<div class="facts" style="font-size:13.5px"><span>2021</span><s>·</s><span>10 min</span><s>·</s><span class="age">12</span><s>·</s><span>Comedy, Horror</span></div><div class="tags">{TAGS}</div></div></div>'''
        return ("Home", "#0b0d13", f'<div class="shade" style="background:radial-gradient(900px 700px at 46% 42%,rgba(46,58,30,.42),transparent)"></div>{rows}{side("Home", look)}{panel}')
    rows = "".join(row(look, t, 30 + i * 181, k) for i, (t, k) in enumerate(second[:5]))
    panel = f'''<div style="position:absolute;left:369px;top:150px;width:432px;height:420px;border-radius:26px;overflow:hidden;box-shadow:0 0 120px rgba(150,170,50,.34),0 34px 90px rgba(0,0,0,.7);z-index:6"><img src="{tall('sprite')}" alt="" style="position:absolute;inset:0;width:432px;height:420px;object-fit:cover;filter:blur(30px);transform:scale(1.2)"><img src="{wide('sprite')}" alt="Sprite Fright" style="position:absolute;left:0;top:0;width:432px;height:243px;object-fit:cover;-webkit-mask-image:linear-gradient(#000 84%,transparent);mask-image:linear-gradient(#000 84%,transparent)">
<div class="shade" style="background:linear-gradient(to top,rgba(20,22,8,.95) 32%,rgba(20,22,8,.7) 42%,transparent 54%)"></div><div class="shade" style="border-radius:26px;box-shadow:inset 0 0 0 1px rgba(255,255,255,.2)"></div><span class="dot s" style="position:absolute;right:14px;top:14px;background:rgba(10,10,14,.5)">{icon("sound", 16)}</span>
<div style="position:absolute;left:22px;right:22px;bottom:20px;display:flex;flex-direction:column;gap:12px"><div class="facts" style="font-size:13.5px"><span>2021</span><s>·</s><span>10 min</span><s>·</s><span class="age">12</span><s>·</s><span>Comedy, Horror</span></div><div class="tags">{TAGS}</div>
<div style="display:flex;gap:8px;margin-top:2px"><button class="btn play s" style="flex:1;justify-content:center">{PLAY}Play</button><button class="dot s" aria-label="In My List" style="color:#f7b548">{icon("check", 16, 1.8)}</button><button class="dot s" aria-label="Start Over">{icon("again", 16)}</button><button class="dot s" aria-label="More Info">{icon("info", 17)}</button></div></div></div>'''
    return ("Home", "#0a0c12", f'<div class="shade" style="background:radial-gradient(1000px 760px at 41% 40%,rgba(110,124,36,.4),transparent 72%)"></div>{rows}{side("Home", look)}{panel}')

FILMS = [("lookout", "The Lookout", "2025 · 4K · Dolby Vision"), ("circuit", "Night Circuit", "2025 · 4K · HDR10"), ("fog", "Above the Fog", "2024 · 4K · Dolby Vision"), ("room", "Room Nine", "2024 · 1080p"), ("meadow", "The Long Meadow", "2026 · 4K"), ("night", "Night Shift", "2023 · 1080p"), ("light", "The Last Lighthouse", "2025 · 4K · HDR10"),
 ("sprite", "Sprite Fright", "2021 · 4K · Dolby Vision"), ("master", "Harbour Master", "2022 · 1080p"), ("ferry", "Midnight Ferry", "2026 · 4K · Dolby Vision"), ("cotton", "Cotton Season", "2020 · 1080p"), ("green", "Green Room", "2024 · 4K"), ("rail", "Northern Line", "2019 · 1080p"), ("copper", "Salt and Copper", "2023 · 4K · HDR10"),
 ("steel", "Tears of Steel", "2012 · 4K"), ("spring", "Spring", "2019 · 1080p"), ("fern", "Deep Fern", "2023 · 4K · Dolby Vision"), ("canal", "Canal Street", "2018 · 1080p"), ("sun", "Second Sun", "2025 · 4K · Dolby Vision"), ("moons", "Paper Moons", "2024 · 1080p"), ("desk", "The Draughtsman", "2021 · 4K")]
DARK = [f for f in FILMS if f[0] not in ("sprite", "night", "steel", "spring", "moons")] + [("signal", "Last Signal", "2024 · 4K · Dolby Vision"), ("cliff", "Cliffside", "2017 · 1080p")] # (drama and thriller, for its filter)
WATCHED = {"room", "sprite", "steel", "cotton"}
def film(entry, radius):
    key, title, quality = entry
    tick = f'<span class="tick">{icon("check", 13, 2)}</span>' if key in WATCHED else ""
    return f'<div class="film"><div class="p" style="border-radius:{radius}px"><img src="{tall(key)}" alt="">{tick}</div><div class="t">{title}</div><div class="q">{quality}</div></div>'

def films(look):
    def pill(text, on=False, more=True): return f'<button class="pill{" on" if on else ""}">{text}{icon("x" if on else "down", 12, 1.9) if more else ""}</button>'
    if look == "a":
        bar = pill("Genre") + pill("4K", True) + pill("Year") + pill("Length") + pill("Not watched", more=False) + pill("Where it is")
        menu = "".join(f'<button class="{"on" if i == 0 else ""}"><i>{icon("check", 14, 2) if i == 0 else ""}</i>{t}<em>{e}</em></button>' for i, (t, e) in enumerate((("Recently added", ""), ("Title", "A to Z"), ("Year", "Newest first"), ("Score", "Highest first"), ("Length", "Shortest first"), ("Last watched", ""))))
        return ("Films", "#0b0d13", f'''<div class="shade" style="background:radial-gradient(1200px 420px at 60% -8%,rgba(64,80,120,.38),transparent)"></div>{side("Films", look)}
<div style="position:absolute;left:250px;top:30px;right:36px"><div style="display:flex;align-items:baseline;gap:12px"><h1 style="margin:0;font-size:36px;font-weight:700;letter-spacing:-.02em;line-height:1.15">Films</h1><span style="color:rgba(255,255,255,.6);font-size:15px">64 of 212</span></div>
<div style="display:flex;gap:8px;margin-top:16px;align-items:center">{bar}<button class="pill" style="margin-left:auto;background:rgba(255,255,255,.16)">{icon("sort", 14)}Recently added</button></div></div>
<div class="menu" style="right:36px;top:136px;width:246px">{menu}</div>
<div class="grid" style="left:250px;top:156px;width:1154px;grid-template-columns:repeat(7,minmax(0,1fr));gap:22px 18px">{"".join(film((k, t, q.replace("1080p", "4K")), 12) for k, t, q in FILMS)}</div>''')
    genres = [("Drama", 71, 1), ("Thriller", 38, 1), ("Comedy", 34, 0), ("Science Fiction", 29, 0), ("Animation", 24, 0), ("Adventure", 22, 0), ("Family", 19, 0), ("Horror", 14, 0), ("Documentary", 11, 0), ("Music", 6, 0)]
    menu = "".join(f'<button class="{"on" if on else ""}"><i>{icon("check", 14, 2) if on else ""}</i>{name}<em>{n}</em></button>' for name, n, on in genres)
    bar = pill("Drama, Thriller", True) + pill("Quality") + pill("Year") + pill("Length") + pill("Not watched", more=False) + pill("Where it is")
    return ("Films", "#0a0c12", f'''<img src="{tall('lookout')}" alt="" style="position:absolute;left:180px;top:-260px;width:1300px;height:760px;object-fit:cover;filter:blur(90px) saturate(1.3);opacity:.34"><div class="shade" style="background:linear-gradient(to top,#0a0c12 40%,transparent)"></div>{side("Films", look)}
<div style="position:absolute;left:246px;top:30px;right:26px;display:flex;align-items:center;gap:8px"><h1 style="margin:0 10px 0 0;font-size:28px;font-weight:700;letter-spacing:-.02em;line-height:1.2">Films</h1>{bar}<span style="margin-left:auto;color:rgba(255,255,255,.62);font-size:13.5px">96 of 212</span><button class="pill">{icon("sort", 14)}Recently added</button></div>
<div class="menu" style="left:330px;top:74px;width:400px;display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:1px 4px;border-radius:20px">{menu}</div>
<div class="grid" style="left:246px;top:92px;width:1168px;grid-template-columns:repeat(6,minmax(0,1fr));gap:22px 20px">{"".join(film(f, 18) for f in DARK)}</div>''')

BOARDS = [("Main", "a", "Home", home), ("A-Opened", "a", "Home, further down, a card opened", opened), ("A-Films", "a", "Films, sorting", films), ("B-Home", "b", "Home", home), ("B-Opened", "b", "Home, further down, a card opened", opened), ("B-Films", "b", "Films, filtering", films)]
def page(name, title, colour, inner, canvas):
    body = f'<div class="win" style="background:{colour}">{inner}</div>'
    if not canvas: return f'<!doctype html><html lang="en"><meta charset="utf-8"><title>{title}</title><style>{CSS}</style><body style="background:{colour}">{body}</body></html>'
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>
{CSS}</style>
</helmet>
{body}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":1440,"height":900}}}}'>
class Component extends DCLogic {{
renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
'''
for folder, canvas in (("pages", False), ("project", True)):
    CANVAS = canvas; (work / folder).mkdir(parents=True, exist_ok=True)
    for name, look, title, make in BOARDS:
        _, colour, inner = make(look)
        (work / folder / (f"{name}.dc.html" if canvas else f"{name}.html")).write_text(page(name, f"{look.upper()} · {title}", colour, inner, canvas))
print("boards", len(BOARDS))
