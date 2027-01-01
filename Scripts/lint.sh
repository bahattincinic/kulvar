#!/bin/sh
# Says where the code is not formatted as .swift-format asks. With --fix it is formatted instead.
cd "$(dirname "$0")/.." || exit 1
set -- "${1:-}" App AppTests UITests Shared Widgets Watch Packages/KulvarCore/Package.swift Packages/KulvarCore/Sources Packages/KulvarCore/Tests
mode=$1
shift
if [ "$mode" = "--fix" ]; then exec swift format --in-place --recursive "$@"; fi
exec swift format lint --strict --recursive "$@"
