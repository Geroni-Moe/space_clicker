#!/bin/sh
# Build a release "Void Armada.app" in dist/ (the binary, with its assets
# compiled in, and the app icon), ad-hoc signed only (no Apple Developer ID).
# Usage: scripts/bundle_macos.sh [--universal] [--dmg]
#   --universal  one binary for both Apple Silicon and Intel Macs (for releases)
#   --dmg        also pack it as dist/VoidArmada-macOS.dmg, a disk image with
#                the app beside an Applications link to drag it onto
set -eu
cd "$(dirname "$0")/.."
VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)
scripts/make_icns.sh
APP="dist/Void Armada.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
UNIVERSAL=0 DMG=0
for arg in "$@"; do
  case $arg in
    --universal) UNIVERSAL=1 ;;
    --dmg) DMG=1 ;;
    *) echo "unknown option $arg" >&2; exit 2 ;;
  esac
done
if [ "$UNIVERSAL" = 1 ]; then
  rustup target add aarch64-apple-darwin x86_64-apple-darwin
  cargo build --release --target aarch64-apple-darwin
  cargo build --release --target x86_64-apple-darwin
  lipo -create -output "$APP/Contents/MacOS/void_armada" \
    target/aarch64-apple-darwin/release/void_armada \
    target/x86_64-apple-darwin/release/void_armada
else
  cargo build --release
  cp target/release/void_armada "$APP/Contents/MacOS/void_armada"
fi
cp LICENSE "$APP/Contents/Resources/LICENSE"
cp assets/icon/VoidArmada.icns "$APP/Contents/Resources/VoidArmada.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Void Armada</string>
  <key>CFBundleDisplayName</key><string>Void Armada</string>
  <key>CFBundleIdentifier</key><string>dev.voidarmada.game</string>
  <key>CFBundleExecutable</key><string>void_armada</string>
  <key>CFBundleIconFile</key><string>VoidArmada</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
# seal the whole bundle; Apple Silicon refuses to run an unsigned binary
codesign --force --deep --sign - "$APP"
echo "built $APP"
if [ "$DMG" = 1 ]; then
  STAGE=dist/dmg
  rm -rf "$STAGE" dist/VoidArmada-macOS.dmg
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Void Armada" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov dist/VoidArmada-macOS.dmg
  rm -rf "$STAGE"
  echo "wrote dist/VoidArmada-macOS.dmg"
fi
