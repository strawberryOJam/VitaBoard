#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/VitaBoard.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "==> Building VitaBoard (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/VitaBoard"
if [[ ! -x "$BIN_PATH" ]]; then
  echo "ERROR: Built executable not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/VitaBoard"
chmod +x "$MACOS_DIR/VitaBoard"

echo "==> Compiling Metal shaders..."
AIR_FILE="$BUILD_DIR/Shaders.air"
cp "$ROOT_DIR/Sources/VitaBoardCore/Rendering/Shaders.metal" "$RESOURCES_DIR/Shaders.metal"
if xcrun -sdk macosx metal -O2 -c "$ROOT_DIR/Sources/VitaBoardCore/Rendering/Shaders.metal" -o "$AIR_FILE" 2>/dev/null \
   && xcrun -sdk macosx metallib "$AIR_FILE" -o "$RESOURCES_DIR/default.metallib" 2>/dev/null; then
  rm -f "$AIR_FILE"
  echo "    Precompiled default.metallib included."
else
  rm -f "$AIR_FILE" "$RESOURCES_DIR/default.metallib"
  echo "    (Metal CLI toolchain not installed; bundled Shaders.metal for runtime GPU compilation.)"
fi

echo "==> Packaging VitaBoard AppIcon.icns..."
ICONSET="$BUILD_DIR/AppIcon.iconset"
SRC_ICON="$ROOT_DIR/Resources/AppIcon-1024.png"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"

if [[ ! -f "$SRC_ICON" ]]; then
  echo "ERROR: Master app icon not found at $SRC_ICON" >&2
  exit 1
fi

sips -z 16   16   "$SRC_ICON" --out "$ICONSET/icon_16x16.png"      >/dev/null
sips -z 32   32   "$SRC_ICON" --out "$ICONSET/icon_16x16@2x.png"   >/dev/null
sips -z 32   32   "$SRC_ICON" --out "$ICONSET/icon_32x32.png"      >/dev/null
sips -z 64   64   "$SRC_ICON" --out "$ICONSET/icon_32x32@2x.png"   >/dev/null
sips -z 128  128  "$SRC_ICON" --out "$ICONSET/icon_128x128.png"    >/dev/null
sips -z 256  256  "$SRC_ICON" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256  256  "$SRC_ICON" --out "$ICONSET/icon_256x256.png"    >/dev/null
sips -z 512  512  "$SRC_ICON" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512  512  "$SRC_ICON" --out "$ICONSET/icon_512x512.png"    >/dev/null
cp "$SRC_ICON" "$ICONSET/icon_512x512@2x.png"

iconutil -c icns "$ICONSET" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_Hans</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>zh_Hans</string>
        <string>en</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>VitaBoard</string>
    <key>CFBundleExecutable</key>
    <string>VitaBoard</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.vitaboard.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>VitaBoard</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION:-1.0.1}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION:-1.0.1}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$CONTENTS/PkgInfo"

# Resolve signing identity: explicit SIGN_IDENTITY > Developer ID Application > Apple Development > ad-hoc (-)
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  DEV_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F\" '/Developer ID Application:/ {print $2; exit}')"
  APPLE_DEV="$(security find-identity -v -p codesigning 2>/dev/null | awk -F\" '/Apple Development:/ {print $2; exit}')"
  if [[ -n "$DEV_ID" ]]; then
    SIGN_IDENTITY="$DEV_ID"
  elif [[ -n "$APPLE_DEV" ]]; then
    SIGN_IDENTITY="$APPLE_DEV"
  else
    SIGN_IDENTITY="-"
  fi
fi

if [[ "$SIGN_IDENTITY" == "-" ]]; then
  echo "==> Ad-hoc code signing VitaBoard.app..."
  codesign --force --deep --sign - "$APP_BUNDLE"
else
  echo "==> Code signing VitaBoard.app with: $SIGN_IDENTITY (Hardened Runtime + Timestamp)..."
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
fi

echo "==> Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Done! App bundle ready at: $APP_BUNDLE"
