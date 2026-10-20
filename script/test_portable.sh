#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"
if command -v swift >/dev/null 2>&1; then
  swift test
else
  BUILD_DIR="${CLEARCAPTURE_BUILD_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/clearcapture-build}"
  mkdir -p "$BUILD_DIR"
  # Docker cannot traverse some user FUSE mounts. Stage only source/test inputs
  # on the local filesystem, rather than mounting the research/archive workspace.
  SOURCE_DIR="$(mktemp -d "$BUILD_DIR/source.XXXXXX")"
  trap 'rm -rf "$SOURCE_DIR"' EXIT
  cp "$ROOT_DIR/Package.swift" "$SOURCE_DIR/Package.swift"
  cp -R "$ROOT_DIR/Sources" "$ROOT_DIR/Tests" "$SOURCE_DIR/"
  docker run --rm --network none --user "$(id -u):$(id -g)" \
    --env XDG_CACHE_HOME=/build/cache --env SWIFTPM_MODULECACHE_OVERRIDE=/build/module-cache \
    --tmpfs /tmp:rw,exec,mode=1777,size=256m \
    -v "$SOURCE_DIR:/project:ro" -v "$BUILD_DIR:/build" -w /project \
    swift@sha256:a159706c0c52c1025998a87bc2ab3ceba71416a00110b31cc2ab08d9184341c9 \
    bash -c 'set -e
swift test --scratch-path /build/artifacts --cache-path /build/cache --config-path /build/config --security-path /build/security
swiftc -frontend -parse Sources/ClearCapture/*/*.swift Tests/ClearCaptureMacTests/*.swift'
fi
