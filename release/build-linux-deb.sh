#!/usr/bin/env bash
#
# Builds the Flutter client for Linux and packages it as a .deb in publish/out.
#
# Flutter cannot cross-compile Linux desktop apps, so by default the build runs inside a
# Debian Docker container (release/linux-deb.Dockerfile) for the requested architecture.
# On a Debian/Ubuntu host with Flutter and the build dependencies installed, --native
# builds directly instead.
#
# Requirements:
#   - client/secrets-prod.json (passed via --dart-define-from-file)
#   - Docker (unless --native). Building for an architecture other than the Docker host's
#     runs emulated and is slow.
#
# Usage: ./build-linux-deb.sh [--arch amd64|arm64] [--native] [--skip-image]
#   --skip-image   use the existing build image instead of building it (the GitHub workflow builds it with a cache)
#
# Package layout:
#   /opt/timesquirrel/                  Flutter bundle (TimeSquirrel binary, lib/, data/)
#   /usr/bin/timesquirrel               symlink to the binary
#   /usr/share/applications/<APP_ID>.desktop
#   /usr/share/icons/hicolor/<size>/apps/<APP_ID>.png

set -euo pipefail

# Ensure script executes from repository root, regardless of where it is called from
cd "$(dirname "$0")/.."
REPO_ROOT="$(pwd)"
. release/common.sh

DEB_MAINTAINER="JodliDev <jodlidev@gmail.com>"
PACKAGE_NAME="timesquirrel"
DISPLAY_NAME="TimeSquirrel"
BINARY_NAME="TimeSquirrel"                       # BINARY_NAME in client/linux/CMakeLists.txt
APP_ID="at.jodlidev.timesquirrel.client"          # APPLICATION_ID in client/linux/CMakeLists.txt
MAINTAINER="${DEB_MAINTAINER:-JodliDev}"
HOMEPAGE="https://timesquirrel.app"
SUMMARY="Plan your time. Track what really happens."
DESCRIPTION="TimeSquirrel shows your daily plan and your reality side by side. Block out your week, record what you actually do, and see at a glance where your time went – and where it didn't."
INSTALL_DIR="/opt/$PACKAGE_NAME"

SECRETS_FILE="secrets-prod.json"
ICON_SOURCE="release/icon.png"
DOCKER_IMAGE="timesquirrel-linux-build"

ARCH=""
NATIVE=false
BUILD_IMAGE=true
while [ $# -gt 0 ]; do
    case "$1" in
        --arch) ARCH="${2:-}"; NATIVE=false; shift 2 ;;
        --native) NATIVE=true; shift ;;
        --skip-image) BUILD_IMAGE=false; shift ;;
        --output) OUTPUT_DIR="${2:-}"; shift 2 ;;   # used by the container run
        -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Error: unknown argument: $1" >&2; exit 1 ;;
    esac
done

if [ -z "$ARCH" ]; then
    if $NATIVE; then
        ARCH="$(dpkg --print-architecture)"
    else
        ARCH="amd64"
    fi
fi
case "$ARCH" in
    amd64) FLUTTER_ARCH="x64" ;;
    arm64) FLUTTER_ARCH="arm64" ;;
    *) echo "Error: unsupported architecture '$ARCH' (use amd64 or arm64)." >&2; exit 1 ;;
esac

if [ ! -f "$CLIENT_DIR/$SECRETS_FILE" ]; then
    echo "Error: $CLIENT_DIR/$SECRETS_FILE not found." >&2
    exit 1
fi

# pubspec "1.2.3+4" is a valid Debian version as is.
read_version
# In Docker, the commit is recorded here and passed into the container, which has no git
capture_source_state

# ---------------------------------------------------------------------------
# Docker mode: run this script with --native inside a Linux container
# ---------------------------------------------------------------------------
if ! $NATIVE; then
    if ! command -v docker >/dev/null 2>&1; then
        echo "Error: docker not found in PATH (or use --native on a Linux host)." >&2
        exit 1
    fi

    echo "=========================================="
    echo "Building .deb in Docker"
    echo "Version      : $VERSION"
    echo "Architecture : $ARCH"
    echo "=========================================="

    if $BUILD_IMAGE; then
        echo "--> Building build image ($DOCKER_IMAGE:$ARCH)..."
        docker build --platform "linux/$ARCH" -t "$DOCKER_IMAGE:$ARCH" \
            -f release/linux-deb.Dockerfile release
    fi

    mkdir -p "$OUTPUT_DIR"
    OUTPUT_ABS="$(cd "$OUTPUT_DIR" && pwd)"

    # The repository is mounted read-only and copied into the container, so the host's
    # client/build, .dart_tool and package_config are left untouched.
    # Pub packages are cached in a named volume to speed up later runs.
    docker run --rm --platform "linux/$ARCH" \
        -v "$REPO_ROOT:/src:ro" \
        -v "$OUTPUT_ABS:/out" \
        -v "$DOCKER_IMAGE-pub-cache-$ARCH:/root/.pub-cache" \
        -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
        -e DEB_MAINTAINER="$MAINTAINER" \
        -e BUILD_COMMIT="$BUILD_COMMIT" -e BUILD_DIRTY="$BUILD_DIRTY" -e BUILD_HOST="$(hostname)" \
        "$DOCKER_IMAGE:$ARCH" \
        bash -euc '
            mkdir -p /work
            tar -C /src \
                --exclude=./client/build \
                --exclude=./client/.dart_tool \
                --exclude=./client/linux/flutter/ephemeral \
                -cf - ./client ./release | tar -C /work -xf -
            /work/release/build-linux-deb.sh --arch "'"$ARCH"'" --native --output /out
            chown "$HOST_UID:$HOST_GID" /out/*.deb /out/*.deb.buildinfo
        '
    exit 0
fi

# ---------------------------------------------------------------------------
# Native mode: build the Flutter bundle and package it
# ---------------------------------------------------------------------------
for tool in flutter dpkg-deb dpkg-shlibdeps convert; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Error: $tool not found in PATH. See release/linux-deb.Dockerfile for the build dependencies." >&2
        exit 1
    fi
done

HOST_ARCH="$(dpkg --print-architecture)"
if [ "$HOST_ARCH" != "$ARCH" ]; then
    echo "Error: --native can only build for the host architecture ($HOST_ARCH), not $ARCH." >&2
    exit 1
fi

BUNDLE_DIR="$CLIENT_DIR/build/linux/$FLUTTER_ARCH/release/bundle"

echo "=========================================="
echo "Building Linux .deb"
echo "Version      : $VERSION"
echo "Architecture : $ARCH"
echo "=========================================="

cd "$CLIENT_DIR"

echo "--> Cleaning..."
flutter clean

echo "--> Fetching dependencies..."
flutter pub get

echo "--> Building Linux bundle..."
flutter build linux --release --dart-define-from-file="$SECRETS_FILE"

cd "$REPO_ROOT"

if [ ! -x "$BUNDLE_DIR/$BINARY_NAME" ]; then
    echo "Error: build finished but $BUNDLE_DIR/$BINARY_NAME was not found." >&2
    exit 1
fi

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
PKG_ROOT="$STAGING/$PACKAGE_NAME"

echo "--> Staging package..."
mkdir -p "$PKG_ROOT$INSTALL_DIR" "$PKG_ROOT/usr/bin" "$PKG_ROOT/usr/share/applications" "$PKG_ROOT/DEBIAN"
cp -a "$BUNDLE_DIR/." "$PKG_ROOT$INSTALL_DIR/"
ln -s "$INSTALL_DIR/$BINARY_NAME" "$PKG_ROOT/usr/bin/$PACKAGE_NAME"

for size in 16 32 48 64 128 256 512; do
    icon_dir="$PKG_ROOT/usr/share/icons/hicolor/${size}x${size}/apps"
    mkdir -p "$icon_dir"
    convert "$ICON_SOURCE" -resize "${size}x${size}" "$icon_dir/$APP_ID.png"
done

cat > "$PKG_ROOT/usr/share/applications/$APP_ID.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$DISPLAY_NAME
Comment=$SUMMARY
Exec=$PACKAGE_NAME
Icon=$APP_ID
Terminal=false
Categories=Office;Utility;
Keywords=time;tracking;planner;calendar;
StartupWMClass=$APP_ID
StartupNotify=true
EOF

# Work out shared library dependencies of the binary and plugin libraries. Libraries
# bundled in lib/ are resolved there and do not become package dependencies.
echo "--> Resolving dependencies..."
SHLIBDEPS_DIR="$STAGING/shlibdeps"
mkdir -p "$SHLIBDEPS_DIR/debian"
printf 'Source: %s\n\nPackage: %s\nArchitecture: any\n' "$PACKAGE_NAME" "$PACKAGE_NAME" > "$SHLIBDEPS_DIR/debian/control"
mapfile -t ELF_FILES < <(find "$PKG_ROOT$INSTALL_DIR" -type f \( -name '*.so*' -o -name "$BINARY_NAME" \) -exec sh -c 'file -b "$1" | grep -q ELF' _ {} \; -print)
DEPENDS="$(cd "$SHLIBDEPS_DIR" && dpkg-shlibdeps -O --ignore-missing-info \
    -l"$PKG_ROOT$INSTALL_DIR/lib" "${ELF_FILES[@]}" 2>/dev/null \
    | sed -n 's/^shlibs:Depends=//p')"
if [ -z "$DEPENDS" ]; then
    echo "Error: could not determine package dependencies." >&2
    exit 1
fi

INSTALLED_SIZE="$(du -sk --exclude=DEBIAN "$PKG_ROOT" | cut -f1)"

cat > "$PKG_ROOT/DEBIAN/control" <<EOF
Package: $PACKAGE_NAME
Version: $VERSION
Architecture: $ARCH
Maintainer: $MAINTAINER
Installed-Size: $INSTALLED_SIZE
Depends: $DEPENDS
Section: utils
Priority: optional
Homepage: $HOMEPAGE
Description: $SUMMARY
 $DESCRIPTION
EOF

# Refresh the icon cache and desktop database so the launcher picks up the app.
cat > "$PKG_ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q /usr/share/applications || true
fi
EOF
cp "$PKG_ROOT/DEBIAN/postinst" "$PKG_ROOT/DEBIAN/postrm"
chmod 0755 "$PKG_ROOT/DEBIAN/postinst" "$PKG_ROOT/DEBIAN/postrm"

mkdir -p "$OUTPUT_DIR"
OUTPUT_FILE="$OUTPUT_DIR/timesquirrel-$FILE_VERSION-linux-$ARCH.deb"   # amd64: artifact_path linux

echo "--> Building package..."
dpkg-deb --build --root-owner-group -Zxz "$PKG_ROOT" "$OUTPUT_FILE"
write_build_info "$OUTPUT_FILE"

echo "=========================================="
echo "Debian package ready:"
echo "  $OUTPUT_FILE"
echo "Depends: $DEPENDS"
echo "=========================================="
