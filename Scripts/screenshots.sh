#!/bin/sh
# Takes the README pictures. Usage: Scripts/screenshots.sh mac|iphone [en|tr]
set -eu
cd "$(dirname "$0")/.."
platform=$1
language=${2:-en}
output=TestResults/$platform-$language
case $platform in
mac) destination='platform=macOS' ;;
iphone) destination="platform=iOS Simulator,name=${KULVAR_SIMULATOR:-Kulvar iPhone}" ;;
*) echo "mac or iphone?" >&2; exit 2 ;;
esac
result=TestResults/$platform-$language-shots.xcresult
raw=TestResults/$platform-$language-raw
rm -rf "$result" "$raw"
mkdir -p "$output"
# xcodebuild hands TEST_RUNNER_ variables to the tests without the prefix.
TEST_RUNNER_KULVAR_LANGUAGE=$language xcodebuild test -project Kulvar.xcodeproj -scheme Screenshots -destination "$destination" \
    -derivedDataPath "build/$platform-$language-shots" -resultBundlePath "$result" -quiet
xcrun xcresulttool export attachments --path "$result" --output-path "$raw"
python3 - "$raw" "$output" <<'PY'
import json, pathlib, shutil, sys
raw, output = map(pathlib.Path, sys.argv[1:])
for test in json.loads((raw / "manifest.json").read_text()):
    for item in test["attachments"]:
        name = item["suggestedHumanReadableName"].split("_")[0]
        shutil.copy(raw / item["exportedFileName"], output / f"{name}.png")
PY
