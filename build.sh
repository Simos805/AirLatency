#!/bin/zsh
# Χρήση: ./build.sh [φάκελος εξόδου]
set -e
cd "${0:A:h}"
APP="${1:-.}/AirLatency.app"
HELPER="$APP/Contents/Helpers/GameModeHelper.app"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"

# Το Sparkle κατεβαίνει μία φορά, από την επίσημη σελίδα του, και ελέγχεται το αποτύπωμά του.
VERSION=2.11.1
SHA256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
if [[ ! -d ".sparkle/$VERSION" ]]; then
  TMP="$(mktemp -d)"
  curl -fsSL -o "$TMP/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$VERSION/Sparkle-$VERSION.tar.xz"
  echo "$SHA256  $TMP/sparkle.tar.xz" | shasum -a 256 -c - >/dev/null
  mkdir "$TMP/out"; tar xf "$TMP/sparkle.tar.xz" -C "$TMP/out"
  mkdir -p .sparkle; mv "$TMP/out" ".sparkle/$VERSION"; rm -rf "$TMP"
fi

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$HELPER/Contents/MacOS"
cp Helper/Info.plist "$HELPER/Contents/Info.plist"
xcrun swiftc -O -swift-version 5 -target arm64-apple-macos15.0 Helper/main.swift -o "$HELPER/Contents/MacOS/GameModeHelper"
cp Info.plist "$APP/Contents/Info.plist"
rm -rf "$SPARKLE"; mkdir -p "$APP/Contents/Frameworks"
cp -R ".sparkle/$VERSION/Sparkle.framework" "$SPARKLE"
cp ".sparkle/$VERSION/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"
# Χρειάζονται μόνο σε εφαρμογές με sandbox ή για ανάπτυξη.
for part in XPCServices Headers PrivateHeaders Modules; do rm -rf "$SPARKLE/$part" "$SPARKLE/Versions/B/$part"; done
python3 localize.py "$APP/Contents/Resources"
xcrun swiftc -O -swift-version 5 -enable-bare-slash-regex -target arm64-apple-macos15.0 Sources/*.swift \
  -F ".sparkle/$VERSION" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$APP/Contents/MacOS/AirLatency"
# Το actool κρατάει ανοιχτή μια διεργασία που θυμάται τον φάκελο της πρώτης κλήσης· γι' αυτό πλήρεις διαδρομές από το «/».
ICON="$PWD/AppIcon.icon"; RESOURCES="${APP:A}/Contents/Resources"
ICONLOG="$(cd / && xcrun actool "$ICON" --compile "$RESOURCES" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 15.0 --output-partial-info-plist "$(mktemp)" --errors --warnings)" || { echo "$ICONLOG" >&2; exit 1; }
for part in "$SPARKLE/Versions/B/Autoupdate" "$SPARKLE/Versions/B/Updater.app" "$SPARKLE" "$HELPER"; do codesign --force --sign - "$part"; done
# Σταθερή ταυτότητα, ώστε το «Άνοιγμα κατά τη σύνδεση» να αντέχει σε νέα build.
codesign --force --sign - -r='designated => identifier "local.airlatency"' "$APP"
