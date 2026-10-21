#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
command -v python3 >/dev/null || { echo "Python 3 is required to validate package metadata." >&2; exit 69; }
CLEARCAPTURE_BUILD_CONFIGURATION=release ./script/build_and_run.sh --build
APP="$ROOT_DIR/dist/ClearCapture.app"
VERSION="$(python3 "$ROOT_DIR/script/package_metadata.py" version --plist "$APP/Contents/Info.plist")"
ZIP="$ROOT_DIR/dist/ClearCapture-$VERSION-macos.zip"
DMG="$ROOT_DIR/dist/ClearCapture-$VERSION.dmg"
if [[ -n "${CLEARCAPTURE_SIGNING_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$CLEARCAPTURE_SIGNING_IDENTITY" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"
ditto -c -k --keepParent "$APP" "$ZIP"
DMG_STAGE="$(mktemp -d "$ROOT_DIR/dist/dmg.XXXXXX")"
trap 'rm -rf "$DMG_STAGE"' EXIT
ditto "$APP" "$DMG_STAGE/ClearCapture.app"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname ClearCapture -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG"
if [[ -n "${CLEARCAPTURE_SIGNING_IDENTITY:-}" ]]; then
  codesign --timestamp --sign "$CLEARCAPTURE_SIGNING_IDENTITY" "$DMG"
fi
hdiutil verify "$DMG"
python3 "$ROOT_DIR/script/package_metadata.py" manifest --app "$APP" --dist "$ROOT_DIR/dist" --configuration release
echo "Created local packages in dist. Notarization, Gatekeeper and clean-install validation are separate release gates."
