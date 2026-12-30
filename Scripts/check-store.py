#!/usr/bin/env python3
"""Checks the App Store texts against Apple's limits, and that every language is complete."""
import pathlib
import sys

store = pathlib.Path(__file__).parent.parent / "Store"
# Keywords and review notes are counted in bytes, the rest in characters.
LIMITS = {"name": 30, "subtitle": 30, "promotional_text": 170, "description": 4000}
problems = []
for folder in sorted(path for path in store.iterdir() if path.is_dir()):
    for field, limit in LIMITS.items():
        length = len((folder / f"{field}.txt").read_text().strip())
        if not 2 <= length <= limit:
            problems.append(f"{folder.name}/{field}: {length} of {limit}")
    keywords = (folder / "keywords.txt").read_text().strip()
    if len(keywords.encode()) > 100:
        problems.append(f"{folder.name}/keywords: {len(keywords.encode())} of 100 bytes")
    for word in ("garmin", "strava", "apple"):
        if word in keywords.lower() or word in (folder / "name.txt").read_text().lower():
            problems.append(f"{folder.name}: {word} is someone else's trademark")
    for field in ("privacy_url", "support_url", "marketing_url"):
        if not (folder / f"{field}.txt").read_text().startswith("https://"):
            problems.append(f"{folder.name}/{field}")
notes = len((store / "review_notes.txt").read_bytes())
if notes > 4000:
    problems.append(f"review_notes: {notes} of 4000 bytes")
sys.exit("\n".join(problems) or 0)
