#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/VitaBoard.app"
VERSION="${VERSION:-1.0.1}"
ARCH="$(uname -m)"
VOL_NAME="VitaBoard"
DMG_NAME="VitaBoard-${VERSION}-${ARCH}.dmg"
FINAL_DMG="$BUILD_DIR/$DMG_NAME"
SHA_FILE="$FINAL_DMG.sha256"
STAGE_DIR="$BUILD_DIR/_dmg_stage"
RW_DMG="$BUILD_DIR/_VitaBoard_rw.dmg"

# Resolve signing identity (shared with build_app.sh)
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
export SIGN_IDENTITY

echo "==> Step 1/5: Building and signing VitaBoard.app..."
"$ROOT_DIR/scripts/build_app.sh"

echo "==> Step 2/5: Staging DMG contents and generating installer backdrop..."
rm -rf "$STAGE_DIR" "$RW_DMG" "$FINAL_DMG" "$SHA_FILE"
mkdir -p "$STAGE_DIR/.background"
cp -R "$APP_BUNDLE" "$STAGE_DIR/VitaBoard.app"
ln -s /Applications "$STAGE_DIR/Applications"

# Render crisp 2x Retina drag-to-Applications installer backdrop (660x420 logical / 1320x840 px)
BG_PNG="$STAGE_DIR/.background/background.png"
swift - "$BG_PNG" <<'SWIFT'
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments[1]
let scale: CGFloat = 2.0
let w: CGFloat = 660
let h: CGFloat = 420
let pxW = Int(w * scale)
let pxH = Int(h * scale)

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pxW,
    pixelsHigh: pxH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext
cg.scaleBy(x: scale, y: scale)
let cs = CGColorSpaceCreateDeviceRGB()

// 1. Deep sapphire-navy gradient matching the VitaBoard optical orb icon
let bgGrad = CGGradient(
    colorsSpace: cs,
    colors: [
        CGColor(colorSpace: cs, components: [0.03, 0.07, 0.16, 1.0])!,
        CGColor(colorSpace: cs, components: [0.05, 0.14, 0.30, 1.0])!,
        CGColor(colorSpace: cs, components: [0.06, 0.22, 0.42, 1.0])!
    ] as CFArray,
    locations: [0.0, 0.58, 1.0]
)!
cg.drawLinearGradient(bgGrad, start: CGPoint(x: w * 0.5, y: h), end: CGPoint(x: w * 0.5, y: 0), options: [])

// 2. Subtle luminous silk ribbon wave along bottom third
cg.saveGState()
let wave = CGMutablePath()
wave.move(to: CGPoint(x: -10, y: 86))
wave.addCurve(to: CGPoint(x: w + 10, y: 122), control1: CGPoint(x: w * 0.34, y: 158), control2: CGPoint(x: w * 0.68, y: 46))
wave.addLine(to: CGPoint(x: w + 10, y: -10))
wave.addLine(to: CGPoint(x: -10, y: -10))
wave.closeSubpath()
cg.addPath(wave)
cg.clip()
let waveGrad = CGGradient(
    colorsSpace: cs,
    colors: [
        CGColor(colorSpace: cs, components: [0.32, 0.84, 0.98, 0.26])!,
        CGColor(colorSpace: cs, components: [0.10, 0.48, 0.86, 0.04])!
    ] as CFArray,
    locations: [0.0, 1.0]
)!
cg.drawLinearGradient(waveGrad, start: CGPoint(x: w * 0.5, y: 150), end: CGPoint(x: w * 0.5, y: 0), options: [])
cg.restoreGState()

cg.saveGState()
let crest = CGMutablePath()
crest.move(to: CGPoint(x: -10, y: 86))
crest.addCurve(to: CGPoint(x: w + 10, y: 122), control1: CGPoint(x: w * 0.34, y: 158), control2: CGPoint(x: w * 0.68, y: 46))
cg.addPath(crest)
cg.setStrokeColor(CGColor(colorSpace: cs, components: [0.64, 0.94, 1.0, 0.38])!)
cg.setLineWidth(1.5)
cg.strokePath()
cg.restoreGState()

// 3. Clean glowing directional arrow between VitaBoard.app (x=185) and Applications (x=475) at y=224 (CG bottom-left)
let arrowY: CGFloat = 224
cg.saveGState()
cg.setStrokeColor(CGColor(colorSpace: cs, components: [0.76, 0.95, 1.0, 0.78])!)
cg.setLineWidth(3.0)
cg.setLineCap(.round)
cg.setLineJoin(.round)
cg.move(to: CGPoint(x: 286, y: arrowY))
cg.addLine(to: CGPoint(x: 372, y: arrowY))
cg.move(to: CGPoint(x: 356, y: arrowY + 14))
cg.addLine(to: CGPoint(x: 374, y: arrowY))
cg.addLine(to: CGPoint(x: 356, y: arrowY - 14))
cg.strokePath()
cg.restoreGState()

// 4. Clean bilingual drag-to-install hint near bottom
let para = NSMutableParagraphStyle()
para.alignment = .center

let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 13.5, weight: .medium),
    .foregroundColor: NSColor.white.withAlphaComponent(0.90),
    .paragraphStyle: para
]
NSAttributedString(string: "拖动 VitaBoard 到「应用程序」完成安装", attributes: titleAttrs)
    .draw(in: CGRect(x: 0, y: 50, width: w, height: 22))

let subAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 11.5, weight: .regular),
    .foregroundColor: NSColor.white.withAlphaComponent(0.62),
    .paragraphStyle: para
]
NSAttributedString(string: "Drag VitaBoard into Applications to install", attributes: subAttrs)
    .draw(in: CGRect(x: 0, y: 28, width: w, height: 18))

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: outPath))
SWIFT

echo "==> Step 3/5: Creating writable DMG and applying Finder layout..."
hdiutil create \
  -volname "$VOL_NAME" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDRW \
  -fs HFS+ \
  "$RW_DMG" >/dev/null

# Detach any leftover volume with the same name first
if [[ -d "/Volumes/$VOL_NAME" ]]; then
  hdiutil detach "/Volumes/$VOL_NAME" -force >/dev/null 2>&1 || true
fi

MOUNT_INFO="$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG")"
MOUNT_DEV="$(echo "$MOUNT_INFO" | awk '/^\/dev\// {print $1; exit}')"
MOUNT_DIR="/Volumes/$VOL_NAME"

# Set custom volume icon using VitaBoard's own AppIcon.icns
cp "$APP_BUNDLE/Contents/Resources/AppIcon.icns" "$MOUNT_DIR/.VolumeIcon.icns"
SetFile -c icnC "$MOUNT_DIR/.VolumeIcon.icns" 2>/dev/null || true
SetFile -a C "$MOUNT_DIR" 2>/dev/null || true

# Apply polished Finder window geometry, icon positions, and background via AppleScript (best-effort)
osascript <<APPLESCRIPT || true
tell application "Finder"
  tell disk "$VOL_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {260, 180, 920, 600}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 116
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.png"
    set position of item "VitaBoard.app" of container window to {185, 196}
    set position of item "Applications" of container window to {475, 196}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT

chmod -Rf go-w "$MOUNT_DIR" 2>/dev/null || true
sync
hdiutil detach "$MOUNT_DEV" -quiet || hdiutil detach "$MOUNT_DIR" -force

echo "==> Step 4/5: Compressing final UDZO DMG..."
hdiutil convert "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -o "$FINAL_DMG" >/dev/null

rm -rf "$STAGE_DIR" "$RW_DMG"

echo "==> Step 5/5: Signing & verifying $DMG_NAME..."
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$FINAL_DMG"
  codesign --verify --verbose=2 "$FINAL_DMG"
else
  echo "    (Skipping DMG signing because SIGN_IDENTITY is ad-hoc '-')"
fi

# Optional automatic Apple Notarization when Developer ID + NOTARY_PROFILE are configured
if [[ "$SIGN_IDENTITY" == Developer\ ID\ Application:* ]] && [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "==> Submitting $DMG_NAME to Apple Notary Service (profile: $NOTARY_PROFILE)..."
  xcrun notarytool submit "$FINAL_DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$FINAL_DMG"
  xcrun stapler validate "$FINAL_DMG"
fi

hdiutil verify "$FINAL_DMG" >/dev/null
shasum -a 256 "$FINAL_DMG" | tee "$SHA_FILE"

echo "==> DMG ready: $FINAL_DMG ($(du -h "$FINAL_DMG" | awk '{print $1}'))"
