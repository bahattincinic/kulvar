#!/usr/bin/env python3
"""Writes the website GitHub Pages serves from docs/.

Each page in Scripts/site/pages has its text once per language, side by side:
  [[English|Türkçe]]        a text in both languages
  {{image name WxH: alt}}   a picture, which exists once per language
"""
import html
import pathlib
import re

root = pathlib.Path(__file__).parent.parent
source = root / "Scripts/site"
layout = (source / "layout.html").read_text()

PAGES = {
    "index": None,
    "features": "[[Features|Özellikler]]",
    "ai": "[[AI|AI]]",
    "download": "[[Download|İndir]]",
    "data": "[[Your data|Verilerin]]",
}
LANGUAGES = {
    "en": {"folder": "", "root": "", "other_lang": "tr", "other_name": "Türkçe", "other_root": "tr/"},
    "tr": {"folder": "tr/", "root": "../", "other_lang": "en", "other_name": "English", "other_root": "../"},
}
FOOTER = (
    "[[Kulvar is not affiliated with Garmin. Screenshots show demo data."
    "|Kulvar'ın Garmin ile bir bağı yoktur. Ekran görüntüleri demo veridir.]]"
)


def translate(text: str, lang: str) -> str:
    return re.sub(r"\[\[(.*?)\|(.*?)\]\]", lambda m: m[1 if lang == "en" else 2], text, flags=re.S)


def pictures(text: str, lang: str, prefix: str) -> str:
    def picture(match: re.Match) -> str:
        name, width, height, alt = match.groups()
        file = f"images/{name}-{lang}.webp"
        if not (root / "docs" / file).exists():
            raise SystemExit(f"docs/{file} is missing")
        return (
            f'<img class="{"phone" if int(height) > int(width) else "mac"}" src="{prefix}{file}" '
            f'alt="{html.escape(alt)}" width="{width}" height="{height}">'
        )

    return re.sub(r"{{image (\S+) (\d+)x(\d+): (.*?)}}", picture, text)


for lang, words in LANGUAGES.items():
    for page, name in PAGES.items():
        title, description, hero, main = (source / f"pages/{page}.html").read_text().split("\n---\n")
        nav = "".join(
            f'<a href="{other}.html"{" aria-current=page" if other == page else ""}>{label}</a>'
            for other, label in PAGES.items() if label
        )
        file = "" if page == "index" else f"{page}.html"
        values = words | {
            "lang": lang, "page": page, "title": title.strip(), "description": description.strip(), "hero": hero,
            "main": main, "nav": nav, "footer": FOOTER, "other_href": words["other_root"] + file,
        }
        text = re.sub(r"{{(\w+)}}", lambda m: values[m[1]], layout)
        text = pictures(translate(text, lang), lang, words["root"])
        target = root / "docs" / words["folder"] / f"{page}.html"
        target.parent.mkdir(exist_ok=True)
        target.write_text(text)
