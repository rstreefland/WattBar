#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="WattBar"
BUNDLE_ID="com.wattbar.app"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Building $APP_NAME (release)..."
cd "$ROOT_DIR"
# shellcheck disable=SC2086
swift build -c release ${SWIFT_BUILD_FLAGS:-} --product "$APP_NAME"
# shellcheck disable=SC2086
BIN_PATH="$(swift build -c release ${SWIFT_BUILD_FLAGS:-} --show-bin-path)/$APP_NAME"

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Generate native macOS .icns icon directly using CoreGraphics + ImageIO (no iconutil required)
ICON_SCRIPT="$DIST_DIR/gen_icon.swift"

cat > "$ICON_SCRIPT" <<'SWIFT'
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outputICNS = CommandLine.arguments[1]
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

let colorSpace = CGColorSpaceCreateDeviceRGB()
var chunks = Data()

for (ostype, px) in entries {
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: px * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    let size = CGFloat(px)
    let inset = size * 0.08
    let rect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = size * 0.22

    // Rounded squircle background gradient
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colors = [
        CGColor(red: 0.07, green: 0.13, blue: 0.21, alpha: 1.0),
        CGColor(red: 0.05, green: 0.27, blue: 0.20, alpha: 1.0)
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: size),
        end: CGPoint(x: size, y: 0),
        options: []
    )
    ctx.restoreGState()

    // Subtle emerald border ring
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(red: 0.35, green: 0.92, blue: 0.62, alpha: 0.38))
    ctx.setLineWidth(max(1.0, size * 0.02))
    ctx.strokePath()

    // Crisp lightning bolt polygon
    let bolt = CGMutablePath()
    let pts: [(CGFloat, CGFloat)] = [
        (0.55, 0.84),
        (0.26, 0.48),
        (0.49, 0.48),
        (0.44, 0.16),
        (0.74, 0.54),
        (0.51, 0.54)
    ]
    bolt.move(to: CGPoint(x: pts[0].0 * size, y: pts[0].1 * size))
    for p in pts.dropFirst() {
        bolt.addLine(to: CGPoint(x: p.0 * size, y: p.1 * size))
    }
    bolt.closeSubpath()

    ctx.addPath(bolt)
    ctx.setFillColor(CGColor(red: 0.30, green: 0.94, blue: 0.58, alpha: 1.0))
    ctx.fillPath()

    guard let image = ctx.makeImage() else {
        fatalError("Failed to make CGImage")
    }

    let pngData = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(pngData, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create image destination")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to encode PNG")
    }

    let payload = pngData as Data
    chunks.append(ostype.data(using: .ascii)!)
    var chunkLength = UInt32(8 + payload.count).bigEndian
    chunks.append(Data(bytes: &chunkLength, count: 4))
    chunks.append(payload)
}

var icns = Data("icns".utf8)
var totalLength = UInt32(8 + chunks.count).bigEndian
icns.append(Data(bytes: &totalLength, count: 4))
icns.append(chunks)

try icns.write(to: URL(fileURLWithPath: outputICNS))
SWIFT

swift "$ICON_SCRIPT" "$RESOURCES_DIR/AppIcon.icns"
rm -f "$ICON_SCRIPT"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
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
</dict>
</plist>
EOF

echo "==> Ad-hoc signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo ""
echo "Built: $APP_BUNDLE"
echo "Run:   open \"$APP_BUNDLE\""
echo "Install to Applications: cp -R \"$APP_BUNDLE\" /Applications/"
