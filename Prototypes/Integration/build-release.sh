#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$1"
[[ ! -e "$app" ]]
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun swiftc -swift-version 5 -O main.swift -o "$app/Contents/MacOS/FotoSort"
xcrun swiftc -swift-version 5 -O viewer.swift -o "$app/Contents/Resources/viewer"
xcrun swiftc -swift-version 5 -O ../Import/main.swift -o "$app/Contents/Resources/importer"
cp Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app/Contents/Resources/viewer"
codesign --force --sign - "$app/Contents/Resources/importer"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
