#!/usr/bin/env python3
"""Writes the website GitHub Pages serves from docs/.

Each page in Scripts/site/pages has its text once per language, side by side:
  [[English|Türkçe]]             a text in both languages
  {{image name WxH: alt}}        a picture, which exists once per language
  {{image name WxH zoom: alt}}   the same, opening larger when clicked
  {{since 1.2.3}}                says which version brings something, until that version is out

What search engines and AI assistants read comes from the same pages, so it cannot say anything else: the structured
data in each page, sitemap.xml, llms.txt and llms-full.txt. The page of changes is made from CHANGELOG.md and
CHANGELOG.tr.md, without what is not released yet.
"""
import hashlib
import html
import json
import pathlib
import re

root = pathlib.Path(__file__).parent.parent
source = root / "Scripts/site"


def stamped(match: re.Match) -> str:
    """Browsers keep these files for a while. A new address with every change keeps old styles off new pages."""
    return f"{match[0]}?{hashlib.sha256((root / 'docs' / match[0]).read_bytes()).hexdigest()[:8]}"


layout = re.sub(r"site\.(?:css|js)", stamped, (source / "layout.html").read_text())
version = re.search(r"MARKETING_VERSION = (\S+)", (root / "Config/Base.xcconfig").read_text())[1]

BASE = "https://bahattincinic.github.io/kulvar/"
REPOSITORY = "https://github.com/bahattincinic/kulvar"
PAGES = {
    "index": None,
    "features": "[[Features|Özellikler]]",
    "sources": "[[Sources|Kaynaklar]]",
    "ai": "[[AI assistant|Yapay zekâ]]",
    "data": "[[Your data|Verilerin]]",
    "download": "[[Download|İndir]]",
    "support": "[[Help|Yardım]]",
    "changelog": "[[What's new|Yenilikler]]",
    "privacy": "[[Privacy policy|Gizlilik politikası]]",
}
# Linked from the foot of every page, not from the menu.
QUIET = ("support", "changelog", "privacy")
LANGUAGES = {
    "en": {"folder": "", "root": "", "other_lang": "tr", "other_short": "TR", "other_name": "Türkçe", "other_root": "tr/"},
    "tr": {"folder": "tr/", "root": "../", "other_lang": "en", "other_short": "EN", "other_name": "English", "other_root": "../"},
}
FOOTER = (
    "[[Kulvar is not affiliated with Garmin, Polar or Apple. Screens show demo data; demo routes © OpenStreetMap contributors. Route planning uses OpenStreetMap data and <a href=\"https://github.com/tilezen/joerd/blob/master/docs/attribution.md\">Terrain Tiles</a>."
    "|Kulvar’ın Garmin, Polar veya Apple ile bir bağı yoktur. Görseller demo veri gösterir; demo rotalar © OpenStreetMap katkıcıları. Rota planlama OpenStreetMap verisini ve <a href=\"https://github.com/tilezen/joerd/blob/master/docs/attribution.md\">Terrain Tiles</a>'ı kullanır.]]"
)
# In the words people search with, unlike the headings on the pages.
FEATURES = (
    "[[Garmin Connect sync, Polar Flow sync, Apple Health workouts on iPhone and iPad, Weekly training summary by sport, Training calendar, Year over year comparison, Fitness and fatigue, "
    "Personal records, Training goals, Race countdown, Route map coloured by gradient, Heart rate and power charts, Power curve, "
    "Heart rate and power zones, Swim lengths, Strength workout player with animated exercises, Animated swimming drills, Interval workouts for bike and run, Route planner with loop suggestions, Export to TrainingPeaks and Zwift, GPX and FIT export, FIT backup, Share pictures for stories and posts, Home Screen widgets, Apple Watch app and complications, MCP server for AI assistants"
    "|Garmin Connect senkronizasyonu, Polar Flow senkronizasyonu, iPhone ve iPad'de Apple Sağlık antrenmanları, Spora göre haftalık antrenman özeti, Antrenman takvimi, Yıl karşılaştırması, Kondisyon ve "
    "yorgunluk, Kişisel rekorlar, Antrenman hedefleri, Yarış geri sayımı, Eğime göre renkli rota haritası, Nabız ve güç grafikleri, "
    "Güç eğrisi, Nabız ve güç bölgeleri, Havuz boyları, Hareketli egzersizlerle kuvvet antrenmanı oynatıcısı, Hareketli yüzme drill'leri, Bisiklet ve koşu interval antrenmanları, Tur öneren rota planlayıcı, TrainingPeaks ve Zwift'e aktarma, GPX ve FIT dışa aktarma, FIT yedeği, Hikâye ve gönderi görselleri, Ana ekran widget'ları, Apple Watch uygulaması ve komplikasyonları, AI asistanları "
    "için MCP sunucusu]]"
)
ARROW = (
    '<svg aria-hidden="true" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" '
    'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 19 19 5M6 5h13v13"/></svg>'
)


def translate(text: str, lang: str) -> str:
    return re.sub(r"\[\[(.*?)\|(.*?)\]\]", lambda m: m[1 if lang == "en" else 2], text, flags=re.S)


def address(page: str, lang: str) -> str:
    return BASE + LANGUAGES[lang]["folder"] + ("" if page == "index" else f"{page}.html")


def pictures(text: str, lang: str, prefix: str) -> str:
    seen = 0

    def picture(match: re.Match) -> str:
        nonlocal seen
        name, width, height, zoom, alt = match.groups()
        file = f"images/{name}-{lang}.webp"
        if not (root / "docs" / file).exists():
            raise SystemExit(f"docs/{file} is missing")
        kind = "watch" if name.startswith("watch-") else "pad" if "-ipad" in name and zoom else "phone" if int(height) > int(width) else "mac"
        # The first pictures are on screen at once; the rest can wait until they are near.
        loading = 'fetchpriority="high"' if zoom else 'loading="lazy"' if seen else ""
        seen += 1
        alt = html.escape(alt)
        image = f'<img src="{prefix}{file}" alt="{alt}" width="{width}" height="{height}" {loading}'.rstrip()
        if zoom:
            return f'<button class="{kind}" type="button" data-zoom aria-label="{alt}">{image}></button>'
        return f'{image} class="shot {kind}">'

    return re.sub(r"{{image (\S+) (\d+)x(\d+)( zoom)?: (.*?)}}", picture, text)


def changelog(lang: str) -> str:
    """Every released version with its date, newest first."""
    def versions(file: str) -> dict[str, tuple[str, str]]:
        found = re.findall(r"^## (\S+) \((\d{4}-\d\d-\d\d)\)\n(.*?)(?=^## |\Z)", (root / file).read_text(), flags=re.M | re.S)
        return {name: (date, text) for name, date, text in found}

    english = versions("CHANGELOG.md")
    chosen = english if lang == "en" else versions("CHANGELOG.tr.md")
    if missing := english.keys() ^ chosen.keys():
        raise SystemExit(f"Not in both changelogs: {', '.join(sorted(missing))}")
    months = ("January February March April May June July August September October November December" if lang == "en"
              else "Ocak Şubat Mart Nisan Mayıs Haziran Temmuz Ağustos Eylül Ekim Kasım Aralık").split()

    def entry(name: str, date: str, text: str) -> str:
        year, month, day = date.split("-")
        body, in_list = "", False
        for block in re.split(r"\n(?=- |###|\n)", text.strip()):
            block = " ".join(block.split())
            if in_list and not block.startswith("- "):
                body, in_list = body + "</ul>", False
            words = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", html.escape(re.sub(r"^(?:###|-) ", "", block), quote=False))
            if block.startswith("### "):
                body += f"<h3>{words}</h3>"
            elif block.startswith("- "):
                body, in_list = body + ("" if in_list else "<ul>") + f"<li>{words}</li>", True
            elif block:
                body += f"<p>{words}</p>"
        body += "</ul>" if in_list else ""
        return (f'<section class="release" id="v{name}"><div><h2>{name}</h2>'
                f'<time datetime="{date}">{int(day)} {months[int(month) - 1]} {year}</time></div><div>{body}</div></section>')

    return "\n".join(entry(name, *chosen[name]) for name in english)


def news(text: str) -> str:
    """What the next version brings is marked with its number, and with nothing once it is out."""
    newest = re.search(r"^## (\S+) \(\d{4}-", (root / "CHANGELOG.md").read_text(), flags=re.M)[1]
    number = lambda name: tuple(map(int, name.split(".")))
    return re.sub(r" ?{{since (\S+)}}", lambda m: f' <span class="since">[[Starting with {m[1]}|{m[1]} ile geliyor]]</span>'
                  if number(m[1]) > number(newest) else "", text)


def plain(text: str) -> str:
    return " ".join(html.unescape(re.sub(r"<[^>]+>", "", text)).split())


def structured_data(page: str, lang: str, title: str, description: str, body: str) -> str:
    url = address(page, lang)
    author = {"@type": "Person", "name": "Bahattin Cinic", "url": "https://github.com/bahattincinic"}
    site = {"@type": "WebSite", "@id": f"{BASE}#website", "name": "Kulvar", "url": BASE, "inLanguage": ["en", "tr"]}
    graph: list[dict] = [
        site,
        {
            "@type": "WebPage", "@id": url, "url": url, "name": title, "description": description, "inLanguage": lang,
            "isPartOf": {"@id": site["@id"]}, "about": {"@id": f"{BASE}#app"},
            "primaryImageOfPage": f"{BASE}images/social-{lang}.png",
        },
    ]
    if page in ("index", "download"):
        graph.append({
            "@type": "SoftwareApplication", "@id": f"{BASE}#app", "name": "Kulvar", "url": address("index", lang),
            "description": translate((source / "pages/index.html").read_text().split("\n---\n")[1], lang).strip(),
            "applicationCategory": "SportsApplication", "operatingSystem": "macOS 15, iOS 18, iPadOS 18, watchOS 11", "softwareVersion": version,
            "downloadUrl": f"{REPOSITORY}/releases/latest/download/Kulvar.dmg", "installUrl": address("download", lang),
            "releaseNotes": address("changelog", lang), "license": f"{REPOSITORY}/blob/main/LICENSE",
            "isAccessibleForFree": True, "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
            "inLanguage": ["en", "tr"], "author": author, "sameAs": REPOSITORY,
            "image": f"{BASE}images/icon.png", "featureList": translate(FEATURES, lang).split(", "),
            "screenshot": [f"{BASE}images/{name}-{lang}.webp" for name in ("overview-mac-dark", "overview-dark", "activity", "activity-ipad", "watch-week")],
        })
        graph.append({
            "@type": "SoftwareSourceCode", "name": "Kulvar", "codeRepository": REPOSITORY, "programmingLanguage": "Swift",
            "license": f"{REPOSITORY}/blob/main/LICENSE", "author": author, "targetProduct": {"@id": f"{BASE}#app"},
        })
    if page != "index":
        names = [("Kulvar", address("index", lang)), (translate(PAGES[page], lang), url)]
        graph.append({
            "@type": "BreadcrumbList",
            "itemListElement": [
                {"@type": "ListItem", "position": place, "name": name, "item": item}
                for place, (name, item) in enumerate(names, 1)
            ],
        })
    questions = re.findall(r"<summary>(.*?)</summary>\s*<p>(.*?)</p>", body, flags=re.S)
    if questions:
        graph.append({
            "@type": "FAQPage",
            "mainEntity": [
                {"@type": "Question", "name": plain(q), "acceptedAnswer": {"@type": "Answer", "text": plain(a)}}
                for q, a in questions
            ],
        })
    # "</" would end the script element it is written into.
    return json.dumps({"@context": "https://schema.org", "@graph": graph}, ensure_ascii=False, indent=1).replace("</", "<\\/")


def label_cells(text: str) -> str:
    """Gives every cell the name of its column, which a narrow screen shows in place of the head of the table."""
    def label(match: re.Match) -> str:
        names = [plain(name) for name in re.findall(r'<th scope="col">(.*?)</th>', match[0], flags=re.S)]

        def row(line: re.Match) -> str:
            left = iter(names)
            return re.sub(r"<td", lambda _: f'<td data-source="{html.escape(next(left))}"', line[0])

        return re.sub(r'<tr><th scope="row">.*?</tr>', row, match[0], flags=re.S)

    return re.sub(r"<table>.*?</table>", label, text, flags=re.S)


def rows(table: re.Match) -> str:
    """A table as one line for each of its rows."""
    lines = re.findall(r'<th scope="row">(.*?)</th>(.*?)</tr>', table[0], flags=re.S)
    cells = lambda text: re.findall(r'<td data-source="(.*?)"[^>]*>(.*?)</td>', text)
    return "".join(f"\n- **{name}:** " + "; ".join(f"{source}: {value}" for source, value in cells(rest)) for name, rest in lines) + "\n\n"


def markdown(body: str, page: str) -> str:
    """The text of a page, for assistants that read text better than HTML."""
    text = re.sub(r"<(svg|button|nav|div class=\"(?:display|chat|contents)\"|p class=\"contents\").*?</\1>", "", body, flags=re.S)
    text = re.sub(r'<div class="(?:display|chat)".*?(?=</section>|<div><div class="eyebrow">)', "", text, flags=re.S)
    text = re.sub(r'<div class="eyebrow">.*?</div>|<p class="(?:contents|actions)">.*?</p>|<img[^>]*>', "", text, flags=re.S)
    text = re.sub(r"<pre><code>(.*?)</code></pre>", lambda m: "\n```\n" + m[1].replace("\n", "\x00") + "\n```\n", text, flags=re.S)
    # A card that is one big link reads better as its heading and text.
    text = re.sub(r"<a [^>]*>(\s*<h3>.*?)</a>", r"\1", text, flags=re.S)
    text = re.sub(r'<a [^>]*href="(https?:[^"]+)"[^>]*>(.*?)</a>', r"[\2](\1)", text, flags=re.S)
    text = re.sub(r'<a [^>]*href="([a-z]+\.html)[^"]*"[^>]*>(.*?)</a>', rf"[\2]({BASE}\1)", text, flags=re.S)
    text = re.sub(r"<h1>(.*?)</h1>", lambda m: "\n\n## " + plain(m[1].replace("<br>", " ")), text, flags=re.S)
    text = re.sub(r"<(?:h2|summary)>", "\n\n### ", text)
    text = re.sub(r"<h3>", "\n\n#### ", text)
    text = re.sub(r"<dt>(.*?)</dt>\s*<dd>", r"\n- **\1:** ", text, flags=re.S)
    text = re.sub(r"<table>.*?</table>", rows, text, flags=re.S)
    text = re.sub(r"<ul>\s*<li>|<li>(?!\s*<h3>)", "\n- ", text)
    text = re.sub(r"</?(?:p|h2|h3|summary)[^>]*>", "\n\n", text)
    lines = [" ".join(html.unescape(re.sub(r"<[^>]+>", "", line)).split()) if "\x00" not in line else html.unescape(line).replace("\x00", "\n")
             for line in text.splitlines()]
    return re.sub(r"\n{3,}", "\n\n", "\n".join(lines)).strip()


summaries, texts = [], []
for lang, words in LANGUAGES.items():
    for page in PAGES:
        title, description, hero, main = (
            translate(part, lang) for part in news((source / f"pages/{page}.html").read_text()).split("\n---\n"))
        title, description = title.strip(), description.strip()
        main = label_cells(main.replace("{{changelog}}", changelog(lang)))
        nav = "".join(
            f'<a href="{other}.html"{" aria-current=page" if other == page else ""}>{label}</a>'
            for other, label in PAGES.items() if label and other not in QUIET
        )
        menu, quiet = (
            "".join(f'<li><a href="{other}.html">{label}</a></li>' for other, label in PAGES.items() if label and (other in QUIET) == is_quiet)
            for is_quiet in (False, True))
        alternates = "\n".join(
            f'<link rel="alternate" hreflang="{code}" href="{address(page, other)}">'
            for code, other in (("en", "en"), ("tr", "tr"), ("x-default", "en"))
        )
        values = words | {
            "lang": lang, "page": page, "title": title, "description": description, "hero": hero, "main": main, "nav": nav, "menu": menu, "quiet": quiet,
            "footer": FOOTER, "url": address(page, lang), "base": BASE, "alternates": alternates, "arrow": ARROW,
            "other_href": words["other_root"] + ("" if page == "index" else f"{page}.html"),
            "data": structured_data(page, lang, title, description, hero + main),
        }
        text = layout
        # Twice, because the pages name the folder of the pictures too.
        for _ in range(2):
            text = re.sub(r"{{(\w+)}}", lambda m: values[m[1]], text)
        text = pictures(translate(text, lang), lang, words["root"])
        target = root / "docs" / words["folder"] / f"{page}.html"
        target.parent.mkdir(exist_ok=True)
        target.write_text(text)
        if lang == "en":
            summaries.append(f"- [{title}]({address(page, lang)}): {description}")
            body = re.sub(r"{{image .*?}}", "", hero + main)
            texts.append(f"<!-- {address(page, lang)} -->\n" + markdown(body, page))

urls = "".join(
    f"  <url>\n    <loc>{address(page, lang)}</loc>\n"
    + "".join(
        f'    <xhtml:link rel="alternate" hreflang="{code}" href="{address(page, other)}"/>\n'
        for code, other in (("en", "en"), ("tr", "tr"), ("x-default", "en")))
    + "  </url>\n"
    for page in PAGES for lang in LANGUAGES
)
(root / "docs/sitemap.xml").write_text(
    '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
    f'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n{urls}</urlset>\n')

intro = f"""# Kulvar

> Kulvar is a free, open source app for Mac, iPhone, iPad and Apple Watch that reads activities from Garmin with the owner's own Garmin Connect Personal API key, from Polar with the owner's own AccessLink client, or from Apple Health on iPhone and iPad, and shows what they add up to: weekly summaries, comparisons, training calendar, form, records, goals, races, maps and charts.

- Platforms: macOS 15 or later (Apple silicon and Intel), iOS 18, iPadOS 18, watchOS 11 or later. The watch app shows the week, form, goals and next race and records nothing
- Languages: English and Turkish
- Price: free, MIT license, no account, no subscription
- Current version: {version}
- Sources: Garmin Connect and Polar Flow on Mac, iPhone and iPad; Apple Health (Apple Watch and other apps) on iPhone and iPad only; one at a time
- Data: kept on the device in SQLite and FIT files; there is no Kulvar server
- AI assistants: the Mac app is a read-only MCP server for Claude, Claude Code, Codex, GitHub Copilot and Cursor
- Install: DMG for the Mac; the app for iPhone, iPad and Apple Watch is built from source with Xcode and is not on the App Store
- Kulvar is not affiliated with Garmin, Polar or Apple. "Kulvar" is Turkish for a lane, in the pool and on the track.
"""
(root / "docs/llms.txt").write_text(
    intro + "\n## Pages\n\n" + "\n".join(summaries) + f"""

## Source and documentation

- [README]({REPOSITORY}/blob/main/README.md): features, installing, building for an iPhone, tests
- [Architecture]({REPOSITORY}/blob/main/docs/architecture.md): modules and the decisions behind them
- [Releases]({REPOSITORY}/releases): versions of the Mac app and what changed

## Optional

- [All pages as one text]({BASE}llms-full.txt)
- [Turkish website]({BASE}tr/)
""")
(root / "docs/llms-full.txt").write_text(intro + "\n" + "\n\n".join(texts) + "\n")
