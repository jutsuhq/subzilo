#!/usr/bin/env bash
#
# release_testflight.sh — Archive Subzilo, export an App Store IPA and upload it to TestFlight.
#
# One-time setup (done for 1.0.0):
#   1. App record in App Store Connect with bundle id com.subzilo.app.
#   2. `asc` logged in with an API key of team 8LNR79SMU8 (asc auth status). The same key
#      signs the archive, so Xcode doesn't need an account; its .p8 must be in
#      ~/.appstoreconnect/private_keys/ (or set ASC_KEY_PATH).
#   3. Export signs manually (ExportOptions.plist): the "iPhone Distribution" identity in the
#      keychain plus the "Subzilo App Store" profile installed locally (asc profiles download).
#
# Usage:
#   scripts/release_testflight.sh                       # archive, export, upload
#   GROUP="Internal" scripts/release_testflight.sh      # also hand the build to a beta group
#   UPLOAD=0 scripts/release_testflight.sh              # stop after the IPA
#   BUILD_NUMBER=42 scripts/release_testflight.sh       # default: last build of this version + 1
#
# Build numbers count 1, 2, 3… within each MARKETING_VERSION in project.yml; bump the
# version there to start a new train at 1.
#
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.subzilo.app"
BUILD_DIR="build"
ARCHIVE_PATH="$BUILD_DIR/Subzilo.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
APP_ID="${APP_ID:-$(asc apps list --bundle-id "$BUNDLE_ID" --output json | python3 -c 'import json,sys; d=json.load(sys.stdin); d=d.get("data",d); print(d[0]["id"] if d else "")')}"
[[ -n "$APP_ID" ]] || { echo "✗ No App Store Connect app with bundle id $BUNDLE_ID yet (see setup step 1)" >&2; exit 1; }
VERSION="$(sed -n 's/^ *MARKETING_VERSION: *//p' project.yml | head -1 | tr -d "\"'")"
if [[ -z "${BUILD_NUMBER:-}" ]]; then
	LAST="$(asc builds list --app "$APP_ID" --version "$VERSION" --platform IOS --processing-state all --paginate --output json \
		| python3 -c 'import json,sys; print(max([int(b["attributes"]["version"]) for b in json.load(sys.stdin)["data"] if b["attributes"]["version"].isdigit()], default=0))')"
	BUILD_NUMBER=$((LAST + 1))
fi

ASC_KEY_ID="${ASC_KEY_ID:-$(asc auth status --output json | python3 -c 'import json,sys; print(next(c["keyId"] for c in json.load(sys.stdin)["credentials"] if c["isDefault"]))')}"
ASC_ISSUER_ID="${ASC_ISSUER_ID:-$(asc auth issuer-id)}"
ASC_KEY_PATH="${ASC_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8}"
[[ -f "$ASC_KEY_PATH" ]] || { echo "✗ API key not found at $ASC_KEY_PATH" >&2; exit 1; }
AUTH=(-allowProvisioningUpdates
	-authenticationKeyID "$ASC_KEY_ID"
	-authenticationKeyIssuerID "$ASC_ISSUER_ID"
	-authenticationKeyPath "$ASC_KEY_PATH")

echo "▸ Regenerating project from project.yml"
xcodegen generate --quiet

echo "▸ Archiving $VERSION ($BUILD_NUMBER)"
rm -rf "$ARCHIVE_PATH" "$EXPORT_DIR"
xcodebuild archive \
	-project Subzilo.xcodeproj \
	-scheme Subzilo \
	-configuration Release \
	-destination "generic/platform=iOS" \
	-archivePath "$ARCHIVE_PATH" \
	"${AUTH[@]}" \
	-quiet \
	CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

echo "▸ Exporting IPA"
xcodebuild -exportArchive \
	-archivePath "$ARCHIVE_PATH" \
	-exportPath "$EXPORT_DIR" \
	-exportOptionsPlist ExportOptions.plist \
	"${AUTH[@]}"
IPA="$(find "$EXPORT_DIR" -maxdepth 1 -name '*.ipa' | head -1)"
echo "▸ IPA: $IPA"

[[ "${UPLOAD:-1}" == 1 ]] || exit 0


echo "▸ Uploading to TestFlight (app $APP_ID)"
if [[ -n "${GROUP:-}" ]]; then
	asc publish testflight --app "$APP_ID" --ipa "$IPA" --group "$GROUP" --wait
else
	asc builds upload --app "$APP_ID" --ipa "$IPA"
fi
echo "▸ Done. Build $BUILD_NUMBER appears in TestFlight after processing (5–15 min)."
