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

echo "==> Compiling Metal shaders to default.metallib..."
AIR_FILE="$BUILD_DIR/Shaders.air"
xcrun -sdk macosx metal -O2 -c "$ROOT_DIR/Sources/VitaBoardCore/Rendering/Shaders.metal" -o "$AIR_FILE"
xcrun -sdk macosx metallib "$AIR_FILE" -o "$RESOURCES_DIR/default.metallib"
rm -f "$AIR_FILE"
cp "$ROOT_DIR/Sources/VitaBoardCore/Rendering/Shaders.metal" "$RESOURCES_DIR/Shaders.metal"

echo "==> Generating VitaBoard glossy bubble AppIcon.icns..."
ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
swift - "$ICONSET" <<'SWIFT'
import AppKit
import CoreGraphics
import Foundation

let iconsetPath = CommandLine.arguments[1]
let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (filename, px) in sizes {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    let s = CGFloat(px)
    let cs = CGColorSpaceCreateDeviceRGB()

    // Outer Vita Blue glass orb
    let inset = s * 0.08
    let circleRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    cg.saveGState()
    cg.addEllipse(in: circleRect)
    cg.clip()

    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(colorSpace: cs, components: [0.02, 0.14, 0.44, 1.0])!,
            CGColor(colorSpace: cs, components: [0.08, 0.45, 0.84, 1.0])!,
            CGColor(colorSpace: cs, components: [0.44, 0.84, 0.98, 1.0])!,
            CGColor(colorSpace: cs, components: [0.10, 0.56, 0.88, 1.0])!
        ] as CFArray,
        locations: [0.0, 0.48, 0.72, 1.0]
    )!
    cg.drawLinearGradient(bgGrad, start: CGPoint(x: s/2, y: s), end: CGPoint(x: s/2, y: 0), options: [])

    // 7 honeycomb mini-bubbles inside
    let bubblePositions: [(CGFloat, CGFloat)] = [
        (0.38, 0.66), (0.62, 0.66),
        (0.28, 0.50), (0.50, 0.50), (0.72, 0.50),
        (0.38, 0.34), (0.62, 0.34)
    ]
    let dotR = s * 0.068
    for (bx, by) in bubblePositions {
        let r = CGRect(x: bx * s - dotR, y: by * s - dotR, width: dotR * 2, height: dotR * 2)
        cg.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.92])!)
        cg.fillEllipse(in: r)
    }

    // Upper glass dome specular crescent
    let specRect = CGRect(x: s * 0.18, y: s * 0.54, width: s * 0.64, height: s * 0.34)
    let specGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(colorSpace: cs, components: [1, 1, 1, 0.58])!,
            CGColor(colorSpace: cs, components: [1, 1, 1, 0.0])!
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    cg.saveGState()
    cg.addEllipse(in: specRect)
    cg.clip()
    cg.drawLinearGradient(specGrad, start: CGPoint(x: s/2, y: specRect.maxY), end: CGPoint(x: s/2, y: specRect.minY), options: [])
    cg.restoreGState()
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename))
}
SWIFT
iconutil -c icns "$ICONSET" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET"

cat > "$CONTENTS/Info.plist" <<'PLIST'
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
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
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

echo "==> Ad-hoc code signing VitaBoard.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Done! App bundle ready at: $APP_BUNDLE"
