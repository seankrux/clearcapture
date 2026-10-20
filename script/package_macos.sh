#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
./script/build_and_run.sh --build
APP="$ROOT_DIR/dist/ClearCapture.app"
if [[ -n "${CLEARCAPTURE_SIGNING_IDENTITY:-}" ]]; then
  codesign --force --options runtime --timestamp --sign "$CLEARCAPTURE_SIGNING_IDENTITY" "$APP"
fi
codesign --verify --strict --verbose=2 "$APP"
ditto -c -k --keepParent "$APP" "$ROOT_DIR/dist/ClearCapture-0.1.0-macos.zip"
DMG_STAGE="$(mktemp -d "$ROOT_DIR/dist/dmg.XXXXXX")"
trap 'rm -rf "$DMG_STAGE"' EXIT
ditto "$APP" "$DMG_STAGE/ClearCapture.app"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname ClearCapture -srcfolder "$DMG_STAGE" -ov -format UDZO "$ROOT_DIR/dist/ClearCapture-0.1.0.dmg"
if [[ -n "${CLEARCAPTURE_SIGNING_IDENTITY:-}" ]]; then
  codesign --timestamp --sign "$CLEARCAPTURE_SIGNING_IDENTITY" "$ROOT_DIR/dist/ClearCapture-0.1.0.dmg"
fi
echo "Created local packages in dist. Notarization, Gatekeeper and clean-install validation are separate release gates."
