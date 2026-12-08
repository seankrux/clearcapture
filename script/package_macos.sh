#!/usr/bin/env bash
# Builds an optimized universal ClearCapture.app and packages it as ZIP + DMG.
#
# Optional environment:
#   CLEARCAPTURE_SIGNING_IDENTITY  "Developer ID Application: …" identity in the keychain.
#                                  Without it the app is ad hoc signed (development only).
#   CLEARCAPTURE_NOTARY_PROFILE    notarytool keychain profile (xcrun notarytool store-credentials).
#                                  Requires a signing identity; notarizes and staples the app and DMG.
#   CLEARCAPTURE_UNIVERSAL         Defaults to 1. Set 0 to build only the host architecture.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
command -v python3 >/dev/null || { echo "Python 3 is required to validate package metadata." >&2; exit 69; }
IDENTITY="${CLEARCAPTURE_SIGNING_IDENTITY:-}"
NOTARY_PROFILE="${CLEARCAPTURE_NOTARY_PROFILE:-}"
if [[ -n "$NOTARY_PROFILE" && -z "$IDENTITY" ]]; then
  echo "CLEARCAPTURE_NOTARY_PROFILE requires CLEARCAPTURE_SIGNING_IDENTITY (Developer ID Application)." >&2
  exit 2
fi

CLEARCAPTURE_BUILD_CONFIGURATION=release CLEARCAPTURE_UNIVERSAL="${CLEARCAPTURE_UNIVERSAL:-1}" ./script/build_and_run.sh --build
APP="$ROOT_DIR/dist/ClearCapture.app"
VERSION="$(python3 "$ROOT_DIR/script/package_metadata.py" version --plist "$APP/Contents/Info.plist")"
ZIP="$ROOT_DIR/dist/ClearCapture-$VERSION-macos.zip"
DMG="$ROOT_DIR/dist/ClearCapture-$VERSION.dmg"
NOTARY_ZIP="$ROOT_DIR/dist/.ClearCapture-$VERSION-notarization.zip"
DMG_STAGE=""
trap 'if [[ -n "$DMG_STAGE" ]]; then rm -rf "$DMG_STAGE"; fi; rm -f "$NOTARY_ZIP"' EXIT
rm -f "$ZIP" "$DMG" "$NOTARY_ZIP" "$ROOT_DIR/dist/SHA256SUMS.txt" "$ROOT_DIR/dist/package-manifest.json"

if [[ -n "$IDENTITY" ]]; then
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"

if [[ -n "$NOTARY_PROFILE" ]]; then
  # Notarize the payload first so the distributable ZIP contains a stapled app.
  ditto -c -k --keepParent "$APP" "$NOTARY_ZIP"
  xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
  rm -f "$NOTARY_ZIP"
fi
ditto -c -k --keepParent "$APP" "$ZIP"

DMG_STAGE="$(mktemp -d "$ROOT_DIR/dist/dmg.XXXXXX")"
ditto "$APP" "$DMG_STAGE/ClearCapture.app"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname ClearCapture -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG"
if [[ -n "$IDENTITY" ]]; then
  codesign --timestamp --sign "$IDENTITY" "$DMG"
fi
if [[ -n "$NOTARY_PROFILE" ]]; then
  # The container is a separate distribution artifact, so notarize and staple it too.
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi
hdiutil verify "$DMG"
python3 "$ROOT_DIR/script/package_metadata.py" manifest --app "$APP" --dist "$ROOT_DIR/dist" --configuration release
lipo -info "$APP/Contents/MacOS/ClearCapture"
cat "$ROOT_DIR/dist/SHA256SUMS.txt"
if [[ -n "$NOTARY_PROFILE" ]]; then
  echo "Created notarized ClearCapture $VERSION packages in dist."
elif [[ -n "$IDENTITY" ]]; then
  echo "Created signed (not notarized) ClearCapture $VERSION packages in dist. Gatekeeper will warn until notarized."
else
  echo "Created ad hoc signed ClearCapture $VERSION development packages in dist. Not suitable for public distribution."
fi
