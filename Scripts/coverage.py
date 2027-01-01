#!/usr/bin/env python3
"""Writes how much of each module the core tests reach, as a table. Usage: coverage.py <path of the JSON from swift test>"""
import collections
import json
import sys

lines = collections.defaultdict(lambda: [0, 0])
for file in json.load(open(sys.argv[1]))["data"][0]["files"]:
    _, found, rest = file["filename"].partition("/KulvarCore/Sources/")
    if not found:
        continue
    for name in (rest.split("/")[0], "**All**"):
        lines[name][0] += file["summary"]["lines"]["covered"]
        lines[name][1] += file["summary"]["lines"]["count"]
print("| Module | Lines covered |\n| --- | --: |")
for name, (covered, count) in sorted(lines.items(), key=lambda item: (item[0] == "**All**", item[0])):
    print(f"| {name} | {covered / max(count, 1):.0%} |")
