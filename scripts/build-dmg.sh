#!/bin/bash
# Build a styled drag-to-Applications disk image (.dmg) for Glass Solitaire.
#
# Usage:
#   scripts/build-dmg.sh <Glass Solitaire.app> <output.dmg>
#
# The window shows Glass Solitaire.app on the left and the Applications shortcut on the right,
# over the game's Lawn (Gramado) table, rendered by the app's own Metal table renderer at
# 1x and 2x, with 128 pt icons and one clean arrow pointing from the app to Applications.
# The mounted volume uses the app icon.
#
# Optional environment variables:
#   CODESIGN_IDENTITY        identity used to sign the .dmg (left unsigned when unset or "-")
#   NOTARY_PROFILE           notarytool Keychain profile (NOTARY_KEYCHAIN_PROFILE is also
#                            accepted, matching scripts/build-app.sh); when set and the .dmg is signed,
#                            the .dmg is also notarized and stapled
#   DMG_VOLUME_NAME          volume name (default: "Glass Solitaire")
#   DMG_BACKGROUND_TIFF      prebuilt background TIFF to use instead of rendering one
#
# Only macOS tools and Xcode are needed: hdiutil, osascript (Finder, System Events),
# tiffutil, swiftc, and the Metal compiler that builds the app's default.metallib.

set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "usage: $0 <Glass Solitaire.app> <output.dmg>" >&2
    exit 2
fi

app="$1"
output="$2"
script_dir="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$script_dir/.." && pwd)"

if [[ ! -d "$app" ]]; then
    echo "App bundle not found: $app" >&2
    exit 1
fi

volume_name="${DMG_VOLUME_NAME:-Glass Solitaire}"

# Window and icon geometry in points, relative to the Finder content area (top-left origin).
# Must match the arrow placement in render-dmg-background.swift (arrow centered horizontally,
# vertically on the icon centers).
content_width=660
content_height=400
icon_size=128
app_icon_x=176
apps_icon_x=484
icon_center_y=168

work="$(mktemp -d "${TMPDIR:-/tmp}/glass-solitaire-dmg.XXXXXX")"
mount_point="$work/mount"
rw_image="$work/rw.dmg"
attached_device=""

cleanup() {
    if [[ -n "$attached_device" ]]; then
        hdiutil detach "$attached_device" -quiet 2>/dev/null \
            || hdiutil detach "$attached_device" -force -quiet 2>/dev/null || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT

# Renders the Lawn (Gramado) background with the app's real Metal table renderer.
# The renderer lives in the app sources, so they are compiled together with
# scripts/render-dmg-background.swift into a temporary tool (the @main entry point of the
# app is dropped from a temporary copy). The tool loads the default.metallib that
# scripts/build-app.sh put in the app bundle, so the background is the same shader build.
render_metal_background() {
    local out1x="$1" out2x="$2"
    local tool_dir="$work/renderer"
    mkdir -p "$tool_dir"
    local metallib="$app/Contents/Resources/default.metallib"
    if [[ ! -f "$metallib" ]]; then
        echo "Missing $metallib; build the app with scripts/build-app.sh first." >&2
        exit 1
    fi
    cp "$metallib" "$tool_dir/default.metallib"

    local engine_sources=() app_sources=()
    while IFS= read -r f; do engine_sources+=("$f"); done < <(find "$root/Sources/GlassSolitaireEngine" -name '*.swift' | sort)
    while IFS= read -r f; do app_sources+=("$f"); done < <(find "$root/Sources/GlassSolitaireApp" -name '*.swift' ! -name 'GlassSolitaireApp.swift' | sort)
    sed 's/^@main$//' "$root/Sources/GlassSolitaireApp/GlassSolitaireApp.swift" > "$tool_dir/GlassSolitaireApp-nomain.swift"

    swiftc -O -swift-version 6 -parse-as-library -emit-module -emit-library \
        -module-name GlassSolitaireEngine -target arm64-apple-macosx27.0 \
        "${engine_sources[@]}" \
        -emit-module-path "$tool_dir/GlassSolitaireEngine.swiftmodule" \
        -o "$tool_dir/libGlassSolitaireEngine.dylib"
    swiftc -O -swift-version 6 -parse-as-library -target arm64-apple-macosx27.0 \
        -I "$tool_dir" -L "$tool_dir" -lGlassSolitaireEngine -Xlinker -rpath -Xlinker "$tool_dir" \
        "${app_sources[@]}" "$tool_dir/GlassSolitaireApp-nomain.swift" \
        "$script_dir/render-dmg-background.swift" -o "$tool_dir/render-dmg-background"

    (cd "$tool_dir" && ./render-dmg-background "$out1x" "$content_width" "$content_height" 1 "$icon_center_y" \
        && ./render-dmg-background "$out2x" "$content_width" "$content_height" 2 "$icon_center_y")
}

# 1. Background: 1x and 2x renderings combined into one Retina TIFF.
background="$work/background.tiff"
if [[ -n "${DMG_BACKGROUND_TIFF:-}" ]]; then
    cp "$DMG_BACKGROUND_TIFF" "$background"
else
    render_metal_background "$work/background-1x.png" "$work/background-2x.png"
    tiffutil -cathidpicheck "$work/background-1x.png" "$work/background-2x.png" -out "$background" >/dev/null
fi

# 2. Staging folder.
stage="$work/stage"
mkdir -p "$stage/.background" "$mount_point"
ditto "$app" "$stage/Glass Solitaire.app"
ln -s /Applications "$stage/Applications"
cp "$background" "$stage/.background/background.tiff"

# 3. Read-write image mounted at a private mount point, so the volume keeps its own name
#    even if another disk image with the same name is already mounted.
size_kb="$(du -sk "$stage" | awk '{print $1}')"
size_kb=$((size_kb + 20480))
hdiutil create -srcfolder "$stage" -volname "$volume_name" -fs HFS+ -format UDRW \
    -size "${size_kb}k" -ov "$rw_image" >/dev/null
attached_device="$(hdiutil attach -readwrite -noverify -noautoopen -mountpoint "$mount_point" "$rw_image" \
    | awk 'NR==1 {print $1}')"

# Finder reports target URLs with symlinks resolved (/var -> /private/var), so compare against
# the resolved mount path.
real_mount="$(cd "$mount_point" && pwd -P)"
mount_url="$(swift -e 'import Foundation; print(URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).absoluteString)' "$real_mount")"

# 4. Finder layout.
#    - The volume is addressed through the window whose target is this mount point, because
#      a custom mount point makes Finder name the disk after the folder, and another mounted
#      image may already use the same volume name.
#    - Finder window bounds are the outer frame. The content area is measured through
#      accessibility (System Events) and the frame is resized until it matches the
#      background exactly, so there are no scrollbars and no empty strip.
#    - Finder only draws a freshly assigned background picture after the window is
#      reopened, so the window is closed and opened again before measuring.
osascript - "$real_mount" "$content_width" "$content_height" "$icon_size" \
    "$app_icon_x" "$apps_icon_x" "$icon_center_y" "$mount_url" <<'APPLESCRIPT'
on findWindow(mountURL)
    tell application "Finder"
        repeat with i from 1 to count of Finder windows
            try
                set w to Finder window i
                if (URL of target of w) is mountURL then return w
            end try
        end repeat
    end tell
    return missing value
end findWindow

on openWindow(mountPath, mountURL)
    tell application "Finder"
        open ((POSIX file mountPath) as alias)
    end tell
    repeat 20 times
        delay 0.25
        set w to findWindow(mountURL)
        if w is not missing value then return w
    end repeat
    error "Finder did not open a window for " & mountPath
end openWindow

on closeWindow(mountURL)
    set w to findWindow(mountURL)
    if w is not missing value then
        tell application "Finder" to close w
    end if
    delay 0.5
end closeWindow

-- Size of the scrollable content area of the window, via accessibility. Returns missing value
-- when System Events / accessibility is unavailable.
on contentSize(windowTitle)
    try
        tell application "System Events" to tell process "Finder"
            repeat with w in windows
                if name of w is windowTitle then
                    set candidates to {w}
                    set topElements to UI elements of w
                    repeat with ei from 1 to count of topElements
                        set e to item ei of topElements
                        if role of e is "AXSplitGroup" then
                            set end of candidates to e
                            set subElements to UI elements of e
                            repeat with fi from 1 to count of subElements
                                set f to item fi of subElements
                                if role of f is "AXSplitGroup" then set end of candidates to f
                            end repeat
                        end if
                    end repeat
                    repeat with ci from 1 to count of candidates
                        set c to item ci of candidates
                        set cElements to UI elements of c
                        repeat with ei from 1 to count of cElements
                            set e to item ei of cElements
                            if role of e is "AXScrollArea" then return size of e
                        end repeat
                    end repeat
                end if
            end repeat
        end tell
    end try
    return missing value
end contentSize

on run argv
    set mountPath to item 1 of argv
    set contentWidth to (item 2 of argv) as integer
    set contentHeight to (item 3 of argv) as integer
    set iconSize to (item 4 of argv) as integer
    set appX to (item 5 of argv) as integer
    set appsX to (item 6 of argv) as integer
    set iconY to (item 7 of argv) as integer

    if mountPath does not end with "/" then set mountPath to mountPath & "/"
    set mountURL to item 8 of argv

    set w to openWindow(mountPath, mountURL)
    tell application "Finder"
        set windowTitle to name of w
        tell w
            set current view to icon view
            set toolbar visible to false
            set statusbar visible to false
            try
                set pathbar visible to false
            end try
            try
                set sidebar width to 0
            end try
        end tell
        set volumeFolder to target of w
        tell icon view options of w
            set arrangement to not arranged
            set icon size to iconSize
            set label position to bottom
            set shows item info to false
            set background picture to file ".background:background.tiff" of volumeFolder
        end tell
        set position of item "Glass Solitaire.app" of volumeFolder to {appX, iconY}
        set position of item "Applications" of volumeFolder to {appsX, iconY}
        update volumeFolder without registering applications
        delay 1
        close w
    end tell
    delay 1

    -- Reopen so Finder loads the background, then fit the content area to the background.
    set w to openWindow(mountPath, mountURL)
    tell application "Finder" to set b to bounds of w
    set leftEdge to item 1 of b
    set topEdge to item 2 of b
    set frameWidth to contentWidth
    set frameHeight to contentHeight + 96 -- initial guess for the window chrome
    tell application "Finder" to set bounds of w to {leftEdge, topEdge, leftEdge + frameWidth, topEdge + frameHeight}
    delay 0.5

    repeat 4 times
        set cs to contentSize(windowTitle)
        if cs is missing value then exit repeat
        set dw to contentWidth - (item 1 of cs)
        set dh to contentHeight - (item 2 of cs)
        if dw is 0 and dh is 0 then exit repeat
        set frameWidth to frameWidth + dw
        set frameHeight to frameHeight + dh
        tell application "Finder" to set bounds of w to {leftEdge, topEdge, leftEdge + frameWidth, topEdge + frameHeight}
        delay 0.5
    end repeat

    set cs to contentSize(windowTitle)
    tell application "Finder"
        set volumeFolder to target of w
        -- Re-assert positions in case Finder nudged anything while resizing.
        set position of item "Glass Solitaire.app" of volumeFolder to {appX, iconY}
        set position of item "Applications" of volumeFolder to {appsX, iconY}
        set finalBounds to bounds of w
        update volumeFolder without registering applications
        delay 2
        close w
    end tell
    if cs is missing value then
        log "content area: not measured (accessibility unavailable)"
    else
        log "content area: " & (item 1 of cs) & " x " & (item 2 of cs)
    end if
    log "window bounds: " & (item 1 of finalBounds) & ", " & (item 2 of finalBounds) & ", " & (item 3 of finalBounds) & ", " & (item 4 of finalBounds)
end run
APPLESCRIPT

# 6. Make sure Finder wrote the .DS_Store.
sync
for _ in $(seq 1 20); do
    if [[ -s "$mount_point/.DS_Store" ]]; then
        break
    fi
    sleep 0.5
done
if [[ ! -s "$mount_point/.DS_Store" ]]; then
    echo "Finder did not write .DS_Store" >&2
    exit 1
fi
sleep 1
sync

# 6. Volume icon: the app icon, with the custom-icon bit set on the volume root.
#    Done after the Finder layout: "update ... without registering applications" makes Finder
#    delete .VolumeIcon.icns and clear the custom-icon bit if they are set beforehand.
icon_source="$mount_point/Glass Solitaire.app/Contents/Resources/AppIcon.icns"
if [[ -f "$icon_source" ]]; then
    cp "$icon_source" "$mount_point/.VolumeIcon.icns"
    setfile="$(xcrun -f SetFile 2>/dev/null || true)"
    if [[ ! -x "$setfile" && -x /usr/bin/SetFile ]]; then
        setfile=/usr/bin/SetFile
    fi
    if [[ -x "$setfile" ]]; then
        "$setfile" -a C "$mount_point"
        "$setfile" -a V "$mount_point/.VolumeIcon.icns" || true
    else
        swift - "$mount_point" <<'SWIFT'
import AppKit
let path = CommandLine.arguments[1]
guard let icon = NSImage(contentsOfFile: path + "/.VolumeIcon.icns"),
      NSWorkspace.shared.setIcon(icon, forFile: path, options: []) else { exit(1) }
SWIFT
    fi
else
    echo "Warning: AppIcon.icns not found; the volume keeps the default disk icon." >&2
fi

sync
hdiutil detach "$attached_device" -quiet
attached_device=""

# 7. Compressed read-only image.
mkdir -p "$(dirname "$output")"
rm -f "$output"
hdiutil convert "$rw_image" -format UDZO -imagekey zlib-level=9 -ov -o "$output" >/dev/null

# 8. Optional signing and notarization.
identity="${CODESIGN_IDENTITY:-}"
if [[ -n "$identity" && "$identity" != "-" ]]; then
    codesign --force --timestamp --sign "$identity" "$output"
    codesign --verify --verbose=2 "$output"
    notary_profile="${NOTARY_PROFILE:-${NOTARY_KEYCHAIN_PROFILE:-}}"
    if [[ -n "$notary_profile" ]]; then
        xcrun notarytool submit "$output" --keychain-profile "$notary_profile" --wait
        xcrun stapler staple "$output"
        xcrun stapler validate "$output"
    fi
fi

echo "Built $output"
