#!/bin/sh
# Builds the app into build/Puggle Browser.app, signed for this Mac alone (ad hoc).
set -eu
cd "$(dirname "$0")"

# SwiftUI's macros come with Xcode alone, not with the Command Line Tools.
xcode=/Applications/Xcode.app/Contents/Developer
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "$xcode" ]; then
    export DEVELOPER_DIR="$xcode"
fi

swift build -c release
here=$(pwd)
app="build/Puggle Browser.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/PuggleBrowser" "$app/Contents/MacOS/puggle-browser"
cp Support/Info.plist "$app/Contents/Info.plist"
# actool reads relative paths from somewhere else; these are the ones it means.
xcrun actool "$here/Support/PuggleBrowser.icon" --compile "$here/$app/Contents/Resources" --app-icon PuggleBrowser \
    --platform macosx --minimum-deployment-target 26.0 \
    --output-partial-info-plist "$here/build/icon.plist" --errors --warnings >/dev/null
codesign --force --sign - "$app"
echo "$app"
