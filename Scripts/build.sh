#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache"
swift build -c release --product DiffNote
if [[ ! -f .build/AppIcon.icns || Scripts/icon.swift -nt .build/AppIcon.icns ]]; then
    swift Scripts/icon.swift
    iconutil -c icns .build/AppIcon.iconset -o .build/AppIcon.icns
fi
app=dist/DiffNote.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/DiffNote "$app/Contents/MacOS/"
cp .build/AppIcon.icns "$app/Contents/Resources/"
cp Scripts/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" dist/DiffNote.zip
echo "$PWD/$app"
