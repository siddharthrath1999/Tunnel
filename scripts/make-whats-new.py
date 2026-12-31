#!/usr/bin/env python3
"""Makes the website's What's New page (site/whats-new/index.html) from the list of releases
beside it (releases.json), which the app shows too (Help > What's New). The bar at the top, the
footer and the icons come from the install guide's page, so there's one of each to keep.

  scripts/make-whats-new.py          write the page
  scripts/make-whats-new.py --check  say whether the page is up to date
  scripts/make-whats-new.py --clips  also make the small copies of the newest stories' pictures that
                                     go into the app (app/Resources/WhatsNew; Homebrew's ffmpeg)
"""
import datetime, html, json, pathlib, re, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
PAGE = SITE / "whats-new" / "index.html"
NOTES = "https://github.com/siddharthrath1999/Tunnel/releases"

guide = (SITE / "install" / "index.html").read_text()
data = json.loads((SITE / "whats-new" / "releases.json").read_text())


def part(start, end):
    return re.search(re.escape(start) + ".*?" + re.escape(end), guide, re.S).group(0)


def words(text):
    text = html.escape(text, quote=False)
    return re.sub(r"\[\[(.+?)\]\]", r'<span class="ui">\1</span>', text)


def anchor(version):
    return "v" + version.replace(".", "-")


def tag(version):
    return version if version.count(".") == 2 else version + ".0"


def day(date):
    d = datetime.date.fromisoformat(date)
    return f"{d.day} {d:%B %Y}"


def credit(story):
    if story.get("posters"):  # real films' (D134): the app's own small picture of it has the made-up ones, and says so
        return '<a href="../credits/">Whose posters these are</a>'
    note = f" · {html.escape(story['note'], quote=False)}" if "note" in story else ""
    if "credit" in story:
        return f"<i>{html.escape(story['credit'], quote=False)}</i> · Blender Studio{note}"
    return html.escape(story["made"], quote=False) + note


def story(s, flip):
    clip = "../assets/" + s["clip"]
    made = [kind for kind in (".mp4", ".jpg", "-still.jpg") if (SITE / "assets" / (s["clip"] + kind)).exists()]
    if made[:1] != [".mp4"] or len(made) < 2:
        sys.exit(f"no {s['clip']} in site/assets, or no picture of it")
    # (A demo from the home page's evening has only its best picture: that's what stands there first, too.)
    first, still = clip + made[1], clip + made[-1]
    return f"""
        <article class="split{' flip' if flip else ''}">
          <div class="copy reveal">
            <h3 class="display">{words(s['title'])}</h3>
            <p>{words(s['text'])}</p>
          </div>
          <figure class="reveal d1">
            <div class="stage" style="--shape: {s['shape']}"><div class="shot" data-film="{clip}.mp4"><picture><source media="(prefers-reduced-motion: reduce)" srcset="{still}"><img src="{first}" fetchpriority="low" alt="{html.escape(s['alt'])}"></picture></div></div>
            <figcaption class="caption"><small>{credit(s)}</small></figcaption>
          </figure>
        </article>"""


def release(r, latest):
    name, big = r["version"], "stories" in r
    items = "".join(f"\n            <li>{words(line)}</li>" for line in r["more"])
    notes = f'<a href="{NOTES}/tag/v{tag(name)}">Release notes on GitHub</a>'
    head = f"""
      <section class="release{'' if big else ' small'}" id="{anchor(name)}">
        <header class="reveal">
          <p class="when">{day(r['date'])}{'<b>Latest</b>' if latest else ''}</p>
          <h2 class="display">Tunnel {name}</h2>
          <p class="summary">{words(r['summary'])}</p>
        </header>"""
    if not big:
        return head + f"""
        <div class="reveal d1">
          <ul class="list">{items}
          </ul>
          <p class="notes">{notes}</p>
        </div>
      </section>"""
    stories = "".join(story(s, i % 2 == 1) for i, s in enumerate(r["stories"]))
    return head + stories + f"""
        <details class="every reveal"><summary>Also in {name}</summary>
          <ul class="list">{items}
          </ul>
          <p class="notes">{notes}</p>
        </details>
      </section>"""


releases = data["releases"]
big = [r for r in releases if "stories" in r]
jumps = "\n".join(f'        <a href="#{anchor(r["version"])}">{r["version"]}</a>' for r in big)
styles = re.search(r'style\.css\?v=\d+', guide).group(0)
script = re.search(r'main\.js\?v=\d+', guide).group(0)

page = f"""<!doctype html>
<!-- Made by scripts/make-whats-new.py from releases.json: change those, not this page. -->
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <link rel="canonical" href="https://tunnellabs.online/whats-new/">
  <!-- The old address, on GitHub Pages, sends people here. Its list of versions stays put: Tunnel reads it there (D55). -->
  <script>if (location.hostname.endsWith(".github.io")) location.replace("https://tunnellabs.online/whats-new/" + location.search + location.hash);</script>
  <title>What's new in Tunnel</title>
  <meta name="description" content="What each version of Tunnel brought, shown in moving pictures from the app itself.">
  <meta name="theme-color" content="#0b090b">
  <link rel="icon" href="../assets/icon.png">
  <meta property="og:title" content="What's new in Tunnel">
  <meta property="og:description" content="What each version brought, shown in moving pictures from the app itself.">
  <meta property="og:image" content="https://tunnellabs.online/assets/share.jpg">
  <meta property="og:url" content="https://tunnellabs.online/whats-new/">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="preload" href="../assets/fonts/bricolage-grotesque.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="stylesheet" href="../assets/{styles}">
  <script>document.documentElement.classList.add("js"); setTimeout(() => {{ if (!window.tunnelReady) document.documentElement.classList.remove("js"); }}, 2500);</script>
  <script src="../assets/{script}" defer></script>
</head>
<body>
  {part('<svg width="0"', '</svg>' + chr(10) + chr(10))}  {part('<header class="top">', '</header>')}

  <main class="news-page wrap">
    <div class="head">
      <p class="eyebrow reveal">What’s new</p>
      <h1 class="display reveal d1">See what each version brought.</h1>
      <p class="lede reveal d2">Every picture here is Tunnel itself, playing.</p>
      <nav class="jumps reveal d2" aria-label="Versions">
{jumps}
      </nav>
    </div>
{"".join(release(r, r is releases[0]) for r in releases)}

    <p class="before reveal">Eight betas came before 1.0. Their notes are <a href="{NOTES}">on GitHub</a>.</p>
  </main>

  {part('<footer>', '</footer>')}
</body>
</html>
"""

if "--check" in sys.argv:
    if not PAGE.exists() or PAGE.read_text() != page:
        sys.exit("site/whats-new/index.html isn't what scripts/make-whats-new.py makes: run it")
    print("What's New is up to date")
else:
    PAGE.write_text(page)
    if "--clips" in sys.argv:
        folder = ROOT / "app" / "Resources" / "WhatsNew"
        folder.mkdir(parents=True, exist_ok=True)
        for old in folder.glob("*.mp4"):
            old.unlink()
        for s in big[0]["stories"]:
            out = folder / (pathlib.Path(s["clip"]).name + ".mp4")
            subprocess.run(["/opt/homebrew/bin/ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", "-i", SITE / "assets" / (s["clip"] + ".mp4"),
                            "-vf", "scale=1160:-2:flags=lanczos", "-c:v", "libx265", "-preset", "slow", "-crf", "27", "-tag:v", "hvc1", "-pix_fmt", "yuv420p",
                            "-x265-params", "log-level=error", "-movflags", "+faststart", "-an", out], check=True)
            print(f"{out.relative_to(ROOT)}: {out.stat().st_size // 1024} KB")
    print(f"wrote {PAGE.relative_to(ROOT)}: {len(releases)} releases, {sum(len(r['stories']) for r in big)} stories")
