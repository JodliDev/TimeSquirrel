# Shared helpers of the publish scripts. Source it after changing to the repository root:
#   cd "$(dirname "$0")/.." && . release/common.sh
#
# Has to work with the bash 3.2 of macOS (no associative arrays, no mapfile).
#
# Build info: every build script writes <file>.buildinfo next to its output, with the version, the commit it was
# built from, whether client/ had uncommitted changes and the checksum. publish-github.sh uses it to make sure that
# all files of a release (built on different computers and synced via Seafile) belong to the same code and are
# fully synced.

APP_ID="at.jodlidev.timesquirrel.client"
GITHUB_REPO="JodliDev/TimeSquirrel"
REPO_URL="https://github.com/$GITHUB_REPO"
RELEASE_BRANCH="main"

CLIENT_DIR="client"
PUBSPEC="$CLIENT_DIR/pubspec.yaml"
OUTPUT_DIR="publish/out"
CHANGELOG_DIR="publish/changelogs"
LISTING_DIR="fastlane/metadata/android/en-US"   # committed: F-Droid reads it from the tagged source

# Files of a GitHub release, in the order they are listed. The Android App Bundle is only for Google Play.
#RELEASE_PLATFORMS="android ios macos windows linux"
RELEASE_PLATFORMS="android macos windows linux"

fail() {
    echo "Error: $*" >&2
    exit 1
}

require_tools() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null 2>&1 || fail "$tool not found in PATH."
    done
}

# Sets VERSION (1.2.3+4), VERSION_NAME (1.2.3), VERSION_CODE (4), FILE_VERSION (1.2.3_4, for file names) and
# RELEASE_TAG (v1.2.3)
read_version() {
    VERSION="$(grep -m1 -E '^version:' "$PUBSPEC" | sed -E 's/^version:[[:space:]]*//; s/[[:space:]]*$//')"
    if [[ ! "$VERSION" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]]; then
        fail "version '$VERSION' in $PUBSPEC is not in the form x.y.z+versionCode."
    fi
    VERSION_NAME="${BASH_REMATCH[1]}"
    VERSION_CODE="${BASH_REMATCH[2]}"
    FILE_VERSION="${VERSION//+/_}"
    RELEASE_TAG="v$VERSION_NAME"
}

# Output file of a platform (android, android-bundle, ios, macos, windows, linux). Needs read_version.
artifact_path() {
    case "$1" in
        android)        echo "$OUTPUT_DIR/timesquirrel-$FILE_VERSION-android.apk" ;;
        android-bundle) echo "$OUTPUT_DIR/timesquirrel-$FILE_VERSION-android.aab" ;;
        ios)            echo "$OUTPUT_DIR/timesquirrel-$FILE_VERSION-ios.ipa" ;;
        macos)          echo "$OUTPUT_DIR/timesquirrel-$FILE_VERSION-macos.dmg" ;;
        windows)        echo "$OUTPUT_DIR/timesquirrel-$FILE_VERSION-windows-x64-setup.exe" ;;
        linux)          echo "$OUTPUT_DIR/timesquirrel-$FILE_VERSION-linux-amd64.deb" ;;
        *) fail "unknown platform '$1'." ;;
    esac
}

# Script that builds a platform and on which system it runs
build_command() {
    case "$1" in
        android|android-bundle) echo "release/build-android.sh (macOS)" ;;
        ios)     echo "publish/build-ios-ipa.sh (macOS)" ;;
        macos)   echo "release/build-macos-dmg.sh (macOS)" ;;
        windows) echo "powershell -ExecutionPolicy Bypass -File release\\build-windows-exe.ps1 (Windows)" ;;
        linux)   echo "release/build-linux-deb.sh (Linux amd64, or --arch amd64 for Docker)" ;;
    esac
}

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

# Uncommitted changes in client/ (the only folder the app is built from), without macOS clutter
client_changes() {
    git status --porcelain --untracked-files=all -- "$CLIENT_DIR" | grep -v '\.DS_Store$' || true
}

# Records which source a build is made from. Call it before building (builds can change files like Podfile.lock).
# BUILD_COMMIT and BUILD_DIRTY can be preset, e.g. by the Docker build of build-linux-deb.sh, where git is missing.
capture_source_state() {
    if [ -z "${BUILD_COMMIT:-}" ]; then
        command -v git >/dev/null 2>&1 || fail "git not found in PATH (needed to record the commit of the build)."
        BUILD_COMMIT="$(git rev-parse HEAD)"
        if [ -n "$(client_changes)" ]; then BUILD_DIRTY=true; else BUILD_DIRTY=false; fi
    fi
    BUILD_DIRTY="${BUILD_DIRTY:-false}"
    if [ "$BUILD_DIRTY" = true ]; then
        echo "Warning: $CLIENT_DIR/ has uncommitted changes. This build cannot be part of a release." >&2
    fi
}

# Writes <file>.buildinfo. Needs read_version and capture_source_state.
write_build_info() {
    local file="$1"
    cat > "$file.buildinfo" <<EOF
file=$(basename "$file")
version=$VERSION
commit=$BUILD_COMMIT
dirty=$BUILD_DIRTY
sha256=$(sha256_of "$file")
built=$(date -u +%Y-%m-%dT%H:%M:%SZ)
host=${BUILD_HOST:-$(hostname)}
EOF
}

build_info_value() { # file, key
    sed -n "s/^$2=//p" "$1.buildinfo" | head -n1
}

# Checks that a build output exists, belongs to this version, was built from committed code that is identical in
# client/ to <commit> and is fully synced. Prints the problem and returns 1 otherwise.
check_build() { # file, commit
    local file="$1" commit="$2" built_from
    if [ ! -f "$file" ]; then
        echo "missing"
        return 1
    fi
    if [ ! -f "$file.buildinfo" ]; then
        echo "no $(basename "$file").buildinfo (not synced yet, or built with an old script)"
        return 1
    fi
    if [ "$(build_info_value "$file" version)" != "$VERSION" ]; then
        echo "built for version $(build_info_value "$file" version)"
        return 1
    fi
    if [ "$(build_info_value "$file" sha256)" != "$(sha256_of "$file")" ]; then
        echo "checksum does not match its .buildinfo (still syncing?)"
        return 1
    fi
    if [ "$(build_info_value "$file" dirty)" != false ]; then
        echo "built with uncommitted changes in $CLIENT_DIR/ on $(build_info_value "$file" host)"
        return 1
    fi
    built_from="$(build_info_value "$file" commit)"
    if ! git cat-file -e "$built_from^{commit}" 2>/dev/null; then
        echo "built from commit ${built_from:0:9}, which is unknown here (not pushed/pulled?)"
        return 1
    fi
    if ! git merge-base --is-ancestor "$built_from" "$commit"; then
        echo "built from commit ${built_from:0:9}, which is not part of ${commit:0:9}"
        return 1
    fi
    if ! git diff --quiet "$built_from" "$commit" -- "$CLIENT_DIR"; then
        echo "built from commit ${built_from:0:9}, but $CLIENT_DIR/ changed since"
        return 1
    fi
    return 0
}

# Prints the length of a text file without surrounding whitespace, in characters
text_length() {
    python3 -I -c 'import sys; print(len(open(sys.argv[1], encoding="utf-8").read().strip()))' "$1"
}

check_text() { # file, max length
    [ -s "$1" ] || fail "$1 is missing or empty."
    local length
    length="$(text_length "$1")"
    [ "$length" -le "$2" ] || fail "$1 has $length characters, at most $2 are allowed."
}
