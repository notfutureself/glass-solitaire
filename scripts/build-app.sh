#!/bin/bash
# Build a double-clickable Glass Solitaire.app for Apple Silicon via Xcode.
# The executable is a native arm64 Mach-O binary. This script does not produce an x86_64 slice.

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
if [[ ! -d "$DEVELOPER_DIR" ]]; then
    echo "Xcode developer directory not found at $DEVELOPER_DIR." >&2
    exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

derived_data="$work/DerivedData"

# Build the Release app bundle via Xcode (compiles Swift, GlassSolitaireEngine package,
# CardTableShaders.metal -> default.metallib, Resources/AppIcon.icon -> Assets.car,
# and extracts App Intents metadata when present). Code signing is performed explicitly
# below so local unsigned/ad-hoc builds work with zero team/account configuration and
# Developer ID signing is driven strictly by environment variables.
xcodebuild \
    -project "$root/GlassSolitaire.xcodeproj" \
    -scheme GlassSolitaire \
    -configuration Release \
    -arch arm64 \
    -derivedDataPath "$derived_data" \
    CODE_SIGNING_ALLOWED=NO \
    build

built_app="$derived_data/Build/Products/Release/Glass Solitaire.app"
if [[ ! -d "$built_app" ]]; then
    echo "Release app bundle was not produced at $built_app." >&2
    exit 1
fi

# Bundle file name and clean standalone identifier for Glass Solitaire.
# Signing and notarization are driven strictly by environment variables.
APP_BUNDLE_NAME="${APP_BUNDLE_NAME:-Glass Solitaire.app}"
app="$APP_BUNDLE_NAME"
rm -rf "$app"
ditto "$built_app" "$app"

# Remove any linker debug map (STABS entries with build paths) before signing.
strip -S "$app/Contents/MacOS/GlassSolitaire" 2>/dev/null || true

# Verify Info.plist parity.
plist="$app/Contents/Info.plist"
check_plist() {
    local key="$1" expected="$2" actual
    actual="$(/usr/libexec/PlistBuddy -c "Print :$key" "$plist" 2>/dev/null || true)"
    if [[ "$actual" != "$expected" ]]; then
        echo "Info.plist $key should be '$expected', found '$actual'." >&2
        exit 1
    fi
}
check_plist CFBundleIdentifier "io.glasssolitaire.mac"
check_plist CFBundleExecutable "GlassSolitaire"
check_plist CFBundleIconName "AppIcon"
check_plist CFBundleIconFile "AppIcon"
check_plist LSSupportsGameMode "false"
check_plist GCSupportsGameMode "false"
check_plist LSMinimumSystemVersion "27.0"

# Confirm localizations are bundled so macOS lists the app in System Settings > Language & Region.
for lang in en pt-BR; do
    if [[ ! -f "$app/Contents/Resources/$lang.lproj/InfoPlist.strings" ]]; then
        echo "Missing localization $lang.lproj/InfoPlist.strings in app bundle." >&2
        exit 1
    fi
done

# Confirm Xcode's actool compiled Resources/AppIcon.icon into Assets.car with the layered stack.
icon_src="$root/Resources/AppIcon.icon"
if [[ ! -f "$icon_src/icon.json" ]]; then
    echo "Missing the layered app icon at $icon_src" >&2
    exit 1
fi
if [[ ! -s "$app/Contents/Resources/Assets.car" ]]; then
    echo "Assets.car was not produced by Xcode." >&2
    exit 1
fi
assetutil="$DEVELOPER_DIR/Platforms/iPhoneOS.platform/usr/bin/assetutil"
if [[ -x "$assetutil" ]]; then
    if ! "$assetutil" --info "$app/Contents/Resources/Assets.car" | grep -q "IconImageStack"; then
        echo "Assets.car has no icon stack. The layered icon did not compile." >&2
        exit 1
    fi
fi

# Fallback AppIcon.icns for CFBundleIconFile (Finder, older views, and the What's New sheet).
# actool's own fallback icns stops at 256 pixels, so the full 1024px iconset is built with
# iconutil from Icon Composer's Default rendition, placed on the same macOS icon grid actool uses.
# CFBundleIconName selects the Liquid Glass stack; CFBundleIconFile selects this icns.
ictool="$DEVELOPER_DIR/../../Applications/Icon Composer.app/Contents/Executables/ictool"
if [[ ! -x "$ictool" ]]; then
    ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
fi
if [[ ! -x "$ictool" ]]; then
    echo "ictool is not at $ictool, so the fallback AppIcon.icns was not rendered." >&2
    exit 1
fi
"$ictool" "$icon_src" --export-image --output-file "$work/icon-default-1024.png" \
    --platform macOS --rendition Default --width 1024 --height 1024 --scale 1 \
    --design-generation 26 >/dev/null
if [[ ! -s "$work/icon-default-1024.png" ]]; then
    echo "ictool did not export the Default icon rendition." >&2
    exit 1
fi
swiftc -O "$root/scripts/place-icon-fallback.swift" -o "$work/place-icon-fallback"
"$work/place-icon-fallback" "$work/icon-default-1024.png" "$work/icon-1024.png"

iconset="$work/AppIcon.iconset"
mkdir -p "$iconset"
sips -z 16 16 "$work/icon-1024.png" --out "$iconset/icon_16x16.png" >/dev/null
sips -z 32 32 "$work/icon-1024.png" --out "$iconset/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$work/icon-1024.png" --out "$iconset/icon_32x32.png" >/dev/null
sips -z 64 64 "$work/icon-1024.png" --out "$iconset/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$work/icon-1024.png" --out "$iconset/icon_128x128.png" >/dev/null
sips -z 256 256 "$work/icon-1024.png" --out "$iconset/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$work/icon-1024.png" --out "$iconset/icon_256x256.png" >/dev/null
sips -z 512 512 "$work/icon-1024.png" --out "$iconset/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$work/icon-1024.png" --out "$iconset/icon_512x512.png" >/dev/null
cp "$work/icon-1024.png" "$iconset/icon_512x512@2x.png"
iconutil --convert icns --output "$app/Contents/Resources/AppIcon.icns" "$iconset"
if [[ ! -s "$app/Contents/Resources/AppIcon.icns" ]]; then
    echo "AppIcon.icns was not produced." >&2
    exit 1
fi

# Verify bundled resources.
png_count="$(find "$app/Contents/Resources/ClassicDeck" -type f -name '*.png' | wc -l | tr -d ' ')"
if [[ "$png_count" != "52" ]]; then
    echo "ClassicDeck should contain 52 card images, found ${png_count}." >&2
    exit 1
fi
frisco_count="$(find "$app/Contents/Resources/FriscoDeck" -type f -name '*.png' | wc -l | tr -d ' ')"
if [[ "$frisco_count" != "129" ]]; then
    echo "FriscoDeck should contain 129 card layer images and rank masks, found ${frisco_count}." >&2
    exit 1
fi
sound_count="$(find "$app/Contents/Resources/CasinoSounds" -type f -name '*.wav' | wc -l | tr -d ' ')"
if [[ "$sound_count" -lt 8 ]]; then
    echo "CasinoSounds should contain the card WAV files, found ${sound_count}." >&2
    exit 1
fi
for required in \
    CREDITS.txt \
    LICENSE \
    default.metallib \
    CasinoSounds/License.txt \
    DeckSounds/move-1-card-slide.wav \
    DeckSounds/drop-1-card-slap.wav \
    DeckSounds/deal01-1-card-deal.wav \
    VictorySounds/06-steeldrum-subindo.wav \
    VictorySounds/03-fanfarra-classica.wav \
    CasinoSounds/card-slide-1.wav \
    SolvableDeals/klondike.json; do
    if [[ ! -f "$app/Contents/Resources/$required" ]]; then
        echo "The packaged app is missing $required" >&2
        exit 1
    fi
done
rm -rf "$app/Contents/Resources/data/sound"
if find "$app/Contents" -type f -name '*.wav' -path '*data/sound*' | grep -q .; then
    echo "The packaged app still contains original PySolFC sounds." >&2
    exit 1
fi

# App Sandbox entitlements, applied to both the ad-hoc and the Developer ID signature.
entitlements="$root/Resources/GlassSolitaire.entitlements"
if [[ ! -f "$entitlements" ]]; then
    echo "Missing $entitlements" >&2
    exit 1
fi

# Signing. By default the bundle gets an ad-hoc signature so Finder can launch it locally.
# Set CODESIGN_IDENTITY to a Developer ID Application identity to sign with the Hardened
# Runtime and a secure timestamp instead. Also set NOTARY_KEYCHAIN_PROFILE to a notarytool
# keychain profile to submit the signed app to Apple for notarization and staple the ticket.
# Both come only from the environment, so no account details are stored in this script.
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
NOTARY_KEYCHAIN_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-}"

if [[ "$CODESIGN_IDENTITY" == "-" ]]; then
    codesign --force --entitlements "$entitlements" --sign - --identifier io.glasssolitaire.mac "$app"
    if [[ -n "$NOTARY_KEYCHAIN_PROFILE" ]]; then
        echo "NOTARY_KEYCHAIN_PROFILE is set but CODESIGN_IDENTITY is ad-hoc; skipping notarization." >&2
    fi
else
    # Sign nested code inside-out, then the app bundle itself. --deep is not used for signing.
    while IFS= read -r -d "" nested; do
        if file "$nested" | grep -q "Mach-O"; then
            codesign --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$nested"
        fi
    done < <(find "$app/Contents" -path "$app/Contents/MacOS/GlassSolitaire" -prune -o -type f -print0)
    codesign --force --options runtime --timestamp --entitlements "$entitlements" --identifier io.glasssolitaire.mac --sign "$CODESIGN_IDENTITY" "$app"
    codesign --verify --deep --strict --verbose=2 "$app"

    if [[ -n "$NOTARY_KEYCHAIN_PROFILE" ]]; then
        notary_zip="$work/GlassSolitaire-notary.zip"
        ditto -c -k --keepParent "$app" "$notary_zip"
        notary_out="$work/notarytool-submit.txt"
        set +e
        xcrun notarytool submit "$notary_zip" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" --wait 2>&1 | tee "$notary_out"
        notary_status="${PIPESTATUS[0]}"
        set -e
        notary_result="$(awk '/^[[:space:]]*status:/ {print $2}' "$notary_out" | tail -n 1)"
        if [[ "$notary_status" -ne 0 || "$notary_result" != "Accepted" ]]; then
            submission_id="$(awk '/^[[:space:]]*id:/ {print $2; exit}' "$notary_out")"
            echo "Notarization failed (exit $notary_status, status ${notary_result:-unknown})." >&2
            if [[ -n "$submission_id" ]]; then
                echo "Fetching the notarization log for submission $submission_id..." >&2
                xcrun notarytool log "$submission_id" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" >&2 || true
            fi
            exit 1
        fi
        xcrun stapler staple "$app"
        xcrun stapler validate "$app"
        spctl --assess --type execute -vv "$app"
    fi
fi

description="$(file "$app/Contents/MacOS/GlassSolitaire")"
echo "$description"
case "$description" in
    *"x86_64"*)
        echo "The executable contains x86_64. This app is arm64 only." >&2
        exit 1
        ;;
esac
case "$description" in
    *"Mach-O 64-bit executable arm64"*) ;;
    *)
        echo "The executable is not a native arm64 Mach-O binary." >&2
        exit 1
        ;;
esac

echo "Built $app"
