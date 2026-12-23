#!/usr/bin/env bash
#
# Builds the Flutter client for macOS (universal: Apple Silicon + Intel) and packages it as a
# .dmg in publish/out. The disk image holds TimeSquirrel.app and a link to /Applications, so
# users install by dragging the app across.
#
# Requirements:
#   - macOS with Xcode and CocoaPods (check with: flutter doctor)
#   - client/secrets-prod.json (passed via --dart-define-from-file)
#
# Signing and notarization (optional, but without them Gatekeeper blocks the app on other
# Macs and users have to allow it in System Settings > Privacy & Security):
#   CODESIGN_IDENTITY  a "Developer ID Application: ..." certificate in your keychain
#                      (list them with: security find-identity -v -p codesigning)
#   NOTARY_PROFILE     a notarytool keychain profile, created once with:
#                          xcrun notarytool store-credentials <profile> \
#                              --apple-id <apple id> --team-id <team id> --password <app-specific password>
#                      Requires CODESIGN_IDENTITY.
#
# Usage: [CODESIGN_IDENTITY="Developer ID Application: ..."] [NOTARY_PROFILE=...] ./build-macos-dmg.sh

set -euo pipefail

# Ensure script executes from repository root, regardless of where it is called from
cd "$(dirname "$0")/.."
REPO_ROOT="$(pwd)"
. release/common.sh

APP_NAME="TimeSquirrel"                # PRODUCT_NAME in client/macos/Runner/Configs/AppInfo.xcconfig
SECRETS_FILE="secrets-prod.json"
ENTITLEMENTS="$CLIENT_DIR/macos/Runner/Release.entitlements"
APP_PATH="$CLIENT_DIR/build/macos/Build/Products/Release/$APP_NAME.app"

CODESIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

if [ "$(uname)" != "Darwin" ]; then
    echo "Error: macOS apps can only be built on macOS." >&2
    exit 1
fi
if ! command -v flutter >/dev/null 2>&1; then
    echo "Error: flutter not found in PATH." >&2
    exit 1
fi
if [ ! -f "$CLIENT_DIR/$SECRETS_FILE" ]; then
    echo "Error: $CLIENT_DIR/$SECRETS_FILE not found." >&2
    exit 1
fi
if [ -n "$NOTARY_PROFILE" ] && [ -z "$CODESIGN_IDENTITY" ]; then
    echo "Error: NOTARY_PROFILE needs CODESIGN_IDENTITY (Apple only notarizes Developer ID signed apps)." >&2
    exit 1
fi

read_version
capture_source_state
OUTPUT_FILE="$(artifact_path macos)"

echo "=========================================="
echo "Building macOS disk image"
echo "Version  : $VERSION"
echo "Signing  : ${CODESIGN_IDENTITY:-ad-hoc (not distributable without Gatekeeper warning)}"
echo "Notarize : ${NOTARY_PROFILE:-no}"
echo "=========================================="

cd "$CLIENT_DIR"

echo "--> Cleaning..."
flutter clean

echo "--> Fetching dependencies..."
flutter pub get

echo "--> Building macOS app..."
# Outside the Mac App Store, StoreKit cannot sell anything, so purchases are made via web purchase links
flutter build macos --release --dart-define-from-file="$SECRETS_FILE" --dart-define=PURCHASES=web

cd "$REPO_ROOT"

if [ ! -d "$APP_PATH" ]; then
    echo "Error: build finished but $APP_PATH was not found." >&2
    exit 1
fi

if [ -n "$CODESIGN_IDENTITY" ]; then
    # Notarization needs the hardened runtime and a secure timestamp on every binary.
    # Nested code is signed first, inside out, then the app itself with its entitlements.
    echo "--> Signing with: $CODESIGN_IDENTITY"
    while IFS= read -r -d '' item; do
        codesign --force --timestamp --options runtime --sign "$CODESIGN_IDENTITY" "$item"
    done < <(find "$APP_PATH/Contents/Frameworks" -depth \( -name '*.framework' -o -name '*.dylib' \) -print0)
    codesign --force --timestamp --options runtime \
        --entitlements "$ENTITLEMENTS" --sign "$CODESIGN_IDENTITY" "$APP_PATH"
    codesign --verify --deep --strict "$APP_PATH"
fi

echo "--> Creating disk image..."
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
ditto "$APP_PATH" "$STAGING/$APP_NAME.app"
ln -s /Applications "$STAGING/Applications"

mkdir -p "$OUTPUT_DIR"
rm -f "$OUTPUT_FILE"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$OUTPUT_FILE"

if [ -n "$CODESIGN_IDENTITY" ]; then
    codesign --force --timestamp --sign "$CODESIGN_IDENTITY" "$OUTPUT_FILE"
fi

if [ -n "$NOTARY_PROFILE" ]; then
    echo "--> Notarizing (this can take a few minutes)..."
    xcrun notarytool submit "$OUTPUT_FILE" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$OUTPUT_FILE"
    spctl --assess --type open --context context:primary-signature -v "$OUTPUT_FILE"
fi

write_build_info "$OUTPUT_FILE"

echo "=========================================="
echo "Disk image ready:"
echo "  $OUTPUT_FILE"
if [ -z "$NOTARY_PROFILE" ]; then
    echo "Note: not notarized. On other Macs, Gatekeeper blocks the app until it is allowed in"
    echo "      System Settings > Privacy & Security."
fi
echo "=========================================="
