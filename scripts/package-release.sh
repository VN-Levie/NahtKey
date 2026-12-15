#!/bin/bash
set -euo pipefail
task_root="$(cd "$(dirname "$0")/.." && pwd)"
bundle="$task_root/dist/NahtKey.app"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$bundle/Contents/Info.plist")"
architecture="$(lipo -archs "$bundle/Contents/MacOS/NahtKey")"
case "$architecture" in
    arm64) variant=arm64 ;;
    "arm64 x86_64"|"x86_64 arm64") variant=universal ;;
    *) echo "Unexpected architecture: $architecture" >&2; exit 2 ;;
esac
codesign --verify --strict --deep --all-architectures "$bundle"
# Refuse an unstripped build without printing any developer-specific paths.
if LC_ALL=C grep -a -E '/Users/|/home/|/private/var/folders/|/var/folders/' "$bundle/Contents/MacOS/NahtKey" >/dev/null; then
    printf '%s\n' 'The executable contains local build paths. Rebuild with scripts/build-app.sh before packaging.' >&2
    exit 2
fi
archive="NahtKey-${version}-macos-${variant}.zip"
# Bundle resources and its signature are normal files; omit filesystem metadata.
ditto -c -k --norsrc --noqtn --keepParent "$bundle" "$task_root/dist/$archive"
cd "$task_root/dist"
shasum -a 256 "$archive" > "$archive.sha256"
printf '%s\n' "$task_root/dist/$archive" "$task_root/dist/$archive.sha256"
"$task_root/scripts/sign-appcast.sh" "$task_root/dist/$archive"
