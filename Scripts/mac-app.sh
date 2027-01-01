#!/bin/sh
# Builds the Mac app for others to install: signed with a Developer ID and checked by Apple, which puts its ticket on it.
# Leaves build/release/Kulvar.app. Needs a Developer ID Application certificate in the Keychain, and once:
#   xcrun notarytool store-credentials kulvar --key <AuthKey.p8> --key-id <ID> --issuer <ID>
# Usage: Scripts/mac-app.sh 0.2.0
set -eu
cd "$(dirname "$0")/.."
version=$1
# Sparkle compares build numbers, so they must only ever grow.
build=${KULVAR_BUILD:-$(git rev-list --count HEAD)}
bundle=${KULVAR_BUNDLE_ID:-app.kulvar.Kulvar}
derived=build/release
app=$derived/Kulvar.app
identity=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)
[ -n "$identity" ] || { echo "No Developer ID Application certificate in the Keychain" >&2; exit 1; }

rm -rf "$derived/Build/Products" "$app"
xcodebuild build -project Kulvar.xcodeproj -scheme Kulvar -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath "$derived" -quiet ONLY_ACTIVE_ARCH=NO ARCHS='arm64 x86_64' \
    MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" KULVAR_BUNDLE_ID="$bundle" \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$identity" DEVELOPMENT_TEAM= \
    OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
ditto "$derived/Build/Products/Release/Kulvar.app" "$app"

# Xcode signs the framework and not the programs inside it. From the inside out, as each signature covers what it holds.
sign() { codesign --force --options runtime --timestamp --preserve-metadata=entitlements --sign "$identity" "$@"; }
sparkle=$app/Contents/Frameworks/Sparkle.framework
for part in "$sparkle"/Versions/B/XPCServices/*.xpc "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app" \
    "$sparkle" "$app"; do sign "$part"; done
codesign --verify --deep --strict "$app"

Scripts/notarize.sh "$app"
