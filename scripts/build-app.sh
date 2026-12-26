#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="dist/Wallflow.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Wallflow "$APP/Contents/MacOS/Wallflow"
cp -R Resources/Wallpapers "$APP/Contents/Resources/Wallpapers"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if command -v codesign >/dev/null; then
  codesign --force --deep --sign - "$APP"
fi
printf '\nBuilt %s\n' "$APP"
