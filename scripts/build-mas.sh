#!/bin/bash
# Archive Glass Solitaire for the Mac App Store (Release-MAS) and export a signed installer
# package (.pkg) for App Store Connect / Transporter.
#
# Usage:
#   scripts/build-mas.sh [output-directory]
#
# The output directory defaults to ./build-mas (ignored by Git). The archive is written to
# <output-directory>/GlassSolitaire-MAS.xcarchive.
#
# Signing comes only from the environment, so no account details are stored in this script:
#   DEVELOPMENT_TEAM              team identifier used for signing
#   APP_SIGNING_IDENTITY          identity that signs the app (an Apple Distribution identity)
#   INSTALLER_SIGNING_IDENTITY    identity that signs the package (a Mac Installer Distribution identity)
#   MAS_PROVISIONING_PROFILE      optional path to a Mac App Store provisioning profile;
#                                 when set, it is copied into the archive before export
#
# Without DEVELOPMENT_TEAM the script still builds the Release-MAS app with an ad-hoc signature,
# for local preview only, and does not export a package.

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
if [[ ! -d "$DEVELOPER_DIR" ]]; then
    echo "Xcode developer directory not found at $DEVELOPER_DIR." >&2
    exit 1
fi

out="${1:-$root/build-mas}"
mkdir -p "$out"
archive="$out/GlassSolitaire-MAS.xcarchive"
rm -rf "$archive"

DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
APP_SIGNING_IDENTITY="${APP_SIGNING_IDENTITY:-Apple Distribution}"
INSTALLER_SIGNING_IDENTITY="${INSTALLER_SIGNING_IDENTITY:-3rd Party Mac Developer Installer}"

if [[ -z "$DEVELOPMENT_TEAM" ]]; then
    echo "DEVELOPMENT_TEAM is not set: building an ad-hoc Release-MAS preview app only."
    xcodebuild \
        -project "$root/GlassSolitaire.xcodeproj" \
        -scheme GlassSolitaire-MAS \
        -configuration Release-MAS \
        -arch arm64 \
        -derivedDataPath "$out/DerivedData" \
        CODE_SIGNING_ALLOWED=NO \
        build
    app="$out/Glass Solitaire.app"
    rm -rf "$app"
    ditto "$out/DerivedData/Build/Products/Release-MAS/Glass Solitaire.app" "$app"
    codesign --force --entitlements "$root/Resources/GlassSolitaire-MAS.entitlements" --sign - --identifier io.glasssolitaire.mac "$app"
    codesign --verify --strict "$app"
    echo "Preview app: $app"
    exit 0
fi

xcodebuild \
    -project "$root/GlassSolitaire.xcodeproj" \
    -scheme GlassSolitaire-MAS \
    -configuration Release-MAS \
    -destination "generic/platform=macOS" \
    -archivePath "$archive" \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="$APP_SIGNING_IDENTITY" \
    archive

export_options="$out/ExportOptions-MAS.plist"
cat > "$export_options" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>destination</key>
    <string>export</string>
    <key>teamID</key>
    <string>${DEVELOPMENT_TEAM}</string>
    <key>signingStyle</key>
    <string>manual</string>
    <key>signingCertificate</key>
    <string>${APP_SIGNING_IDENTITY}</string>
    <key>installerSigningCertificate</key>
    <string>${INSTALLER_SIGNING_IDENTITY}</string>
</dict>
</plist>
PLIST

if [[ -n "${MAS_PROVISIONING_PROFILE:-}" ]]; then
    if [[ ! -f "$MAS_PROVISIONING_PROFILE" ]]; then
        echo "MAS_PROVISIONING_PROFILE does not point to a file." >&2
        exit 1
    fi
    archived_app="$archive/Products/Applications/Glass Solitaire.app"
    cp "$MAS_PROVISIONING_PROFILE" "$archived_app/Contents/embedded.provisionprofile"
fi

rm -rf "$out/export"
xcodebuild -exportArchive \
    -archivePath "$archive" \
    -exportOptionsPlist "$export_options" \
    -exportPath "$out/export"

echo "Exported package:"
find "$out/export" -name '*.pkg' -print
