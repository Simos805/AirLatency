#!/bin/zsh
# Χρήση: ./build.sh [φάκελος εξόδου]
set -e
cd "${0:A:h}"
APP="${1:-.}/AirLatency.app"
HELPER="$APP/Contents/Helpers/GameModeHelper.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$HELPER/Contents/MacOS"
cp Helper/Info.plist "$HELPER/Contents/Info.plist"
xcrun swiftc -O -swift-version 5 -target arm64-apple-macos15.0 Helper/main.swift -o "$HELPER/Contents/MacOS/GameModeHelper"
cp Info.plist "$APP/Contents/Info.plist"
python3 localize.py "$APP/Contents/Resources"
xcrun swiftc -O -swift-version 5 -enable-bare-slash-regex -target arm64-apple-macos15.0 Sources/*.swift -o "$APP/Contents/MacOS/AirLatency"
xcrun actool AppIcon.icon --compile "$APP/Contents/Resources" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 15.0 --output-partial-info-plist "$(mktemp)" --errors --warnings >/dev/null
codesign --force --sign - "$HELPER"
# Σταθερή ταυτότητα, ώστε το «Άνοιγμα κατά τη σύνδεση» να αντέχει σε νέα build.
codesign --force --sign - -r='designated => identifier "local.airlatency"' "$APP"
