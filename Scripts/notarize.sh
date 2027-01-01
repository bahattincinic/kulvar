#!/bin/sh
# Has Apple check an app or a DMG, and puts the ticket on it, so that it opens without a warning and without internet.
# Usage: Scripts/notarize.sh <file>
set -eu
file=$1
sent=$file
case $file in *.app)
    sent=${file%.app}-to-check.zip
    ditto -c -k --keepParent "$file" "$sent" ;;
esac
answer=$(xcrun notarytool submit "$sent" --keychain-profile kulvar --wait --output-format json)
[ "$sent" = "$file" ] || rm "$sent"
field() { printf '%s' "$answer" | plutil -extract "$1" raw -; }
if [ "$(field status)" != Accepted ]; then
    xcrun notarytool log "$(field id)" --keychain-profile kulvar >&2
    exit 1
fi
xcrun stapler staple -q "$file"
