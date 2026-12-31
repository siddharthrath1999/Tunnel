#!/usr/bin/env python3
"""Makes the website's Help (site/help): one page for each file in help/, in two depths: plain first, then the details.

  scripts/make-help.py          write the pages, and what the search looks through (site/help/search.json)
  scripts/make-help.py --check  say whether they're up to date

A page's words are in help/<page>.md, in a small part of Markdown, with a few lines of its own:
  [[Play]] something to click · {Return} a key · `S01E02` something to type or a file's name
  film: name | what it shows | whose it is   a film from site/assets/home (or guides/name, player/name)
  picture: name | what it shows           a picture from site/assets/help
  art: tune | caption                     something drawn here
  = The details | a line under it         the second depth begins; "= If something isn’t right" holds questions (? …)
The bar at the top, the footer and the icons come from the install guide's page, so there's one of each to keep.
"""
import html, json, pathlib, random, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE, WORDS = ROOT / "site", ROOT / "help"
UP = "../../"
install = (SITE / "install" / "index.html").read_text()

# Every page there is, in the order one would read them. A page without a file in help/ is a guide (site/guides), or still to come.
GROUPS = [
    ("Start here", [("install", "Install Tunnel", "install/"), ("add-films", "Add your films", None), ("first-evening", "Your first evening", None)]),
    ("Watching", [("player", "The player", None), ("keys", "Keys and gestures", None), ("skip-intro", "Skip Intro, Credits and Up Next", None),
                  ("subtitles", "Subtitles", None), ("make-subtitles", "Make and translate subtitles", None), ("sound", "Clearer voices, quieter nights", None),
                  ("lip-sync", "Lip Sync", None), ("tv", "Watch on your TV", "guides/tv/")]),
    ("Your library", [("home", "Home and Continue Watching", None), ("lists", "Filters, genres and My List", None), ("names", "How to name files", "guides/names/"),
                      ("match", "A wrong or missing title", None), ("versions", "Versions and extras", "guides/versions/"), ("series", "Film series", None),
                      ("artwork", "Posters and artwork", None)]),
    ("Where films live", [("folder", "On your Mac", "guides/folder/"), ("external-drive", "An external drive", "guides/external-drive/"), ("google-drive", "Google Drive", "guides/google-drive/"),
                          ("dropbox", "Dropbox", "guides/dropbox/"), ("onedrive", "OneDrive", "guides/onedrive/"), ("icloud-drive", "iCloud Drive", "guides/icloud-drive/"),
                          ("box", "Box", "guides/box/"), ("proton-drive", "Proton Drive", "guides/proton-drive/"), ("nas", "A NAS or shared folder", "guides/nas/"),
                          ("server", "Your own server", "guides/server/"), ("web-link", "A web link", "guides/web-link/")]),
    ("Good to know", [("formats", "What Tunnel plays", None), ("hdr", "HDR, Dolby Vision and Atmos", None), ("settings", "Every setting", None),
                      ("privacy", "What goes online", None), ("updates", "Updates, and removing Tunnel", None), ("how", "How Tunnel works", None), ("trouble", "Something’s wrong", None)]),
]


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower().replace("’", "")).strip("-")


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"\[\[(.+?)\]\]", r'<span class="ui">\1</span>', text)
    text = re.sub(r"\{(.+?)\}", r"<kbd>\1</kbd>", text)
    text = re.sub(r"`(.+?)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    return re.sub(r"\[([^\]]+?)\]\(([^)]+?)\)", r'<a href="\2">\1</a>', text)


def plain(text):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", text))).strip()


def tune(caption):
    """Three episodes as rows of little bars, each as its sound might look: the same stretch in all of them, somewhere else each time."""
    draw = random.Random(7)
    shared = [0.35 + 0.65 * draw.random() for _ in range(30)]
    rows = ""
    for name, said, at in (("Episode 1", "from 0:52", 26), ("Episode 2", "from 0:18", 9), ("Episode 3", "from 1:34", 47)):
        bars = ""
        for i in range(110):
            tall = shared[i - at] if at <= i < at + 30 else 0.12 + 0.5 * draw.random() ** 1.6
            bars += f'<rect{" class=on" if at <= i < at + 30 else ""} x="{i * 6}" y="{22 - 20 * tall:.1f}" width="3" height="{40 * tall:.1f}" rx="1.5"/>'
        rows += f'\n          <div><b>{name}</b><svg viewBox="0 0 657 44" preserveAspectRatio="none" aria-hidden="true">{bars}</svg><span>{said}</span></div>'
    return f'\n        <figure class="tune">{rows}\n          <figcaption>{inline(caption)}</figcaption>\n        </figure>'


ART = {"tune": tune}


def film(line):
    name, says, *credit = (part.strip() for part in line.split("|"))
    where = name if "/" in name else f"home/{name}"
    if not (SITE / "assets" / f"{where}.mp4").exists() or not (SITE / "assets" / f"{where}-still.jpg").exists():
        sys.exit(f"no film {where} in site/assets")
    return f'\n        <figure><div class="stage"><div class="shot" data-film="{UP}assets/{where}.mp4"><img src="{UP}assets/{where}-still.jpg" width="1280" height="720" alt="{html.escape(says)}"></div></div>{f"<figcaption>{inline(credit[0])}</figcaption>" if credit else ""}</figure>'


def picture(line):
    from struct import unpack
    name, says = (part.strip() for part in line.split("|", 1))
    data = (SITE / "assets" / "help" / f"{name}.jpg").read_bytes()
    at = 2
    while data[at + 1] not in (0xC0, 0xC2):
        at += 2 + unpack(">H", data[at + 2:at + 4])[0]
    tall, wide = unpack(">HH", data[at + 5:at + 9])
    return f'\n        <figure class="picture"><img src="{UP}assets/help/{name}.jpg" width="{wide}" height="{tall}" loading="lazy" alt="{html.escape(says)}"></figure>'


def table(lines):
    rows = [[inline(cell.strip()) for cell in line.strip("| ").split(" | ")] for line in lines]
    head = [plain(cell) for cell in rows[0]]
    body = "".join("\n            <tr>" + "".join(f'<{"th scope=row" if i == 0 else "td"} data-label="{html.escape(head[i])}">{cell}</{"th" if i == 0 else "td"}>' for i, cell in enumerate(row)) + "</tr>" for row in rows[1:])
    return f'\n        <table>\n          <thead><tr>{"".join(f"<th scope=col>{cell}</th>" for cell in rows[0])}</tr></thead>\n          <tbody>{body}\n          </tbody>\n        </table>'


def read(path):
    top, body = path.read_text().split("\n---\n", 1)
    page = dict(line.split(": ", 1) for line in top.splitlines() if line.strip()) | {"slug": path.stem}
    out, heads, found = "", [], []  # the page, its headings, and what the search can find
    section = {"h": "", "u": f"help/{path.stem}/", "t": page["lede"]}
    found.append(section)
    opened = None
    for block in re.split(r"\n\s*\n", body.strip()):
        lines = block.splitlines()
        first = lines[0]
        made = ""
        if first.startswith("= "):
            title, _, under = first[2:].partition(" | ")
            out += "\n      </section>" if opened else ""
            opened = "asks" if "isn’t right" in title else "deep"
            here = slug(title)
            heads.append((1, title, here))
            out += f'\n      <section class="{opened}" id="{here}">\n        <header><h2>{title}</h2>{f"<p>{inline(under)}</p>" if under else ""}</header>'
            section = {"h": title, "u": f"help/{path.stem}/#{here}", "t": plain(inline(under))}
            found.append(section)
            continue
        if first.startswith("## "):
            title, here = first[3:], slug(first[3:])
            heads.append((2, title, here))
            tag = "h3" if opened else "h2"
            made = f'\n        <{tag} id="{here}"><a href="#{here}">{title}</a></{tag}>'
            section = {"h": title, "u": f"help/{path.stem}/#{here}", "t": ""}
            found.append(section)
        elif first.startswith("? "):
            here = slug(first[2:])
            made = f'\n        <details id="{here}"><summary>{inline(first[2:])}</summary><p>{inline(" ".join(lines[1:]))}</p></details>'
            section = {"h": first[2:], "u": f"help/{path.stem}/#{here}", "t": ""}
            found.append(section)
        elif first.startswith("film: "):
            made = film(first[6:])
        elif first.startswith("picture: "):
            made = picture(first[9:])
        elif first.startswith("art: "):
            name, caption = first[5:].split(" | ", 1)
            made = ART[name](caption)
        elif first.startswith("|"):
            made = table(lines)
        elif first.startswith("- "):
            made = "\n        <ul>" + "".join(f"\n          <li>{inline(line[2:])}</li>" for line in lines) + "\n        </ul>"
        elif re.match(r"\d+\. ", first):
            made = "\n        <ol>" + "".join(f"\n          <li>{inline(re.sub(r'^[0-9]+[.] ', '', line))}</li>" for line in lines) + "\n        </ol>"
        elif first.startswith("> "):
            made = f'\n        <p class="aside">{inline(" ".join(line[2:] for line in lines))}</p>'
        else:
            made = f"\n        <p>{inline(' '.join(lines))}</p>"
        out += made
        if not first.startswith(("## ", "film: ", "picture: ", "art: ")):
            section["t"] = (section["t"] + " " + plain(re.sub("</t[dh]>|</li>", ". ", made))).strip()
    out += "\n      </section>" if opened else ""
    return page | {"body": out, "heads": heads, "found": found}


def guides():
    """The guides there are already, so that the search knows them too."""
    for _, pages in GROUPS:
        for name, title, where in pages:
            if where is None:
                continue
            text = (SITE / where / "index.html").read_text()
            main = re.search(r"<main.*?</main>", text, re.S).group(0)
            lede = re.search(r'class="lede[^"]*">(.*?)</p>', main, re.S)
            yield {"p": title, "h": "", "u": where, "t": plain(lede.group(1)) if lede else ""}
            for h, t in re.findall(r"<h3[^>]*>(.*?)</h3>\s*<p[^>]*>(.*?)</p>", main, re.S) + re.findall(r"<summary>(.*?)</summary><p>(.*?)</p>", main, re.S):
                yield {"p": title, "h": plain(h), "u": where, "t": plain(t)}


def part(start, end):
    return re.search(re.escape(start) + ".*?" + re.escape(end), install, re.S).group(0).replace('"../', f'"{UP}')


def write(page, ready):
    here = page["slug"]
    nav = ""
    for group, pages in GROUPS:
        links = ""
        for name, title, where in pages:
            to = where or (f"help/{name}/" if name in ready else None)
            links += f'\n            <li>{f"""<a href="{UP}{to}"{" aria-current=page" if name == here else ""}>{title}</a>""" if to else f"<span>{title}</span>"}</li>'
        nav += f"\n          <h2>{group}</h2>\n          <ul>{links}\n          </ul>"
    toc = "".join(f'\n          <li{" class=part" if depth == 1 else ""}><a href="#{at}">{title}</a></li>' for depth, title, at in page["heads"])
    flat = [entry for _, pages in GROUPS for entry in pages]
    at = next(i for i, entry in enumerate(flat) if entry[0] == here)
    def step(entry, word):
        name, title, where = entry
        to = where or (f"help/{name}/" if name in ready else None)
        return f'<a href="{UP}{to}"><small>{word}</small>{title}</a>' if to else f"<span><small>{word}</small>{title}</span>"
    crumbs = json.dumps({"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": [
        {"@type": "ListItem", "position": 1, "name": "Tunnel", "item": "https://tunnellabs.online/"},
        {"@type": "ListItem", "position": 2, "name": "Help", "item": "https://tunnellabs.online/help/"},
        {"@type": "ListItem", "position": 3, "name": page["name"], "item": f"https://tunnellabs.online/help/{here}/"}]}, ensure_ascii=False)
    title = f"{page['search']} · Tunnel"
    return f"""<!doctype html>
<!-- Made by scripts/make-help.py from help/{here}.md: change that, not this page. -->
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <link rel="canonical" href="https://tunnellabs.online/help/{here}/">
  <script>if (location.hostname.endsWith(".github.io")) location.replace("https://tunnellabs.online/help/{here}/" + location.search + location.hash);</script>
  <title>{html.escape(title)}</title>
  <meta name="description" content="{html.escape(page['about'])}">
  <meta name="theme-color" content="#0b090b">
  <link rel="icon" href="{UP}assets/icon.png">
  <meta property="og:title" content="{html.escape(title)}">
  <meta property="og:description" content="{html.escape(page['about'])}">
  <meta property="og:image" content="https://tunnellabs.online/assets/share.jpg">
  <meta property="og:url" content="https://tunnellabs.online/help/{here}/">
  <meta name="twitter:card" content="summary_large_image">
  <script type="application/ld+json">{crumbs}</script>
  <link rel="preload" href="{UP}assets/fonts/bricolage-grotesque.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="stylesheet" href="{UP}assets/{re.search(r'style[.]css[?]v=[0-9]+', install).group(0)}">
  <link rel="stylesheet" href="{UP}assets/help.css?v=1">
  <script src="{UP}assets/{re.search(r'main[.]js[?]v=[0-9]+', install).group(0)}" defer></script>
  <script src="{UP}assets/help.js?v=1" defer></script>
</head>
<body class="help">
  {part('<svg width="0"', '</svg>' + chr(10) + chr(10))}  {part('<header class="top">', '</header>')}

  <div class="desk wrap">
    <aside>
      <form class="search" role="search">
        <label for="find">Search Help</label>
        <input id="find" type="search" placeholder="Search Help" autocomplete="off" spellcheck="false" role="combobox" aria-expanded="false" aria-controls="found" data-index="{UP}help/search.json" data-up="{UP}">
        <kbd aria-hidden="true">/</kbd>
        <div id="found" role="listbox" aria-label="What was found" hidden></div>
      </form>
      <button class="every" type="button" aria-expanded="false" aria-controls="pages">All pages</button>
      <nav id="pages" aria-label="Help">{nav}
      </nav>
    </aside>

    <main>
      <p class="eyebrow">{page['group']}</p>
      <h1 class="display">{page['title']}</h1>
      <p class="lede">{inline(page['lede'])}</p>{page['body']}
      <nav class="steps" aria-label="Before and after">{step(flat[at - 1], "Before") if at else ""}{step(flat[at + 1], "Next") if at + 1 < len(flat) else ""}</nav>
    </main>

    <nav class="toc" aria-label="On this page">
      <div>
        <h2>On this page</h2>
        <ul>{toc}
        </ul>
      </div>
    </nav>
  </div>

  {part('<footer>', '</footer>')}
</body>
</html>
"""


ready = {path.stem: read(path) for path in sorted(WORDS.glob("*.md"))}
index = [{"p": page["name"]} | entry for page in ready.values() for entry in page["found"]] + list(guides())
files = {f"help/{name}/index.html": write(page, ready) for name, page in ready.items()} | {"help/search.json": json.dumps(index, ensure_ascii=False, separators=(",", ":"))}
if "--check" in sys.argv:
    stale = [name for name, text in files.items() if not (SITE / name).exists() or (SITE / name).read_text() != text]
    if stale:
        sys.exit(f"{', '.join(stale)}: not what scripts/make-help.py makes: run it")
    print("Help is up to date")
else:
    for name, text in files.items():
        (SITE / name).parent.mkdir(parents=True, exist_ok=True)
        (SITE / name).write_text(text)
    print(f"wrote {len(ready)} pages in site/help, and {len(index)} things to find")
