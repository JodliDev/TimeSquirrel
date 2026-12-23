#!/usr/bin/env bash
#
# Publishes the client version in client/pubspec.yaml to Google Play.
#
# Uploads publish/out/timesquirrel-<version>-android.aab (from release/build-android.sh) and releases it on a track.
# Running it again with another track moves the same build there without uploading it again, e.g. from closed
# testing to production. Running it with a higher --rollout widens a staged rollout.
#
# Release notes: fastlane/metadata/android/en-US/changelogs/<versionCode>.txt (from the release tag).
# With --listing, the store listing is replaced too:
#   text      fastlane/metadata/android/en-US/{title,short_description,full_description}.txt
#   graphics  assets/android/icon-512.png, feature-graphic.png, screenshots/{phone,tablet-7,tablet-10}/*.png
#
# Requirements:
#   - python3 and openssl
#   - the JSON key of a service account with release rights in the Play Console, by default in
#     publish/res/timesquirrel-publish-google-play.json (or set PLAY_CREDENTIALS / --credentials)
#   - the first build of the app has to be uploaded by hand in the Play Console
#
# Usage: ./google-play.sh [--track <track>] [--rollout <percent>] [--draft] [--listing] [--uploaded] [--dry-run]
#   --track      internal, alpha (closed testing), beta (open testing), production, or the name of
#                another closed testing track
#   --rollout    percentage of users for a staged rollout (default 100)
#   --draft      create the release as draft. Needed as long as the app itself was never published.
#   --listing    also replace the store listing (text, graphics, screenshots)
#   --uploaded   the build is on Google Play already, so the .aab is not needed here
#   --dry-run    let Google Play validate everything, but do not apply it
#   --credentials <file>   JSON key of the service account

set -euo pipefail

# Ensure script executes from repository root, regardless of where it is called from
cd "$(dirname "$0")/.."
. release/common.sh

GRAPHICS_DIR="assets/android"
CREDENTIALS="${PLAY_CREDENTIALS:-publish/res/timesquirrel-publish-google-play.json}"

TRACK="alpha"
ROLLOUT="100"
DRY_RUN=false
UPLOADED=false
EXTRA_ARGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --track) TRACK="${2:-}"; shift 2 ;;
        --rollout) ROLLOUT="${2:-}"; shift 2 ;;
        --draft) EXTRA_ARGS+=(--draft); shift ;;
        --listing) EXTRA_ARGS+=(--listing "$LISTING_DIR" --graphics "$GRAPHICS_DIR"); shift ;;
        --uploaded) UPLOADED=true; shift ;;
        --dry-run) EXTRA_ARGS+=(--dry-run); DRY_RUN=true; shift ;;
        --credentials) CREDENTIALS="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) fail "unknown argument: $1" ;;
    esac
done

require_tools git python3 openssl
[ -n "$TRACK" ] || fail "--track needs a value."
[ -f "$CREDENTIALS" ] || fail "$CREDENTIALS not found. See the header of this script."

read_version
BUNDLE="$(artifact_path android-bundle)"

# The bundle has to be built from the released code
git rev-parse -q --verify "refs/tags/$RELEASE_TAG" >/dev/null \
    || fail "tag $RELEASE_TAG does not exist. Create the GitHub release first."
BUNDLE_ARGS=()
if ! $UPLOADED; then
    BUNDLE_ARGS=(--bundle "$BUNDLE")
fi
if ! $UPLOADED && ! problem="$(check_build "$BUNDLE" "$RELEASE_TAG")"; then
    fail "$BUNDLE: $problem. Build it with release/build-android.sh from $RELEASE_TAG."
fi

NOTES="$LISTING_DIR/changelogs/$VERSION_CODE.txt"
NOTES_ARGS=()
NOTES_TEXT="$(git show "$RELEASE_TAG:$NOTES" 2>/dev/null || true)"
if [[ "$NOTES_TEXT" =~ [^[:space:]] ]]; then
    NOTES_FILE="$(mktemp)"
    trap 'rm -f "$NOTES_FILE"' EXIT
    printf '%s\n' "$NOTES_TEXT" > "$NOTES_FILE"
    NOTES_ARGS=(--notes "$NOTES_FILE")
else
    echo "No changelog in $RELEASE_TAG ($NOTES) or it is blank: the release has no release notes." >&2
fi

echo "=========================================="
echo "Google Play"
echo "Version  : $VERSION_NAME (versionCode $VERSION_CODE)"
echo "Track    : $TRACK, rollout $ROLLOUT%"
echo "=========================================="

python3 -I release/google_play.py \
    --credentials "$CREDENTIALS" \
    --package "$APP_ID" \
    --version-code "$VERSION_CODE" \
    --version-name "$VERSION_NAME" \
    --track "$TRACK" \
    --rollout "$ROLLOUT" \
    ${BUNDLE_ARGS[@]+"${BUNDLE_ARGS[@]}"} \
    ${NOTES_ARGS[@]+"${NOTES_ARGS[@]}"} \
    ${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}

$DRY_RUN || echo "--> Google Play: done. The release appears after Google's review."
