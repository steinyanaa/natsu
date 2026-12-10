#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: package-dmg.sh must be run on macOS." >&2
  exit 1
fi

for tool in xcodegen xcodebuild codesign hdiutil; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "Error: required tool '$tool' is not installed or not in PATH." >&2
    exit 1
  fi
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$MACOS_DIR/.." && pwd)"

VERSION="${APP_VERSION:-}"
if [[ -z "$VERSION" && -f "$REPO_ROOT/package.json" ]]; then
  VERSION="$(node -p "require('$REPO_ROOT/package.json').version" 2>/dev/null || true)"
fi
VERSION="${VERSION:-1.7.1}"

SIGNING_IDENTITY="${SIGNING_IDENTITY:--}"
BUILD_DIR="$MACOS_DIR/build"
ARCHIVE_PATH="$BUILD_DIR/Natsu.xcarchive"
STAGING_DIR="$BUILD_DIR/dmg-staging"
RELEASE_DIR="$REPO_ROOT/release"
DMG_PATH="$RELEASE_DIR/Natsu-${VERSION}-macos.dmg"
ENTITLEMENTS_PATH="$MACOS_DIR/NatsuApp/Natsu.entitlements"

mkdir -p "$BUILD_DIR" "$RELEASE_DIR"
rm -rf "$ARCHIVE_PATH" "$STAGING_DIR" "$DMG_PATH"

echo "==> Generating Xcode project via XcodeGen..."
(cd "$MACOS_DIR" && xcodegen generate)

echo "==> Archiving Natsu.app (version ${VERSION})..."
xcodebuild archive \
  -project "$MACOS_DIR/Natsu.xcodeproj" \
  -scheme "Natsu" \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  MARKETING_VERSION="$VERSION" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

APP_PATH="$ARCHIVE_PATH/Products/Applications/Natsu.app"
if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: archived app bundle not found at $APP_PATH" >&2
  exit 1
fi

echo "==> Signing Natsu.app with identity: $SIGNING_IDENTITY"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
  codesign \
    --force \
    --deep \
    --sign "-" \
    --entitlements "$ENTITLEMENTS_PATH" \
    "$APP_PATH"
else
  codesign \
    --force \
    --deep \
    --options runtime \
    --timestamp \
    --sign "$SIGNING_IDENTITY" \
    --entitlements "$ENTITLEMENTS_PATH" \
    "$APP_PATH"
fi

codesign --verify --deep --strict --verbose=2 "$APP_PATH"

echo "==> Staging DMG contents..."
mkdir -p "$STAGING_DIR"
cp -R "$APP_PATH" "$STAGING_DIR/Natsu.app"
ln -s /Applications "$STAGING_DIR/Applications"

echo "==> Creating compressed DMG at $DMG_PATH..."
hdiutil create \
  -volname "Natsu" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGING_DIR"
echo "==> Done: $DMG_PATH"
