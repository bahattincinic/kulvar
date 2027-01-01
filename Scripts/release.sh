#!/bin/sh
# Builds the Mac app into dist/ as a DMG, with the feed that tells installed copies about it.
# Usage: Scripts/release.sh 0.2.0
# Signs the update with SPARKLE_PRIVATE_KEY, or without it with the key in this Mac's Keychain. What else it needs is in
# mac-app.sh.
set -eu
cd "$(dirname "$0")/.."
version=$1
# Sparkle compares build numbers, so they must only ever grow.
build=${KULVAR_BUILD:-$(git rev-list --count HEAD)}
repository=https://github.com/bahattincinic/kulvar
derived=build/release
# The same name every time, so the website can link to the newest one.
name=Kulvar.dmg

rm -rf dist
mkdir -p dist/content

# What changed, in the words of the changelog. A version that is not in it yet is not ready.
python3 - "$version" <<'PY'
import pathlib, re, sys
text = pathlib.Path("CHANGELOG.md").read_text()
found = re.search(rf"^## {re.escape(sys.argv[1])} \(\d{{4}}-\d\d-\d\d\)\n(.*?)(?=^## |\Z)", text, re.M | re.S)
if not found:
    sys.exit(f"CHANGELOG.md has no dated section for {sys.argv[1]}")
# One line for each paragraph, as GitHub breaks lines in release notes where the file does.
pathlib.Path("dist/notes.md").write_text(re.sub(r"\n  (?=\S)", " ", found[1].strip()) + "\n")
PY

KULVAR_BUILD=$build Scripts/mac-app.sh "$version"
ditto "$derived/Kulvar.app" dist/content/Kulvar.app
ln -s /Applications dist/content/Applications
hdiutil create -volname Kulvar -srcfolder dist/content -format UDZO -ov -quiet "dist/$name"
rm -rf dist/content
codesign --timestamp --sign "$(codesign -dvv "$derived/Kulvar.app" 2>&1 | sed -n 's/^Authority=\(Developer ID Application: .*\)/\1/p')" "dist/$name"
Scripts/notarize.sh "dist/$name"

sign=$derived/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    signature=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign" --ed-key-file - "dist/$name")
else
    signature=$("$sign" --account app.kulvar "dist/$name")
fi

python3 - "$version" "$build" "$signature" "$repository" "$name" <<'PY'
import email.utils, html, pathlib, re, sys
version, build, signature, repository, name = sys.argv[1:]


def line(text):
    if text.startswith("### "): return f"</ul><h4>{html.escape(text[4:])}</h4><ul>"
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", html.escape(text.removeprefix("- ")))
    return f"<li>{text}</li>" if text else ""


notes = "".join(map(line, pathlib.Path("dist/notes.md").read_text().splitlines()))
pathlib.Path("dist/appcast.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Kulvar</title>
    <item>
      <title>{version}</title>
      <pubDate>{email.utils.formatdate()}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <description><![CDATA[{('<ul>' + notes + '</ul>').replace('<ul></ul>', '')}]]></description>
      <enclosure url="{repository}/releases/download/v{version}/{name}" type="application/octet-stream" {signature}/>
    </item>
  </channel>
</rss>
""")
PY
ls -lh dist
