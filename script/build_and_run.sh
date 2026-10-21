#!/usr/bin/env bash
set -euo pipefail
MODE="${1:-run}"
case "$MODE" in
  run|--build|--debug|--logs|--telemetry|--verify) ;;
  *) echo "Usage: $0 [run|--build|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
if [[ "$(uname -s)" != Darwin ]]; then
  echo "ClearCapture requires macOS 14+ and Xcode command-line tools. This host cannot build or launch AppKit/SwiftUI. Run script/test_portable.sh for portable core checks." >&2
  exit 69
fi
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
command -v swift >/dev/null || { echo "Install the Xcode command-line tools with xcode-select --install." >&2; exit 69; }

# CLEARCAPTURE_CONFIGURATION=release builds an optimized binary;
# CLEARCAPTURE_UNIVERSAL=1 builds arm64 + x86_64 (requires full Xcode).
CONFIGURATION="${CLEARCAPTURE_CONFIGURATION:-debug}"
case "$CONFIGURATION" in debug|release) ;; *) echo "CLEARCAPTURE_CONFIGURATION must be debug or release" >&2; exit 2 ;; esac
BUILD_FLAGS=(-c "$CONFIGURATION")
if [[ "${CLEARCAPTURE_UNIVERSAL:-0}" == 1 ]]; then BUILD_FLAGS+=(--arch arm64 --arch x86_64); fi

APP_NAME="ClearCapture"
BUNDLE_ID="com.seankrux.ClearCapture"
APP_BUNDLE="$ROOT_DIR/dist/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_BINARY="$APP_CONTENTS/MacOS/$APP_NAME"
if [[ "$MODE" != --build ]]; then
  pkill -u "$(id -u)" -x "$APP_NAME" >/dev/null 2>&1 || true
fi
swift build "${BUILD_FLAGS[@]}" --product "$APP_NAME"
BUILD_BINARY="$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)/$APP_NAME"

# Stage a fresh bundle so files from earlier builds never leak into a package.
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_CONTENTS/MacOS" "$APP_CONTENTS/Resources"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_CONTENTS/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_CONTENTS/Resources/AppIcon.icns"
printf 'APPL????' > "$APP_CONTENTS/PkgInfo"
/usr/bin/plutil -lint "$APP_CONTENTS/Info.plist"
/usr/bin/codesign --force --sign - --identifier "$BUNDLE_ID" "$APP_BUNDLE"
/usr/bin/codesign --verify --strict "$APP_BUNDLE"

open_app() { /usr/bin/open -n "$APP_BUNDLE"; }
case "$MODE" in
  --build) echo "$APP_BUNDLE" ;;
  run) open_app ;;
  --debug) /usr/bin/lldb -- "$APP_BINARY" ;;
  --logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify)
    open_app
    sleep 1
    pgrep -u "$(id -u)" -x "$APP_NAME" >/dev/null
    echo "ClearCapture process is running; validate capture and saved output separately."
    ;;
esac

# Made with 💛 by Sean Digital — www.seanguillermo.com
