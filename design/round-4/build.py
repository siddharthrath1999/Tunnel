#!/usr/bin/env python3
"""Builds design round 4 from page.html and site.css: one long page to look at here, and the canvas's boards.

    build.py <assets folder> <out folder> [assets.json]

<out>/page.html is the whole page, with its pictures from the assets folder. With assets.json (name -> address on
the canvas), <out>/project gets canvas.json and one board per part, for a computer and for a phone.
"""
import json, pathlib, re, sys

here = pathlib.Path(__file__).parent
assets, out = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2])
apple = re.search(r'id="i-apple".*? d="([^"]+)"', (here / "../../site/index.html").read_text(), re.S).group(1)
css = (here / "site.css").read_text().strip()
page = (here / "page.html").read_text().replace("APPLE", apple)
fonts = ('<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="stylesheet" '
         'href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wdth,wght@12..96,75..100,400..800&amp;display=swap">')


def fill(text, where):
    return re.sub(r"\{([\w-]+\.\w+)\}", lambda m: where(m.group(1)), text)


out.mkdir(parents=True, exist_ok=True)
local = fill(page, lambda n: (assets / n).as_uri())
(out / "page.html").write_text(f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
                               f'<title>Tunnel</title>{fonts}<style>{css}</style></head><body><div class="t">{local}</div></body></html>')
if len(sys.argv) > 3:
    known, sizes = json.loads(pathlib.Path(sys.argv[3]).read_text()), json.loads((here / "sizes.json").read_text())
    project = out / "project"
    project.mkdir(exist_ok=True)
    boards, order = {}, []
    for phone in (False, True):
        y = 0
        for name, title, body in re.findall(r"<!-- part (\w+) \| (.*?) -->\n(.*?)(?=<!-- part |\Z)", page, re.S):
            file = ("Phone" + (name if name != "Main" else "First") if phone else name) + ".dc.html"
            w, h = (390 if phone else 1440), sizes[file]
            boards[file] = {"x": 1640 if phone else 0, "y": y, "w": w, "h": h, "title": title, "expand": "fill"}
            order.append(file)
            y += h + 120
            (project / file).write_text(f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Tunnel website: {title.split(" · ")[1]}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
{fonts}
<style>
{css}
</style>
</helmet>
<div class="t">
{fill(body.strip(), lambda n: known[n])}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{ renderVals() {{ return {{}}; }} }}
</script>
</body>
</html>
''')
    (project / "canvas.json").write_text(json.dumps({"v": 3, "createdOnFiles": {"v": 1, "at": "2026-12-29T08:00:00Z"}, "title": "Tunnel website, new design",
        "launch": {"view": "canvas"}, "pages": [], "boards": boards, "order": order, "notes": {"computer": {"x": 0, "y": -260, "text": "On a computer", "kind": "title1", "maxW": 1440}, "phone": {"x": 1640, "y": -260, "text": "On a phone", "kind": "title1", "maxW": 900}}, "designSystems": []}, ensure_ascii=False, indent=2))
