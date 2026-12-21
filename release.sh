#!/bin/bash
# Builds Preferences.app, signs it with Developer ID, notarizes it and packs it into build/release/Preferences.dmg.
#
#   ./release.sh            build, sign, notarize, make the disk image
#   ./release.sh --publish  the same, then tag v<version>, push the tag and create the GitHub release with the image
#
# The version comes from MARKETING_VERSION in project.yml and must match `version` in website/2-desktop/site.toml.
# Environment: CODESIGN_IDENTITY, NOTARY_KEYCHAIN_PROFILE (default my-signer; create one with
# `xcrun notarytool store-credentials`), NOTARIZE=false to only sign (for trying the script out),
# RELEASE_NOTES=<file> for the GitHub release text (default: GitHub's generated notes).
set -euo pipefail
cd "$(dirname "$0")"

IDENTITY="${CODESIGN_IDENTITY:-Developer ID Application: Benedikt Terhechte (76VT9VZ6GK)}"
NOTARY_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-my-signer}"
NOTARIZE="${NOTARIZE:-true}"
ENTITLEMENTS="MacOSSettings/MacOSSettings.entitlements"
SITE_TOML="website/2-desktop/site.toml"
OUT="build/release"
APP="$OUT/Preferences.app"
DMG="$OUT/Preferences.dmg" # the website's download button expects exactly this name

PUBLISH=false
case "${1:-}" in
  --publish) PUBLISH=true ;;
  "") ;;
  *) echo "Usage: $0 [--publish]" >&2; exit 1 ;;
esac

step() { printf '\n==> %s\n' "$*"; }
fail() { echo "error: $*" >&2; exit 1; }

for cmd in xcodegen xcodebuild codesign xcrun hdiutil ditto plutil; do
  command -v "$cmd" >/dev/null || fail "$cmd not found"
done
security find-identity -v -p codesigning | grep -qF "\"$IDENTITY\"" || fail "signing identity not found: $IDENTITY"

if [[ "$PUBLISH" == true ]]; then
  command -v gh >/dev/null || fail "gh not found"
  [[ "$NOTARIZE" == true ]] || fail "--publish needs a notarized build"
  [[ -z "$(git status --porcelain)" ]] || fail "uncommitted changes; commit them before publishing"
  git remote get-url origin >/dev/null 2>&1 || fail "no git remote 'origin'"
fi

# Submits a file to Apple's notary service, waits, and prints the log if Apple rejects it.
notarize() {
  local file="$1" result id status
  result="$(xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)"
  id="$(plutil -extract id raw - <<<"$result")"
  status="$(plutil -extract status raw - <<<"$result")"
  echo "Notarization $id: $status"
  if [[ "$status" != "Accepted" ]]; then
    xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    fail "notarization of $file was not accepted"
  fi
}

step "Generating the Xcode project"
xcodegen generate --quiet

step "Building (Release)"
rm -rf "$OUT"
mkdir -p "$OUT"
xcodebuild -project MacOSSettings.xcodeproj -scheme MacOSSettings -configuration Release -destination "generic/platform=macOS" \
  -derivedDataPath "$OUT/DerivedData" clean build -quiet
ditto "$OUT/DerivedData/Build/Products/Release/Preferences.app" "$APP"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")"
SITE_VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$SITE_TOML")"
[[ "$VERSION" == "$SITE_VERSION" ]] || fail "app version $VERSION doesn't match $SITE_TOML version $SITE_VERSION"
TAG="v$VERSION"
echo "Version $VERSION ($BUILD)"
if [[ "$PUBLISH" == true ]] && git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  fail "tag $TAG already exists; raise MARKETING_VERSION in project.yml"
fi

step "Signing the app with hardened runtime"
xattr -cr "$APP"
codesign --force --options runtime --timestamp --sign "$IDENTITY" --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ "$NOTARIZE" == true ]]; then
  step "Notarizing the app"
  ditto -c -k --keepParent "$APP" "$OUT/Preferences.zip"
  notarize "$OUT/Preferences.zip"
  rm "$OUT/Preferences.zip"
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose=2 "$APP"
fi

step "Making the disk image"
STAGING="$OUT/dmg"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/Preferences.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "Preferences" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG" -quiet
rm -rf "$STAGING"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

if [[ "$NOTARIZE" == true ]]; then
  step "Notarizing the disk image"
  notarize "$DMG"
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
else
  echo "Skipped notarization (NOTARIZE=false): this build will be blocked by Gatekeeper on other Macs."
fi

if [[ "$PUBLISH" == true ]]; then
  step "Publishing $TAG on GitHub"
  git tag -a "$TAG" -m "Preferences Classic $VERSION"
  git push origin "$TAG"
  if [[ -n "${RELEASE_NOTES:-}" ]]; then
    NOTES=(--notes-file "$RELEASE_NOTES")
  else
    NOTES=(--generate-notes)
  fi
  gh release create "$TAG" "$DMG" --verify-tag --title "Preferences Classic $VERSION" "${NOTES[@]}"
  echo "Now deploy the website: website/2-desktop/deploy.sh"
fi

step "Done: $DMG (version $VERSION, build $BUILD)"
