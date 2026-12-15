#!/bin/bash
set -eu
cd "$(dirname "$0")"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
sed '/^app.delegate = appDelegate/,$d' main.swift > "$temp/main.swift"
cat tests/screenshots.swift >> "$temp/main.swift"
swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" "$temp/main.swift" Motion.swift Palette.swift Profiles.swift -o "$temp/PaletteDemo"
"$temp/PaletteDemo" -AppleLanguages '(en)'
