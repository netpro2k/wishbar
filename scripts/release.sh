#!/usr/bin/env bash
# Builds a universal, Developer ID–signed, notarized and stapled Wishbar.app
# and zips it to dist/Wishbar-<version>.zip.
#
# Requires a notarytool keychain profile:
#   xcrun notarytool store-credentials <profile> --apple-id … --team-id … --password …
# then: NOTARY_PROFILE=<profile> scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile name}"
VERSION=$(cat VERSION)
APP=build/Wishbar.app
ZIP="dist/Wishbar-${VERSION}.zip"

scripts/build-app.sh --universal
codesign --verify --strict --verbose=2 "$APP"
SIGNING_INFO=$(codesign -dvv "$APP" 2>&1)
[[ "$SIGNING_INFO" == *"Authority=Developer ID Application"* ]] \
  || { echo "error: not signed with a Developer ID identity" >&2; exit 1; }

mkdir -p dist
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Submitting for notarization…"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"

# Re-zip so the stapled ticket ships inside.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
shasum -a 256 "$ZIP"
echo "Release ready: $ZIP"
