#!/bin/bash
#
# Builds a Release copy of the app and signs it with the "SalatTimesBar Self-Signed"
# certificate, for releasing without an Apple Developer account. It stands in for Xcode's
# Archive > Notarize > Export, and puts the app where release_manager.sh expects it:
# Product/SalatTimeBar.<version>/SalatTimeBar.app
#
# The app isn't notarized, so a fresh download needs "Open Anyway" once (see the README).
# Updates installed by Sparkle are verified with the EdDSA key instead. Keep signing with
# the same certificate: Sparkle only accepts an update signed like the app it replaces.
#
# The certificate lives in its own keychain, whose password is in the login keychain:
#   ~/Library/Keychains/salattimesbar-signing.keychain-db
#   login keychain item "salattimesbar-signing-keychain"
# codesign only finds an untrusted (self-signed) identity in a keychain on the search list,
# so that keychain is added to the list for the build and the list is restored afterwards.

set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT_NAME=SalatTimeBar
IDENTITY="SalatTimesBar Self-Signed"
SIGNING_KEYCHAIN="$HOME/Library/Keychains/salattimesbar-signing.keychain-db"
KEYCHAIN_PASSWORD_ITEM="salattimesbar-signing-keychain"
ENTITLEMENTS_TEMPLATE="$PROJECT_NAME/SalatTimeBarRelease.entitlements"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$PROJECT_NAME/Info.plist")
OUT_DIR="Product/$PROJECT_NAME.$VERSION"
WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/salattimebar-build.XXXXXX")
ARCHIVE="$WORK_DIR/$PROJECT_NAME.xcarchive"

if [ ! -f "$SIGNING_KEYCHAIN" ]; then
    echo "Error: signing keychain not found at $SIGNING_KEYCHAIN" >&2
    echo "See 'Releasing without an Apple Developer account' in the README." >&2
    exit 1
fi

# Put the signing keychain on the search list for this build only.
ORIGINAL_KEYCHAINS=()
while IFS= read -r line; do
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%\"}"
    ORIGINAL_KEYCHAINS+=("${line#\"}")
done < <(security list-keychains -d user)
restore_keychains() {
    security list-keychains -d user -s "${ORIGINAL_KEYCHAINS[@]}"
    rm -rf "$WORK_DIR"
}
trap restore_keychains EXIT

security unlock-keychain -p "$(security find-generic-password -s "$KEYCHAIN_PASSWORD_ITEM" -w)" "$SIGNING_KEYCHAIN"
security list-keychains -d user -s "${ORIGINAL_KEYCHAINS[@]}" "$SIGNING_KEYCHAIN"

echo "Building $PROJECT_NAME $VERSION (Release)..."
xcodebuild archive \
    -project "$PROJECT_NAME.xcodeproj" \
    -scheme "$PROJECT_NAME" \
    -configuration Release \
    -archivePath "$ARCHIVE" \
    CODE_SIGNING_ALLOWED=NO \
    -quiet

APP="$ARCHIVE/Products/Applications/$PROJECT_NAME.app"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Contents/Info.plist")

# Xcode fills in build settings in the entitlements; do the same for the one it uses.
ENTITLEMENTS="$WORK_DIR/app.entitlements"
sed "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/$BUNDLE_ID/g" "$ENTITLEMENTS_TEMPLATE" > "$ENTITLEMENTS"

# No hardened runtime (--options runtime): it is only needed for notarization, and
# its library validation refuses to load Sparkle because a self-signed certificate
# has no Team ID, so the app would crash at launch.
sign() {
    codesign --force --timestamp=none --sign "$IDENTITY" "$@"
}

echo "Signing with \"$IDENTITY\"..."
# Inside out: Sparkle's helpers, then Sparkle, then the app.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
sign "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
sign "$SPARKLE/Versions/B/Autoupdate"
sign "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --entitlements "$ENTITLEMENTS" "$APP"

codesign --verify --deep --strict "$APP"

mkdir -p "$OUT_DIR"
rm -rf "$OUT_DIR/$PROJECT_NAME.app"
ditto "$APP" "$OUT_DIR/$PROJECT_NAME.app"
echo "$OUT_DIR/$PROJECT_NAME.app"
