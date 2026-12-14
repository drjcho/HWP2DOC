#!/bin/bash
# Copyright (c) 2026 Academetry. All rights reserved.
# Licensed under the PolyForm Strict License 1.0.0 with an additional
# restriction. See LICENSE.md in the project root.
#
# Builds the release app and packs it into a disk image for distribution.
#
#   scripts/make-dmg.sh
#
# The image opens as a window with a background that shows where to drag
# the app. It holds HWP2DOC.app, a link to /Applications, the install
# guide, the uninstall script, the license and a short read me. It is written to
# dist/HWP2DOC-<version>.dmg with a SHA-256 checksum next to it.
#
# The app is signed ad hoc. To sign it with a Developer ID and notarize it,
# set SIGN_IDENTITY to the name of the certificate before running.

set -eu

: "${DEVELOPER_DIR:=/Applications/Xcode.app/Contents/Developer}"
export DEVELOPER_DIR
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

repo_root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repo_root"

derived="$repo_root/.build/dmg-derived"
stage="$repo_root/.build/dmg-stage"
rm -rf "$derived" "$stage"

echo "==> building the release app"
xcodebuild -project App/HWP2DOC.xcodeproj -scheme HWP2DOC -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    CODE_SIGN_IDENTITY="$SIGN_IDENTITY" CODE_SIGN_STYLE=Manual build >/dev/null

app="$derived/Build/Products/Release/HWP2DOC.app"
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$app/Contents/Info.plist")
echo "==> HWP2DOC $version, $(lipo -archs "$app/Contents/MacOS/HWP2DOC")"

mkdir -p "$stage/.background" dist
ditto "$app" "$stage/HWP2DOC.app"
ln -s /Applications "$stage/Applications"
cp scripts/uninstall.sh "$stage/Uninstall HWP2DOC.command"
chmod +x "$stage/Uninstall HWP2DOC.command"
cp LICENSE.md "$stage/LICENSE.md"
if [ -f "docs/install/Install Guide.pdf" ]; then
    cp "docs/install/Install Guide.pdf" "$stage/Install Guide.pdf"
fi
# The window background, at 1x and 2x in one file so it is sharp on Retina.
# It points to the install guide only when the guide is in the image.
if [ -f "$stage/Install Guide.pdf" ]; then bg=background; else bg=background-noguide; fi
tiffutil -cathidpicheck "scripts/dmg/$bg.png" "scripts/dmg/$bg@2x.png" \
    -out "$stage/.background/background.tiff" >/dev/null
cat > "$stage/READ ME.txt" <<TEXT
HWP2DOC $version

Install
1. Drag HWP2DOC onto the Applications folder in this window.
2. Open Applications and double click HWP2DOC. The app is signed but not
   notarized by Apple, so macOS stops it the first time:
   a. Click Done in the message.
   b. Open System Settings, then Privacy & Security.
   c. Scroll down to Security and click Open Anyway next to
      "HWP2DOC was blocked", then confirm with your password.
   macOS asks only once. Install Guide.pdf shows every step with pictures.

Use
* Double click a .hwp or .hwpx file, or drop it on the app, to get a
  Word file next to it.
* Right click a .docx in Finder and choose Convert to HWPX (under
  Services or Quick Actions) to get an HWPX file next to it.

Remove
Double click "Uninstall HWP2DOC.command".

Project page: https://github.com/drjcho/HWP2DOC
TEXT

volname="HWP2DOC $version"
rw="$repo_root/.build/dmg-rw.dmg"
dmg="dist/HWP2DOC-$version.dmg"
rm -f "$rw" "$dmg"

echo "==> laying out the window"
hdiutil create -volname "$volname" -srcfolder "$stage" -fs HFS+ -format UDRW -ov "$rw" >/dev/null
device=$(hdiutil attach -readwrite -noverify -noautoopen "$rw" | awk '/Apple_HFS/ {print $1}')
mount="/Volumes/$volname"
sleep 1
# Finder writes the layout into the .DS_Store of the image. Without
# permission to control Finder the image still works, only plainer.
/usr/bin/osascript <<APPLESCRIPT || echo "    (Finder layout skipped)"
tell application "Finder"
  tell disk "$volname"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 648}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 80
    set text size of opts to 12
    set background picture of opts to file ".background:background.tiff"
    set position of item "HWP2DOC.app" of container window to {170, 150}
    set position of item "Applications" of container window to {470, 150}
    if exists item "Install Guide.pdf" of container window then
      set position of item "Install Guide.pdf" of container window to {110, 400}
      set position of item "READ ME.txt" of container window to {250, 400}
      set position of item "Uninstall HWP2DOC.command" of container window to {390, 400}
      set position of item "LICENSE.md" of container window to {530, 400}
    else
      set position of item "READ ME.txt" of container window to {170, 400}
      set position of item "Uninstall HWP2DOC.command" of container window to {320, 400}
      set position of item "LICENSE.md" of container window to {470, 400}
    end if
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
SetFile -a C "$mount" 2>/dev/null || true
cp App/HWP2DOC/Resources/AppIcon.icns "$mount/.VolumeIcon.icns" && SetFile -a C "$mount" 2>/dev/null || true
sync
hdiutil detach "$device" -quiet || hdiutil detach "$device" -force -quiet

echo "==> packing $dmg"
hdiutil convert "$rw" -format UDZO -imagekey zlib-level=9 -o "$dmg" >/dev/null
rm -f "$rw"
shasum -a 256 "$dmg" | tee "$dmg.sha256"
rm -rf "$stage"
echo "==> done"
