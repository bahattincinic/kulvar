#!/bin/sh
# Builds the Mac app into dist/ as a DMG, with the feed that tells installed copies about it.
# Usage: Scripts/release.sh 0.2.0
# Signs with SPARKLE_PRIVATE_KEY, or without it with the key in this Mac's Keychain.
set -eu
cd "$(dirname "$0")/.."
version=$1
# Sparkle compares build numbers, so they must only ever grow.
build=${KULVAR_BUILD:-$(git rev-list --count HEAD)}
repository=https://github.com/bahattincinic/kulvar
derived=build/release
# The same name every time, so the website can link to the newest one.
name=Kulvar.dmg

# There is no paid Apple account behind this, so the app is signed ad hoc. The hardened runtime would then refuse to
# load Sparkle, and only matters for notarization.
rm -rf dist "$derived/Build/Products"
mkdir -p dist/content
xcodebuild build -project Kulvar.xcodeproj -scheme Kulvar -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath "$derived" -quiet ONLY_ACTIVE_ARCH=NO ARCHS='arm64 x86_64' \
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= KULVAR_BUNDLE_ID=app.kulvar.Kulvar \
    ENABLE_HARDENED_RUNTIME=NO CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO

ditto "$derived/Build/Products/Release/Kulvar.app" dist/content/Kulvar.app
codesign --verify --deep --strict dist/content/Kulvar.app
ln -s /Applications dist/content/Applications
hdiutil create -volname Kulvar -srcfolder dist/content -format UDZO -ov -quiet "dist/$name"
rm -rf dist/content

sign=$derived/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update
if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    signature=$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign" --ed-key-file - "dist/$name")
else
    signature=$("$sign" --account app.kulvar "dist/$name")
fi

# What changed: the commits since the last release.
previous=$(git describe --tags --abbrev=0 --match 'v*' HEAD^ 2>/dev/null || true)
if [ -n "$previous" ]; then
    git log --reverse --format='- %s' "$previous..HEAD" >dist/notes.md
else
    echo "The first release." >dist/notes.md
fi

python3 - "$version" "$build" "$signature" "$repository" "$name" <<'PY'
import email.utils, html, pathlib, sys
version, build, signature, repository, name = sys.argv[1:]
lines = pathlib.Path("dist/notes.md").read_text().splitlines()
notes = "".join(f"<li>{html.escape(line.removeprefix('- '))}</li>" for line in lines)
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
      <description><![CDATA[<ul>{notes}</ul>]]></description>
      <enclosure url="{repository}/releases/download/v{version}/{name}" type="application/octet-stream" {signature}/>
    </item>
  </channel>
</rss>
""")
PY
ls -lh dist
