#!/usr/bin/env bash
# Builds build/Wishbar.app (release config).
#   --universal   build arm64 + x86_64
#   --install     copy to ~/Applications and launch
# Signs with $SIGN_IDENTITY, else the first "Developer ID Application" identity in your
# keychain, else ad-hoc. (A stable identity keeps Keychain access working across rebuilds.)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION)
UNIVERSAL=0; INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

ARCH_FLAGS=()
[[ $UNIVERSAL == 1 ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/Wishbar"

APP=build/Wishbar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Sounds"
cp "$BIN" "$APP/Contents/MacOS/Wishbar"
cp Resources/Sounds/*.wav "$APP/Contents/Resources/Sounds/"
cp Resources/AppIcon.icns Resources/drone.png "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Wishbar</string>
  <key>CFBundleDisplayName</key><string>Wishbar</string>
  <key>CFBundleIdentifier</key><string>com.sol3games.Wishbar</string>
  <key>CFBundleExecutable</key><string>Wishbar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 SOL3 Games. MIT License.</string>
</dict></plist>
PLIST

IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)}"
if [[ -n "$IDENTITY" ]]; then
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
  echo "Signed with: $IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "Signed ad-hoc (no Developer ID identity found)"
fi
echo "Built $APP ($VERSION)"

if [[ $INSTALL == 1 ]]; then
  pkill -x Wishbar 2>/dev/null || true
  for _ in {1..50}; do pgrep -x Wishbar >/dev/null || break; sleep 0.1; done
  mkdir -p ~/Applications
  rm -rf ~/Applications/Wishbar.app
  cp -R "$APP" ~/Applications/
  open -n ~/Applications/Wishbar.app
  echo "Installed to ~/Applications/Wishbar.app"
fi
