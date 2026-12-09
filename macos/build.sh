#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Memory Pulse.app"
CONTENTS="$APP/Contents"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources" "$BUILD/architectures"
cp "$ROOT/Info.plist" "$CONTENTS/Info.plist"

for ARCH in arm64 x86_64; do
  swiftc \
    -swift-version 5 \
    -O \
    -target "$ARCH-apple-macos13.0" \
    -module-name MemoryPulse \
    -framework AppKit \
    -framework SwiftUI \
    -framework ServiceManagement \
    -framework UserNotifications \
    -o "$BUILD/architectures/MemoryPulse-$ARCH" \
    "$ROOT"/Sources/*.swift
done

lipo -create \
  "$BUILD/architectures/MemoryPulse-arm64" \
  "$BUILD/architectures/MemoryPulse-x86_64" \
  -output "$CONTENTS/MacOS/Memory Pulse"
rm -rf "$BUILD/architectures"

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
fi

codesign --force --options runtime --sign - "$APP" >/dev/null
codesign --verify --deep --strict "$APP"
plutil -lint "$CONTENTS/Info.plist" >/dev/null
lipo -info "$CONTENTS/MacOS/Memory Pulse"

echo "Built $APP"
if [ "${1:-}" = "--open" ]; then
  open "$APP"
fi
