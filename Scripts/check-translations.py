#!/usr/bin/env python3
"""Fails when a string in the catalog has no Turkish translation."""
import json
import pathlib
import sys

catalog = json.loads((pathlib.Path(__file__).parent.parent / "App/Localizable.xcstrings").read_text())
missing = [key for key, entry in catalog["strings"].items() if "tr" not in entry.get("localizations", {})]
for key in missing:
    print(f"No Turkish translation: {key}")
sys.exit(bool(missing))
