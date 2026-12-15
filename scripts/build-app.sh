#!/bin/bash
set -euo pipefail
task_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$task_root"
build_args=(--disable-keychain --disable-netrc -c release)
case "${1:-}" in
    ""|--native) ;;
    --universal) build_args+=(--arch arm64 --arch x86_64) ;;
    *) echo "Usage: $0 [--native|--universal]" >&2; exit 2 ;;
esac
[ "$#" -le 1 ] || exit 2
swift build "${build_args[@]}"
binary_dir="$(swift build "${build_args[@]}" --show-bin-path)"
bundle="$task_root/dist/NahtKey.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "$binary_dir/NahtKey" "$bundle/Contents/MacOS/NahtKey"
# SwiftPM release builds retain a debug map with absolute source/object paths.
# Strip only debug symbols from the shipped copy, then sign the final bundle.
xcrun strip -S "$bundle/Contents/MacOS/NahtKey"
cp "$task_root/LICENSE" "$bundle/Contents/Resources/LICENSE"
cp "$task_root/assets/NahtKeyIcon.png" "$bundle/Contents/Resources/NahtKeyIcon.png"
cp "$task_root/assets/NahtKeyMenuBar.png" "$bundle/Contents/Resources/NahtKeyMenuBar.png"
# Finder's large preview needs the modern icon stack, not only a legacy ICNS.
# actool also renders the ICNS fallback for our macOS 14 deployment target.
icon_output="$task_root/.build/app-icon"
mkdir -p "$icon_output"
xcrun actool "$task_root/assets/NahtKey.icon" \
    --compile "$icon_output" \
    --app-icon NahtKey \
    --target-device mac \
    --platform macosx \
    --minimum-deployment-target 14.0 \
    --bundle-identifier vip.melab.nahtsoft.key \
    --output-partial-info-plist "$icon_output/icon.plist" \
    --output-format human-readable-text --warnings --errors --notices
cp "$icon_output/Assets.car" "$bundle/Contents/Resources/Assets.car"
cp "$icon_output/NahtKey.icns" "$bundle/Contents/Resources/NahtKey.icns"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>NahtKey</string>
<key>CFBundleDisplayName</key><string>NahtKey</string>
<key>CFBundleIdentifier</key><string>vip.melab.nahtsoft.key</string>
<key>CFBundleExecutable</key><string>NahtKey</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.7.4</string>
<key>CFBundleVersion</key><string>25</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHumanReadableCopyright</key><string>NahtKey contributors</string>
</dict></plist>
PLIST
# Merge both CFBundleIconName (Assets.car) and CFBundleIconFile (ICNS) exactly
# as emitted by the compiler, so the two representations stay in sync.
/usr/libexec/PlistBuddy -c "Merge $icon_output/icon.plist" "$bundle/Contents/Info.plist"
signing_identity="${NAHTKEY_SIGN_IDENTITY:-$(git config --local --get nahtkey.signingIdentity || true)}"
signing_identity="${signing_identity:--}"
scripts/embed-sparkle.sh "$bundle" "$signing_identity"
runtime=()
if codesign -dv "$bundle/Contents/Frameworks/Sparkle.framework" 2>&1 | grep -E '^TeamIdentifier=[A-Z0-9]{10}$' >/dev/null; then
    runtime=(--options runtime)
fi
codesign --force ${runtime[@]+"${runtime[@]}"} --timestamp=none --sign "$signing_identity" --identifier vip.melab.nahtsoft.key "$bundle"
codesign --verify --strict --deep --all-architectures "$bundle"
# Package mtime is used by Finder/Spotlight/icon caches. mkdir/ditto alone can
# leave the original 0.1 package date even while every file inside is updated.
touch "$bundle"
if [ "$signing_identity" = "-" ]; then
    printf '%s\n' 'Ad-hoc build: macOS may require granting Accessibility again after the binary changes.'
fi
printf '%s\n' "$bundle"
