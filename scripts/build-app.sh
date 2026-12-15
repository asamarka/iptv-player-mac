#!/bin/bash
# Builds "IPTV Player.app" into ./build. Needs macOS 14+ and Xcode or the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."

# Universal (Apple silicon + Intel) needs full Xcode; with only the Command Line Tools,
# build for this Mac's own chip:  UNIVERSAL=0 ./scripts/build-app.sh
if [ "${UNIVERSAL:-1}" = "1" ] && xcode-select -p | grep -q "Xcode.*\.app"; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
  echo "==> Building universal app (Apple silicon + Intel)…"
else
  ARCH_FLAGS=()
  echo "==> Building for this Mac's chip ($(uname -m))…"
fi
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

APP="build/IPTV Player.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/IPTVPlayer" "$APP/Contents/MacOS/IPTVPlayer"
cp Resources/Info.plist "$APP/Contents/Info.plist"

echo "==> Making the app icon…"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Resources/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Architectures: $(lipo -archs "$APP/Contents/MacOS/IPTVPlayer")"

echo "==> Signing (ad-hoc, for this Mac)…"
codesign --force --deep --sign - "$APP"

echo
echo "Done: $APP"
echo "Run it with:   open \"$APP\""
echo "Install it:    cp -R \"$APP\" /Applications/"
