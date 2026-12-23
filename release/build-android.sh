#!/usr/bin/env bash
#
# Builds the Android client, signed with the upload key, into publish/out:
#   timesquirrel-<version>-android.apk   for the GitHub release. Sold via web purchase links, because Google Play
#                                        Billing only works for apps installed from Google Play.
#   timesquirrel-<version>-android.aab   for Google Play (release/google-play.sh), with Google Play Billing
#
# See https://docs.flutter.dev/deployment/android
#
# Requirements:
#   - client/android/key.properties with:
#         storeFile=<path to .jks: absolute, or relative to client/android/>
#         storePassword=...
#         keyAlias=...
#         keyPassword=...
#     Create a keystore (once, keep it safe — Play needs the same upload key forever) with:
#         keytool -genkey -v -keystore client/android/upload-keystore.jks \
#             -keyalg RSA -keysize 2048 -validity 10000 -alias upload
#   - client/secrets-prod.json (passed via --dart-define-from-file)
#   - Android Studio (its bundled JDK is used, AGP 9's release lint needs JDK 21+), or BUILD_JDK=<path to a JDK 21+>
#
# Usage: ./build-android.sh [--only apk|aab]

set -euo pipefail

# Ensure script executes from repository root, regardless of where it is called from
cd "$(dirname "$0")/.."
. release/common.sh

KEY_PROPERTIES="$CLIENT_DIR/android/key.properties"
SECRETS_FILE="secrets-prod.json"
APK_PATH="$CLIENT_DIR/build/app/outputs/flutter-apk/app-release.apk"
AAB_PATH="$CLIENT_DIR/build/app/outputs/bundle/release/app-release.aab"
BUILD_JDK="${BUILD_JDK:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"

BUILD_APK=true
BUILD_AAB=true
while [ $# -gt 0 ]; do
    case "$1" in
        --only)
            case "${2:-}" in
                apk) BUILD_AAB=false ;;
                aab) BUILD_APK=false ;;
                *) fail "--only takes apk or aab." ;;
            esac
            shift 2 ;;
        -h|--help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) fail "unknown argument: $1" ;;
    esac
done

require_tools flutter
[ -f "$KEY_PROPERTIES" ] || fail "$KEY_PROPERTIES not found. Without it the build would be signed with the debug key.
       See the header of this script for setup."
[ -f "$CLIENT_DIR/$SECRETS_FILE" ] || fail "$CLIENT_DIR/$SECRETS_FILE not found."
[ -x "$BUILD_JDK/bin/java" ] || fail "JDK not found at $BUILD_JDK. Install Android Studio or set BUILD_JDK."

read_version
capture_source_state
APK_OUTPUT="$(artifact_path android)"
AAB_OUTPUT="$(artifact_path android-bundle)"

# Flutter's jdk-dir setting is global, so the previous value is restored when the script exits (also on failure)
PREVIOUS_JDK="$(flutter config --list 2>/dev/null | sed -nE 's/^[[:space:]]*jdk-dir:[[:space:]]*(\/.*)$/\1/p' | head -n1)"
restore_jdk() {
    flutter config --jdk-dir="$PREVIOUS_JDK" >/dev/null
}
trap restore_jdk EXIT
flutter config --jdk-dir="$BUILD_JDK" >/dev/null

echo "=========================================="
echo "Building Android"
echo "Version  : $VERSION"
echo "Outputs  : $($BUILD_APK && echo "APK ")$($BUILD_AAB && echo "AAB")"
echo "=========================================="

cd "$CLIENT_DIR"

echo "--> Cleaning..."
flutter clean

echo "--> Fetching dependencies..."
flutter pub get

if $BUILD_APK; then
    echo "--> Building APK (web purchases)..."
    flutter build apk --release --dart-define-from-file="$SECRETS_FILE" --dart-define=PURCHASES=web
fi
if $BUILD_AAB; then
    echo "--> Building app bundle (Google Play Billing)..."
    flutter build appbundle --release --dart-define-from-file="$SECRETS_FILE"
fi

cd ..
mkdir -p "$OUTPUT_DIR"

if $BUILD_APK; then
    [ -f "$APK_PATH" ] || fail "build finished but $APK_PATH was not found."
    cp "$APK_PATH" "$APK_OUTPUT"
    write_build_info "$APK_OUTPUT"
fi
if $BUILD_AAB; then
    [ -f "$AAB_PATH" ] || fail "build finished but $AAB_PATH was not found."
    cp "$AAB_PATH" "$AAB_OUTPUT"
    write_build_info "$AAB_OUTPUT"
fi

echo "=========================================="
echo "Android builds ready:"
$BUILD_APK && echo "  $APK_OUTPUT"
$BUILD_AAB && echo "  $AAB_OUTPUT"
echo "=========================================="
