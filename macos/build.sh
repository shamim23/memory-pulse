#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/build/Memory Pulse.app"
ARCH="$(uname -m)"
CONTENTS="$APP/Contents"

mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$ROOT/Info.plist" "$CONTENTS/Info.plist"

swiftc \
  -swift-version 5 \
  -O \
  -target "$ARCH-apple-macos13.0" \
  -module-name MemoryPulse \
  -framework AppKit \
  -framework SwiftUI \
  -framework ServiceManagement \
  -o "$CONTENTS/MacOS/Memory Pulse" \
  "$ROOT"/Sources/*.swift

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
fi

codesign --force --sign - "$APP" >/dev/null
codesign --verify "$APP"
plutil -lint "$CONTENTS/Info.plist" >/dev/null

echo "Built $APP"
if [ "${1:-}" = "--open" ]; then
  open "$APP"
fi
