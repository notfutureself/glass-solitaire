#!/bin/bash
# Build a double-clickable Glass Solitaire.app for Apple Silicon.
# The executable is a native arm64 Mach-O binary. This script does not produce an x86_64 slice.

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# SwiftPM stamps the executable with the deployment target as its SDK (sdk 14.0), and an app
# linked as an old SDK gets the old window controls. The linker flags record the SDK that
# actually compiled the code, while the minimum macOS stays 14.0.
linked_sdk="$(xcrun --sdk macosx --show-sdk-version)"
link_flags=(-Xlinker -platform_version -Xlinker macos -Xlinker 27.0 -Xlinker "$linked_sdk")

swift build -c release --arch arm64 --disable-sandbox "${link_flags[@]}"

bin_dir="$(swift build -c release --arch arm64 --disable-sandbox "${link_flags[@]}" --show-bin-path)"
source_bin="$bin_dir/GlassSolitaireApp"
if [[ ! -x "$source_bin" ]]; then
    echo "Release executable was not produced." >&2
    exit 1
fi

# Bundle file name and clean standalone identifier for Glass Solitaire.
# Signing and notarization are driven strictly by environment variables.
APP_BUNDLE_NAME="${APP_BUNDLE_NAME:-Glass Solitaire.app}"
app="$APP_BUNDLE_NAME"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

cp "$source_bin" "$app/Contents/MacOS/GlassSolitaire"
chmod 755 "$app/Contents/MacOS/GlassSolitaire"
# Remove the linker debug map (STABS entries with build paths) before signing.
strip -S "$app/Contents/MacOS/GlassSolitaire"

cat > "$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleLocalizations</key>
	<array>
		<string>en</string>
		<string>pt-BR</string>
	</array>
	<key>CFBundleDisplayName</key>
	<string>Glass Solitaire</string>
	<key>CFBundleExecutable</key>
	<string>GlassSolitaire</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIconName</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>io.glasssolitaire.mac</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>Glass Solitaire</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0.2</string>
	<key>CFBundleVersion</key>
	<string>3</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.board-games</string>
	<key>LSMinimumSystemVersion</key>
	<string>27.0</string>
	<key>LSSupportsGameMode</key>
	<false/>
	<key>GCSupportsGameMode</key>
	<false/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
EOF
printf 'APPL????' > "$app/Contents/PkgInfo"

# Ship both localizations so macOS lists the app in System Settings > Language & Region >
# Applications and localizes the standard menus (File, Edit, View, Window, Help) itself.
for lang in en pt-BR; do
    mkdir -p "$app/Contents/Resources/$lang.lproj"
    printf '"CFBundleDisplayName" = "Glass Solitaire";\n"CFBundleName" = "Glass Solitaire";\n' > "$app/Contents/Resources/$lang.lproj/InfoPlist.strings"
done

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# App icon: the approved layered Icon Composer document (Itanhaem background, Jack of Clubs,
# King of Hearts) lives in Resources/AppIcon.icon, so every build compiles the same source.
icon_src="$root/Resources/AppIcon.icon"
if [[ ! -f "$icon_src/icon.json" ]]; then
    echo "Missing the layered app icon at $icon_src" >&2
    exit 1
fi

# actool compiles the .icon into Assets.car (default, dark, tinted, and clear Liquid Glass
# appearances) and writes the CFBundleIconName / CFBundleIconFile keys to a partial plist.
actool="/Applications/Xcode.app/Contents/Developer/usr/bin/actool"
if [[ ! -x "$actool" ]]; then
    echo "actool is not at $actool, so the app icon was not compiled." >&2
    exit 1
fi
icon_out="$work/icon-compiled"
mkdir -p "$icon_out"
DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer" "$actool" "$icon_src" \
    --compile "$icon_out" \
    --app-icon AppIcon \
    --output-format human-readable-text \
    --notices --warnings --errors \
    --output-partial-info-plist "$icon_out/partial.plist" \
    --include-all-app-icons \
    --enable-on-demand-resources NO \
    --development-region en \
    --target-device mac \
    --minimum-deployment-target 26.0 \
    --platform macosx
if [[ ! -f "$icon_out/Assets.car" ]]; then
    echo "actool did not write Assets.car." >&2
    exit 1
fi
cp "$icon_out/Assets.car" "$app/Contents/Resources/Assets.car"
for key in CFBundleIconName CFBundleIconFile; do
    value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$icon_out/partial.plist" 2>/dev/null || true)"
    bundled="$(/usr/libexec/PlistBuddy -c "Print :$key" "$app/Contents/Info.plist" 2>/dev/null || true)"
    if [[ "$value" != "AppIcon" || "$bundled" != "AppIcon" ]]; then
        echo "$key should be AppIcon (actool wrote '$value', Info.plist has '$bundled')." >&2
        exit 1
    fi
done
# Confirm the car actually holds the layered stack for light, dark, and tinted.
assetutil="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/usr/bin/assetutil"
if [[ -x "$assetutil" ]]; then
    if ! "$assetutil" --info "$app/Contents/Resources/Assets.car" | grep -q "IconImageStack"; then
        echo "Assets.car has no icon stack. The layered icon did not compile." >&2
        exit 1
    fi
fi

# Fallback AppIcon.icns for CFBundleIconFile (Finder, older views, and the What's New sheet).
# actool's own fallback icns stops at 256 pixels, so the full iconset is built with iconutil
# from Icon Composer's Default rendition, placed on the same macOS icon grid actool uses.
# CFBundleIconName selects the Liquid Glass stack; CFBundleIconFile selects this icns.
ictool="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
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
# iconutil wants the standard set. @2x files are the next pixel size up.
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

solvable_src="$root/Resources/SolvableDeals"
solvable_dst="$app/Contents/Resources/SolvableDeals"
if [[ ! -d "$solvable_src" ]]; then
    echo "Missing solvable-deal lists at $solvable_src" >&2
    exit 1
fi
rm -rf "$solvable_dst"
cp -R "$solvable_src" "$solvable_dst"

classic_src="$root/Resources/ClassicDeck"
classic_dst="$app/Contents/Resources/ClassicDeck"
if [[ ! -d "$classic_src" ]]; then
    echo "Missing Classic deck at $classic_src" >&2
    exit 1
fi
rm -rf "$classic_dst"
cp -R "$classic_src" "$classic_dst"
png_count="$(find "$classic_dst" -type f -name '*.png' | wc -l | tr -d ' ')"
if [[ "$png_count" != "52" ]]; then
    echo "ClassicDeck should contain 52 card images, found ${png_count}." >&2
    exit 1
fi

# Frisco Liquid Glass deck (CC0-derived foreground layers for Metal refraction).
frisco_src="$root/Resources/FriscoDeck"
frisco_dst="$app/Contents/Resources/FriscoDeck"
if [[ ! -d "$frisco_src" ]]; then
    echo "Missing Frisco deck at $frisco_src" >&2
    exit 1
fi
cp -R "$frisco_src" "$frisco_dst"
frisco_count="$(find "$frisco_dst" -type f -name '*.png' | wc -l | tr -d ' ')"
if [[ "$frisco_count" != "129" ]]; then
    echo "FriscoDeck should contain 129 card layer images and rank masks, found ${frisco_count}." >&2
    exit 1
fi

sounds_src="$root/Resources/CasinoSounds"
sounds_dst="$app/Contents/Resources/CasinoSounds"
if [[ ! -d "$sounds_src" ]]; then
    echo "Missing casino card sounds at $sounds_src" >&2
    exit 1
fi
if [[ ! -f "$sounds_src/License.txt" ]]; then
    echo "CasinoSounds is missing License.txt" >&2
    exit 1
fi
rm -rf "$sounds_dst"
cp -R "$sounds_src" "$sounds_dst"
sound_count="$(find "$sounds_dst" -type f -name '*.wav' | wc -l | tr -d ' ')"
if [[ "$sound_count" -lt 8 ]]; then
    echo "CasinoSounds should contain the card WAV files, found ${sound_count}." >&2
    exit 1
fi

# CC0 sounds. Deck (Signature Sounds), Casino (Kenney), and the win sounds, plus the credits
# for every source. The original PySolFC samples are not bundled.
for pack in DeckSounds CasinoSounds VictorySounds; do
    pack_src="$root/Resources/$pack"
    pack_dst="$app/Contents/Resources/$pack"
    if [[ ! -d "$pack_src" ]]; then
        echo "Missing $pack at $pack_src" >&2
        exit 1
    fi
    rm -rf "$pack_dst"
    cp -R "$pack_src" "$pack_dst"
done
if [[ ! -f "$app/Contents/Resources/CasinoSounds/License.txt" ]]; then
    echo "CasinoSounds is missing License.txt" >&2
    exit 1
fi
if [[ ! -f "$root/Resources/CREDITS.txt" ]]; then
    echo "Missing sound credits at $root/Resources/CREDITS.txt" >&2
    exit 1
fi
cp "$root/Resources/CREDITS.txt" "$app/Contents/Resources/CREDITS.txt"
if [[ ! -f "$root/LICENSE" ]]; then
    echo "Missing AGPLv3 LICENSE at $root/LICENSE" >&2
    exit 1
fi
cp "$root/LICENSE" "$app/Contents/Resources/LICENSE"
for required in DeckSounds/move-1-card-slide.wav DeckSounds/drop-1-card-slap.wav DeckSounds/deal01-1-card-deal.wav VictorySounds/06-steeldrum-subindo.wav VictorySounds/03-fanfarra-classica.wav CasinoSounds/card-slide-1.wav; do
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

# SwiftPM resource bundle (shader source for the runtime fallback). Bundle.module looks for it
# in Contents/Resources of the app.
resource_bundle="$bin_dir/GlassSolitaire_GlassSolitaireApp.bundle"
if [[ -d "$resource_bundle" ]]; then
    cp -R "$resource_bundle" "$app/Contents/Resources/"
fi

# App Sandbox entitlements, applied to both the ad-hoc and the Developer ID signature.
entitlements="$root/Resources/GlassSolitaire.entitlements"
if [[ ! -f "$entitlements" ]]; then
    echo "Missing $entitlements" >&2
    exit 1
fi

# Metal shaders. SwiftPM does not compile .metal files, so the table shaders are compiled
# here into default.metallib, which MTLDevice.makeDefaultLibrary() loads from the app bundle.
# The Metal compiler ships with Xcode; when the active developer directory is the Command
# Line Tools, fall back to Xcode's.
metal_env=()
if ! xcrun -sdk macosx metal --version >/dev/null 2>&1; then
    if [[ -d /Applications/Xcode.app/Contents/Developer ]]; then
        metal_env=(env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer)
    else
        echo "The Metal compiler is not available. Install Xcode to build the shaders." >&2
        exit 1
    fi
fi
shader_src="$root/Sources/GlassSolitaireApp/Shaders"
shopt -s nullglob
metal_files=("$shader_src"/*.metal)
shopt -u nullglob
if [[ "${#metal_files[@]}" -eq 0 ]]; then
    echo "No Metal shaders found in $shader_src" >&2
    exit 1
fi
air_files=()
for shader in "${metal_files[@]}"; do
    air="$work/$(basename "$shader" .metal).air"
    "${metal_env[@]+"${metal_env[@]}"}" xcrun -sdk macosx metal -c -std=metal3.1 -O2 -mmacosx-version-min=27.0 "$shader" -o "$air"
    air_files+=("$air")
done
"${metal_env[@]+"${metal_env[@]}"}" xcrun -sdk macosx metallib "${air_files[@]}" -o "$app/Contents/Resources/default.metallib"
if [[ ! -s "$app/Contents/Resources/default.metallib" ]]; then
    echo "default.metallib was not produced." >&2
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
