#!/bin/bash
# Builds PixelMe and wraps it in a runnable, ad-hoc-signed .app bundle.
#
#   scripts/bundle-app.sh            # debug  -> build/PixelMe.app
#   scripts/bundle-app.sh release    # release
#
# Dev-only stand-in for the XcodeGen/Xcode app target planned in
# replica/architecture.md (signing, notarisation, Sparkle come with it).
# Ad-hoc signing means macOS treats every rebuild as a new app, so the Screen
# Recording permission has to be granted again after each rebuild. Signing with
# a stable certificate (an Apple Development identity) fixes that.
set -euo pipefail

CONFIG="${1:-debug}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c "$CONFIG" --product PixelMe
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="$ROOT/build/PixelMe.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/PixelMe" "$APP/Contents/MacOS/PixelMe"
# SwiftPM resource bundles (KeyboardShortcuts localisations).
find "$BIN_DIR" -maxdepth 1 -name '*.bundle' -exec cp -R {} "$APP/Contents/Resources/" \;

VERSION="0.1.0"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>app.pixelme.PixelMe</string>
  <key>CFBundleName</key><string>PixelMe</string>
  <key>CFBundleDisplayName</key><string>PixelMe</string>
  <key>CFBundleExecutable</key><string>PixelMe</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© PixelMe</string>
</dict>
</plist>
PLIST

xattr -cr "$APP"   # copied bundles carry extended attributes codesign rejects
# Prefer a real certificate: macOS then keeps Screen Recording across rebuilds.
# Ad-hoc ("-") ties the permission to this exact binary, so every rebuild loses it.
IDENTITY="${PIXELME_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/{print $2; exit}')}"
if [ -n "$IDENTITY" ]; then
  codesign --force --sign "$IDENTITY" --identifier app.pixelme.PixelMe "$APP"
else
  echo "warning: no signing certificate; signing ad-hoc (Screen Recording must be granted again after each rebuild)" >&2
  codesign --force --sign - --identifier app.pixelme.PixelMe "$APP"
fi
echo "Built $APP ($CONFIG, build $BUILD)"
