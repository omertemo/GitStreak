#!/bin/bash
# GitStreak.app paketini derler: build/GitStreak.app
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD="swift build -c release --build-system native"
$BUILD 2>&1 | grep -v deprecated
BIN="$($BUILD --show-bin-path 2>/dev/null)/GitStreak"

APP=build/GitStreak.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/GitStreak"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null
echo "✓ $APP"
