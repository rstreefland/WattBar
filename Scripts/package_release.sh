#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-1.0.1}"
ARCH="$(uname -m)"
APP_NAME="WattBar"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_STAGING="$DIST_DIR/dmg-staging"
DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-${ARCH}.dmg"
ZIP_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-${ARCH}.zip"
SUMS_PATH="$DIST_DIR/SHA256SUMS.txt"

if [ ! -d "$APP_BUNDLE" ]; then
    "$ROOT_DIR/Scripts/build_app.sh"
fi

echo "==> Creating ZIP archive: $ZIP_PATH"
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "==> Creating DMG installer: $DMG_PATH"
rm -rf "$DMG_STAGING" "$DMG_PATH"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "$APP_NAME $VERSION" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$DMG_STAGING"

echo "==> Computing SHA-256 checksums..."
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_PATH")" "$(basename "$ZIP_PATH")" > "$SUMS_PATH")

echo ""
echo "Release artifacts ready:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$SUMS_PATH"
cat "$SUMS_PATH"
