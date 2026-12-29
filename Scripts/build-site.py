#!/usr/bin/env python3
"""Fills Scripts/site/template.html with each language and writes the pages GitHub Pages serves from docs/."""
import html
import json
import pathlib
import re

root = pathlib.Path(__file__).parent.parent
template = (root / "Scripts/site/template.html").read_text()
MAC_HEIGHT = "1478"  # of the 2000-pixel-wide Mac pictures

for language, target in {"en": "docs/index.html", "tr": "docs/tr/index.html"}.items():
    words = json.loads((root / f"Scripts/site/{language}.json").read_text()) | {"mac_height": MAC_HEIGHT}
    page = re.sub(r"{{(\w+)}}", lambda match: html.escape(words[match[1]]), template)
    (root / target).write_text(page)
