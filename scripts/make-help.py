#!/usr/bin/env python3
"""Makes the website's Help (site/help): one page for each file in help/, in two depths: plain first, then the details; and
the page that leads to them all.

  scripts/make-help.py          write the pages, what the search looks through (site/help/search.json), the page for an
                                address that isn't there (site/404.html) and the list for search engines (site/sitemap.xml)
  scripts/make-help.py --check  say whether they're up to date

A page's words are in help/<page>.md, in a small part of Markdown, with a few lines of its own:
  [[Play]] something to click · {Return} a key · `S01E02` something to type or a file's name
  film: name | what it shows | whose it is   a film from site/assets/home (or guides/name, player/name)
  picture: name | what it shows | whose it is   a picture from site/assets/help (or guides/name, shots/name)
  : You need | a drive                    a few facts at the top, side by side
  + A step's title                        what to do under it, then a picture, a table, or "tree:" and folders as they lie
  art: tune | caption                     something drawn here
  = The details | a line under it         the second depth begins; "= If something isn’t right" or "= Questions" holds questions (? …)
  pick: / choose:                         who each player is for, on the pages that compare Tunnel with others
  tmdb:                                   TMDB's logo and the sentence it asks for
Those pages (site/compare) have their words in help/compare. Look at the others' own pages again before changing their date.
Sources and Credits (site/credits) is made from help/pages/credits.md: every film and show seen on the website is named there.
The bar at the top, the footer and the icons come from the install guide's page, so there's one of each to keep.
"""
import html, json, pathlib, posixpath, random, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE, WORDS = ROOT / "site", ROOT / "help"
UP = "../../"
install = (SITE / "install" / "index.html").read_text()

# Every page there is, in the order one would read them. The install guide has a page of its own (site/install), which the app leads to.
GROUPS = [
    ("Start here", ["install", "add-films", "first-evening"]),
    ("Watching", ["player", "keys", "skip-intro", "subtitles", "make-subtitles", "sound", "lip-sync", "tv"]),
    ("Your library", ["home", "lists", "names", "match", "versions", "series", "artwork"]),
    ("Where films live", ["folder", "external-drive", "google-drive", "dropbox", "onedrive", "icloud-drive", "box", "proton-drive", "nas", "server", "web-link"]),
    ("Good to know", ["formats", "hdr", "settings", "privacy", "updates", "how", "trouble"]),
]
# Tunnel beside other players (help/compare), each on a page of its own in site/compare.
COMPARED = ["index", "vlc", "iina", "infuse"]
# Pages that stand by themselves (help/pages): whose films, shows and pictures are on the website (site/credits, D134).
ALONE = ["credits"]
MARKS = "      <p>The names and icons of Google Drive, OneDrive, Dropbox, iCloud Drive, Box and Proton Drive belong to their owners. Tunnel isn’t affiliated with, certified or endorsed by any of them; they’re here only to say what Tunnel works with.</p>\n"


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower().replace("’", "")).strip("-")


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"\[\[(.+?)\]\]", r'<span class="ui">\1</span>', text)
    text = re.sub(r"\{(.+?)\}", r"<kbd>\1</kbd>", text)
    text = re.sub(r"`(.+?)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"\[([^\]]+?)\]\(([^)]+?)\)", r'<a href="\2">\1</a>', text)
    return re.sub(r'<a href="mailto:.*?</a>', r"<!--email_off-->\g<0><!--/email_off-->", text)  # (Cloudflare would hide the address behind a script)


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


def way(caption):
    """Which way a film goes: read by Tunnel, decoded by the Mac, shown together."""
    steps = [("whole", "Your film", "On a drive, in the cloud, on a NAS"), ("whole ours", "Tunnel’s engine", "Reads it, and takes it apart"), None, ("whole", "Screen and speakers", "Kept in step by macOS")]
    middle = "".join(f'<div{" class=ours" if ours else ""}><b>{name}</b><span>{does}</span></div>' for name, does, ours in
                     [("Picture", "Your Mac’s media chip, or the engine", False), ("Sound", "macOS, or the engine", False), ("Subtitles", "Drawn by Tunnel", True)])
    items = "".join(f'\n          <li class="three">{middle}</li>' if step is None else f'\n          <li class="{step[0]}"><b>{step[1]}</b><span>{step[2]}</span></li>' for step in steps)
    return f'\n        <figure class="way">\n        <ol>{items}\n        </ol>\n          <figcaption>{inline(caption)}</figcaption>\n        </figure>'


ART = {"tune": tune, "way": way}


def size(file):
    """A JPEG's width and height."""
    from struct import unpack
    data, at = file.read_bytes(), 2
    while data[at + 1] not in (0xC0, 0xC2):
        at += 2 + unpack(">H", data[at + 2:at + 4])[0]
    tall, wide = unpack(">HH", data[at + 5:at + 9])
    return wide, tall


def film(line):
    name, says, *credit = (part.strip() for part in line.split("|"))
    where = name if "/" in name else f"home/{name}"
    if not (SITE / "assets" / f"{where}.mp4").exists() or not (SITE / "assets" / f"{where}-still.jpg").exists():
        sys.exit(f"no film {where} in site/assets")
    wide, tall = size(SITE / "assets" / f"{where}-still.jpg")
    shape = "" if wide * 9 == tall * 16 else f' style="--shape: {wide} / {tall}"'
    return f'\n        <figure><div class="stage"{shape}><div class="shot" data-film="{UP}assets/{where}.mp4"><img src="{UP}assets/{where}-still.jpg" width="{wide}" height="{tall}" alt="{html.escape(says)}"></div></div>{f"<figcaption>{inline(credit[0])}</figcaption>" if credit else ""}</figure>'


def picture(line):
    name, says, *credit = (part.strip() for part in line.split("|"))
    where = name if "/" in name else f"help/{name}"
    if not (SITE / "assets" / f"{where}.jpg").exists():
        sys.exit(f"no picture {where} in site/assets")
    wide, tall = size(SITE / "assets" / f"{where}.jpg")
    return f'\n        <figure class="picture"><img src="{UP}assets/{where}.jpg" width="{wide}" height="{tall}" loading="lazy" alt="{html.escape(says)}">{f"<figcaption>{inline(credit[0])}</figcaption>" if credit else ""}</figure>'


def tree(lines):
    """Folders and files as they lie: two spaces for each folder further in, and a / after a folder's name."""
    items = "".join(f'<li style="--in: {(len(line) - len(line.lstrip())) // 2}" class="{"dir" if line.endswith("/") else "text" if line.endswith(".srt") else "file"}">{html.escape(line.strip().rstrip("/"))}</li>' for line in lines)
    return f'\n        <ul class="tree">{items}</ul>'


def step(lines):
    """One step: its title, what to do, and what it looks like."""
    says, shown = [], ""
    for i, line in enumerate(lines[1:], 1):
        if line.startswith("picture: "):
            shown = picture(line[9:])
        elif line.startswith("|"):
            shown = table(lines[i:])
        elif line == "tree:":
            shown = tree(lines[i + 1:])
        else:
            says.append(line)
            continue
        if not line.startswith("picture: "):
            break
    return f'\n          <li><h3>{inline(lines[0][2:])}</h3><p>{inline(" ".join(says))}</p>{shown}</li>'


def table(lines):
    rows = [[inline(cell.strip()) for cell in line.strip()[1:-1].split("|")] for line in lines]
    head = [plain(cell) for cell in rows[0]]
    for row in rows:
        if len(row) != len(head):
            sys.exit(f"a table row that doesn't fit its heads: {row}")
    body = "".join("\n            <tr>" + "".join(f'<{"th scope=row" if i == 0 else "td"} data-label="{html.escape(head[i])}">{cell}</{"th" if i == 0 else "td"}>' for i, cell in enumerate(row)) + "</tr>" for row in rows[1:])
    return f'\n        <table>\n          <thead><tr>{"".join(f"<th scope=col>{cell}</th>" for cell in rows[0])}</tr></thead>\n          <tbody>{body}\n          </tbody>\n        </table>'


def pick(lines):
    """Two cards: who each player is for."""
    cards, card = [], None
    for line in lines:
        if line.startswith("# "):
            card = (line[2:], [])
            cards.append(card)
        else:
            card[1].append(line[2:])
    return '\n        <div class="pick">' + "".join(f'\n          <div><h2>{title}</h2><ul>{"".join(f"<li>{inline(says)}</li>" for says in list)}</ul></div>' for title, list in cards) + "\n        </div>"


def choose(lines):
    """What somebody might say, and the page for them."""
    return '\n        <div class="choose">' + "".join(f'\n          <a href="{to}/"><q>{said}</q><span>{then}</span></a>' for to, said, then in (line[2:].split(" | ") for line in lines)) + "\n        </div>"


def read(path, base="help/"):
    top, body = path.read_text().split("\n---\n", 1)
    base += "" if path.stem == "index" else f"{path.stem}/"
    page = dict(line.split(": ", 1) for line in top.splitlines() if line.strip()) | {"slug": path.stem}
    out, heads, found = "", [], []  # the page, its headings, and what the search can find
    section = {"h": "", "u": base, "t": page["lede"], "w": page["also"]}
    found.append(section)
    opened = None
    walking = False
    for block in re.split(r"\n\s*\n", body.strip()):
        lines = block.splitlines()
        first = lines[0]
        made = ""
        if walking and not first.startswith("+ "):
            out, walking = out + "\n        </ol>", False
        if first.startswith("+ "):
            out += step(lines) if walking else '\n        <ol class="walk">' + step(lines)
            walking = True
            found.append({"h": first[2:], "u": section["u"], "t": plain(inline(lines[1]))})
            continue
        if first.startswith(": "):
            pairs = [line[2:].split(" | ", 1) for line in lines]
            out += '\n        <dl class="facts">' + "".join(f"<div><dt>{inline(q)}</dt><dd>{inline(a)}</dd></div>" for q, a in pairs) + "</dl>"
            section["t"] += " " + " ".join(f"{q}: {a}." for q, a in pairs)
            continue
        if first.startswith("= "):
            title, _, under = first[2:].partition(" | ")
            out += "\n      </section>" if opened else ""
            opened = "asks" if "isn’t right" in title or title == "Questions" else "deep"
            here = slug(title)
            heads.append((1, title, here))
            out += f'\n      <section class="{opened}" id="{here}">\n        <header><h2>{title}</h2>{f"<p>{inline(under)}</p>" if under else ""}</header>'
            section = {"h": title, "u": f"{base}#{here}", "t": plain(inline(under))}
            found.append(section)
            continue
        if first.startswith("`") and all(re.fullmatch(r"`[^`]+`", line) for line in lines):  # names of files, one below the other
            out += '\n        <p class="files">' + "".join(inline(line) for line in lines) + "</p>"
            section["t"] = f'{section["t"]} {" ".join(line.strip("`") for line in lines)}'.strip()
            continue
        if first.startswith("## "):
            title, here = first[3:], slug(first[3:])
            heads.append((2, title, here))
            tag = "h3" if opened else "h2"
            made = f'\n        <{tag} id="{here}"><a href="#{here}">{title}</a></{tag}>'
            section = {"h": title, "u": f"{base}#{here}", "t": ""}
            found.append(section)
        elif first.startswith("? "):
            here = slug(first[2:])
            made = f'\n        <details id="{here}"><summary><span>{inline(first[2:])}</span></summary><p>{inline(" ".join(lines[1:]))}</p></details>'
            section = {"h": first[2:], "u": f"{base}#{here}", "t": ""}
            found.append(section)
        elif first in ("pick:", "choose:"):
            made = {"pick:": pick, "choose:": choose}[first](lines[1:])
        elif first == "tmdb:":
            made = '\n        <p class="tmdb"><img src="../assets/marks/tmdb.svg" width="154" height="20" alt="TMDB"><span>This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB.</span></p>'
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
    out += "\n        </ol>" if walking else ""
    out += "\n      </section>" if opened else ""
    return page | {"body": out, "heads": heads, "found": found}


def guide():
    """The install guide, so that the search knows it too."""
    main = re.search(r"<main.*?</main>", install, re.S).group(0)
    yield {"h": "", "u": "install/", "t": plain(re.search(r'class="lede[^"]*">(.*?)</p>', main, re.S).group(1))}
    for h, t in re.findall(r"<h[23][^>]*>(.*?)</h[23]>\s*<p[^>]*>(.*?)</p>", main, re.S):
        yield {"h": plain(h), "u": "install/", "t": plain(t)}


def part(start, end, up):
    return re.search(re.escape(start) + ".*?" + re.escape(end), install, re.S).group(0).replace('"../', f'"{up}')


def head(title, about, path, up, crumbs="", search=True):
    title, about = html.escape(title), html.escape(about)
    return f"""<!doctype html>
<!-- Made by scripts/make-help.py from help/*.md: change those, not this page. -->
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <link rel="canonical" href="https://tunnellabs.online/{path}">
  <script>if (location.hostname.endsWith(".github.io")) location.replace("https://tunnellabs.online/{path}" + location.search + location.hash);</script>
  <title>{title}</title>
  <meta name="description" content="{about}">
  <meta name="theme-color" content="#0b090b">
  <link rel="icon" href="{up}assets/icon.png">
  <meta property="og:title" content="{title}">
  <meta property="og:description" content="{about}">
  <meta property="og:image" content="https://tunnellabs.online/assets/share.jpg">
  <meta property="og:url" content="https://tunnellabs.online/{path}">
  <meta name="twitter:card" content="summary_large_image">{crumbs}
  <link rel="preload" href="{up}assets/fonts/bricolage-grotesque.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="stylesheet" href="{up}assets/{re.search(r'style[.]css[?]v=[0-9]+', install).group(0)}">
  <link rel="stylesheet" href="{up}assets/help.css?v=3">
  <script src="{up}assets/{re.search(r'main[.]js[?]v=[0-9]+', install).group(0)}" defer></script>
{f'  <script src="{up}assets/help.js?v=1" defer></script>{chr(10)}' if search else f'  <script>document.documentElement.classList.add("js");</script>{chr(10)}'}</head>
<body class="help">
  {part('<svg width="0"', '</svg>' + chr(10) + chr(10), up)}  {part('<header class="top">', '</header>', up)}
"""


def foot(up):
    return f"""
  {part('<footer>', '</footer>', up).replace('      <p class="maker">', MARKS + '      <p class="maker">')}
</body>
</html>
"""


def search(up):
    return f"""<form class="search" role="search">
        <label for="find">Search Help</label>
        <input id="find" type="search" placeholder="Search Help" autocomplete="off" spellcheck="false" role="combobox" aria-expanded="false" aria-controls="found" data-index="{up}help/search.json" data-up="{up}">
        <kbd aria-hidden="true">/</kbd>
        <div id="found" role="listbox" aria-label="What was found" hidden></div>
      </form>"""


def mark(name, up, size):
    icon = ready[name].get("icon")
    return f'<img src="{up}assets/marks/{icon}" width="{size}" height="{size}" alt="">' if icon else ""


def where(name):
    return "install/" if name == "install" else f"help/{name}/"


def write(page):
    here = page["slug"]
    nav = "".join(f"\n          <h2>{group}</h2>\n          <ul>" + "".join(
        f'\n            <li><a href="{UP}{where(name)}"{" aria-current=page" if name == here else ""}>{mark(name, UP, 18)}{ready[name]["name"]}</a></li>' for name in names) + "\n          </ul>" for group, names in GROUPS)
    toc = "".join(f'\n          <li{" class=part" if depth == 1 else ""}><a href="#{at}">{title}</a></li>' for depth, title, at in page["heads"])
    flat = [name for _, names in GROUPS for name in names]
    at = flat.index(here)
    def step(name, word):
        return f'<a href="{UP}{where(name)}"><small>{word}</small>{ready[name]["name"]}</a>'
    crumbs = json.dumps({"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": [
        {"@type": "ListItem", "position": 1, "name": "Tunnel", "item": "https://tunnellabs.online/"},
        {"@type": "ListItem", "position": 2, "name": "Help", "item": "https://tunnellabs.online/help/"},
        {"@type": "ListItem", "position": 3, "name": page["name"], "item": f"https://tunnellabs.online/help/{here}/"}]}, ensure_ascii=False)
    return head(f"{page['search']} · Tunnel", page["about"], f"help/{here}/", UP, f'\n  <script type="application/ld+json">{crumbs}</script>') + f"""
  <div class="desk wrap">
    <aside>
      {search(UP)}
      <button class="every" type="button" aria-expanded="false" aria-controls="pages">All pages</button>
      <nav id="pages" aria-label="Help">{nav}
      </nav>
    </aside>

    <main>
      {mark(here, UP, 72).replace("<img ", '<img class="mark" ')}
      <p class="eyebrow"><a href="../">Help</a> <i aria-hidden="true">›</i> {page['group']}</p>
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
""" + foot(UP)


def versus(page):
    """Tunnel beside another player, or beside them all."""
    here = "" if page["slug"] == "index" else f"{page['slug']}/"
    up = UP if here else "../"
    trail = [("Tunnel", ""), ("Compare", "compare/")] + ([(page["name"], f"compare/{here}")] if here else [])
    crumbs = json.dumps({"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": [{"@type": "ListItem", "position": i + 1, "name": name, "item": f"https://tunnellabs.online/{at}"} for i, (name, at) in enumerate(trail)]}, ensure_ascii=False)
    others = "\n    <nav class=\"steps\" aria-label=\"Other comparisons\">" + "".join(f'<a href="{"../" if here else ""}{name}/">{compared[name]["name"]}</a>' for name in COMPARED[1:] if name != page["slug"]) + "</nav>" if here else ""
    theirs = " ".join(other["whose"] for other in compared.values() if "whose" in other and (not here or other is page))
    return head(page["search"], page["about"], f"compare/{here}", up, f'\n  <script type="application/ld+json">{crumbs}</script>', search=False) + f"""
  <main class="versus wrap">
    <p class="eyebrow">{'<a href="../">Compare</a>' if here else "Compare"}</p>
    <h1 class="display">{page['title']}</h1>
    <p class="lede">{inline(page['lede'])}</p>{page['body']}
    <p class="whose">{theirs} Tunnel isn’t affiliated with or endorsed by {"its makers" if here else "any of them"}. Is something wrong here, or out of date? <a href="https://github.com/siddharthrath1999/Tunnel/issues/new/choose">Tell us</a>, and we’ll put it right.</p>{others}
    <div class="try"><p>Tunnel is free. You’ll know in five minutes whether it’s for you.</p>{part('<a class="download small"', '</a>', up).replace("download small", "download")}</div>
  </main>
""" + foot(up)


def alone(page):
    """A page by itself, like Sources and Credits."""
    return head(f"{page['search']} · Tunnel", page["about"], f"{page['slug']}/", "../", search=False) + f"""
  <main class="versus alone wrap">
    <h1 class="display">{page['title']}</h1>
    <p class="lede">{inline(page['lede'])}</p>{page['body']}
  </main>
""" + foot("../")


# ---------- The page that leads to them ----------

STARTS = [("install", "shots/disk-image", "The disk image: Tunnel, and the Applications folder"), ("add-films", "guides/folder-still", "Tunnel’s library, with the films of a folder"), ("first-evening", "home/first-still", "A film plays in Tunnel, with its controls")]
CHOOSE = [("They’re on this Mac, or on a drive I plug in.", "folder", "Start with a folder."), ("They’re in the cloud.", "google-drive", "Each service has its own page. Google Drive and Dropbox start quickest."),
          ("They’re on a box at home that others watch from too.", "nas", "That’s a NAS."), ("Somebody gave me an address, a name and a password.", "server", "That’s a server."),
          ("Somebody sent me a link.", "web-link", "Paste it into Tunnel.")]
ASKED = [("Is it really free?", "Yes. There’s nothing to buy, no account and no ads. The code is [open to everyone](https://github.com/siddharthrath1999/Tunnel)."),
         ("Does Tunnel copy or upload my films?", "No. They stay where they are, and Tunnel only reads them. A film leaves your Mac only when you [send it to your own TV](tv/), and then it goes straight there."),
         ("Can I mix places?", "Yes, all of them. Films from a drive, Google Drive and a NAS stand on one shelf, and a small mark on the poster says where each one lives."),
         ("Which place plays best?", "A film on your Mac or on a drive starts at once and needs no connection. From far away, the film’s size and your connection decide. Tunnel always plays it at its own quality."),
         ("What happens to my films when a place is away?", "They stay in your library, in grey, with your place in each. Bring it back, and they play."),
         ("Who makes Tunnel?", "[Caracal Labs](https://caracallabs.xyz/tunnel), a small independent software lab in India. It thinks up, designs and builds its own products, and Tunnel is the one for films. The code is [open to everyone](https://github.com/siddharthrath1999/Tunnel), and so are the plans and the list of known problems. Whose films and pictures you see on this website is on [Sources and credits](../credits/)."),
         ("How do I take a place out again?", "Control-click it in Tunnel’s sidebar and choose [[Remove from Library…]]. Only Tunnel forgets it. The films stay where they are.")]
WORDS_MET = [("NAS", "Network-attached storage: a small box with drives in it, plugged into your router. Everyone at home can reach the files on it."),
             ("HDR", "High dynamic range: brighter lights, deeper colours. Dolby Vision and HDR10 are two kinds of it."),
             ("Server", "A computer that hands out files or pages when asked. It can stand in your home or on the other side of the world."),
             ("SFTP and FTP", "Two ways to reach files on a server. SFTP protects everything on the way. FTP is older, and can be open for others to read."),
             ("SDH", "Subtitles for the deaf and hard of hearing. They also say who speaks and what can be heard."),
             ("Dolby Atmos", "Sound that also comes from above, on speakers and headphones made for it."),
             ("NFO file", "A small file beside a film with its title, story and cast. Media centres like Kodi write them."),
             ("Keychain", "Where your Mac keeps passwords, locked. Tunnel puts a server’s password there if you ask it to.")]


def front():
    up = "../"
    starts = "".join(f'\n        <a href="{up}{where(name)}"><img src="{up}assets/{shown}.jpg" width="{size(SITE / "assets" / f"{shown}.jpg")[0]}" height="{size(SITE / "assets" / f"{shown}.jpg")[1]}" alt="{says}"><b>{ready[name]["name"]}</b><span>{ready[name]["line"]}</span></a>' for name, shown, says in STARTS)
    groups = ""
    for group, names in GROUPS[1:]:
        links = "".join(f'\n          <li><a href="{up}{where(name)}">{mark(name, up, 40)}<span><b>{ready[name]["name"]}</b>{ready[name]["line"]}</span></a></li>' for name in names)
        groups += f'\n      <section id="{slug(group)}">\n        <h2>{group}</h2>\n        <ul>{links}\n        </ul>\n      </section>'
    choose = "".join(f'\n        <a href="{name}/"><q>{said}</q><span>{then}</span>{mark(name, up, 40)}</a>' for said, name, then in CHOOSE)
    asked = "".join(f'\n        <details id="{slug(q)}"><summary>{q}</summary><p>{inline(a)}</p></details>' for q, a in ASKED)
    words = "".join(f"<div><dt>{w}</dt><dd>{m}</dd></div>" for w, m in WORDS_MET)
    return head("Help: everything Tunnel does on your Mac · Tunnel", "Guides for every part of Tunnel, the free video player for Mac: adding films, subtitles, sound, HDR, the library, cloud services, NAS and AirPlay.", "help/", up) + f"""
  <main class="front wrap">
    <p class="eyebrow">Help</p>
    <h1 class="display">Everything Tunnel does.</h1>
    <p class="lede">Short pages in plain words. Further down each one are the details, for those who want them all.</p>
      {search(up)}

    <section class="starts" aria-label="Start here">{starts}
    </section>

    <div class="shelves">{groups}
    </div>

    <section class="choose">
      <h2>Where are your films?</h2>
      <div>{choose}
      </div>
    </section>

    <section class="asks">
      <h2>Questions people ask</h2>
      <div>{asked}
      </div>
    </section>

    <section class="glossary">
      <h2>Words you may meet</h2>
      <dl>{words}</dl>
    </section>
  </main>
""" + foot(up)


def sitemap():
    """Every page there is, for search engines (site/robots.txt says where this list is)."""
    pages = ["", "install/", "whats-new/", "compare/"] + [f"compare/{name}/" for name in COMPARED[1:]] + [f"{name}/" for name in ALONE] + ["help/"] + [f"help/{name}/" for name in named if name != "install"]
    return '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + "".join(f"  <url><loc>https://tunnellabs.online/{page}</loc></url>\n" for page in pages) + "</urlset>\n"


def lost():
    """For an address that isn't there. The old address (GitHub Pages) sends people on, the guides' pages included."""
    up = "/"
    page = head("Nothing here · Tunnel", "There’s no page at this address.", "404.html", up)
    page = page.replace('  <link rel="canonical" href="https://tunnellabs.online/404.html">', '  <meta name="robots" content="noindex">')
    page = page.replace('location.replace("https://tunnellabs.online/404.html" +', 'location.replace("https://tunnellabs.online" + location.pathname.replace(/^\\/Tunnel/, "") +')
    return page + f"""
  <main class="front wrap">
    <p class="eyebrow">Nothing here</p>
    <h1 class="display">It’s dark in this one.</h1>
    <p class="lede">There’s no page at this address. Look for what you need, or go <a href="/">back to the light</a>.</p>
      {search(up)}
  </main>
""" + foot(up)


ready = {path.stem: read(path) for path in sorted(WORDS.glob("*.md"))} | {"install": {"name": "Install Tunnel", "line": "Three steps, about a minute.", "found": list(guide())}}
named = [name for _, names in GROUPS for name in names]
compared = {name: read(WORDS / "compare" / f"{name}.md", "compare/") for name in COMPARED}
lone = {name: read(WORDS / "pages" / f"{name}.md", "") for name in ALONE}
if sorted(named) != sorted(ready):
    sys.exit(f"in help/ and not in GROUPS, or the other way round: {sorted(set(named) ^ set(ready))}")
index = [{"p": ready[name]["name"]} | entry for name in named for entry in ready[name]["found"]] + [{"p": "Help", "h": q, "u": f"help/#{slug(q)}", "t": plain(inline(a))} for q, a in ASKED] + [{"p": page["name"]} | entry for page in [*compared.values(), *lone.values()] for entry in page["found"]]
files = {f"help/{name}/index.html": write(page) for name, page in ready.items() if name != "install"} | {f"compare/{name}/index.html".replace("index/", ""): versus(page) for name, page in compared.items()} | {f"{name}/index.html": alone(page) for name, page in lone.items()} | {"help/index.html": front(), "404.html": lost(), "sitemap.xml": sitemap(), "help/search.json": json.dumps(index, ensure_ascii=False, separators=(",", ":"))}

# The home page names the newest version, in its links and in what it tells search engines.
newest = json.loads((SITE / "whats-new" / "releases.json").read_text())["releases"][0]["version"]
home = (SITE / "index.html").read_text()
if set(re.findall(r'/v([0-9.]+)/Tunnel-|"softwareVersion": "([0-9.]+)"|Version ([0-9.]+),', home)) != {(newest, "", ""), ("", newest, ""), ("", "", newest)}:
    sys.exit(f"the home page doesn't say {newest} everywhere it names a version")

# Every film and show in the library made for the website's pictures is credited (D134).
def bare(title):
    return re.sub(r"[^a-z0-9]", "", title.lower().replace("é", "e"))


credited = {bare(plain(name)) for name in re.findall(r'<th scope=row data-label="(?:Film|Show)">(.*?)</th>', files["credits/index.html"])}
shown = re.findall(r'^(?:film|season) \S+ \d+ "(.+?)(?: \(\d{4}\))?"', (ROOT / "scripts" / "make-famous-library.sh").read_text(), re.M)
if missing := [title for title in shown if bare(title) not in credited]:
    sys.exit(f"not named on Sources and Credits (help/pages/credits.md): {', '.join(missing)}")

# Every link on the website leads somewhere: to a page that's there, and a place in Help that's there.
places = {f"help/{name}/": set(re.findall(r' id="([^"]+)"', files[f"help/{name}/index.html"])) for name in named if name != "install"} | {"help/": set(re.findall(r' id="([^"]+)"', files["help/index.html"]))} | {name.removesuffix("index.html"): set(re.findall(r' id="([^"]+)"', text)) for name, text in files.items() if name.startswith(("compare/", *(f"{name}/" for name in ALONE)))}
for file, text in (files | {name: (SITE / name).read_text() for name in ("index.html", "install/index.html", "whats-new/index.html")}).items():
    for to in re.findall(r'<a href="([^"]+)"', text) if file.endswith(".html") else []:
        if re.match(r"[a-z]+:", to):
            continue
        path, _, at = to.partition("#")
        there = posixpath.normpath(posixpath.join("/", posixpath.dirname(file), path)).strip("/") + "/"
        there = "" if there == "/" else there
        if there in places and at and at not in places[there] or there not in places and not (SITE / there).exists():
            sys.exit(f"{file}: {to} leads nowhere")

if "--check" in sys.argv:
    stale = [name for name, text in files.items() if not (SITE / name).exists() or (SITE / name).read_text() != text]
    if stale:
        sys.exit(f"{', '.join(stale)}: not what scripts/make-help.py makes: run it")
    print("Help is up to date")
else:
    for name, text in files.items():
        (SITE / name).parent.mkdir(parents=True, exist_ok=True)
        (SITE / name).write_text(text)
    print(f"wrote {len(files) - 3 - len(compared) - len(lone)} pages in site/help and {len(compared)} in site/compare, and {len(index)} things to find")
