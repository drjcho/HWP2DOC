# Building HWP2DOC

## What you need

* macOS 14 or later with Xcode 27 or later (the app project uses Xcode's
  JSON project format). The app itself runs on macOS 13 and later.
* Nothing else: no package manager, no third party libraries.

## Build and test the package

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer scripts/ci.sh
```

This runs `swift build` and `swift test`. The command line tool is at
`.build/debug/hwpxconv`; for a release build:

```
swift build -c release
.build/release/hwpxconv --help
```

## Build the app

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project App/HWP2DOC.xcodeproj -scheme HWP2DOC \
  -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath .build/app CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual build
```

The app is at `.build/app/Build/Products/Release/HWP2DOC.app`. The generic
destination builds a universal app (arm64 and x86_64).

## Build the disk image

```
scripts/make-dmg.sh
```

It builds the app and writes `dist/HWP2DOC-<version>.dmg` and its SHA-256
checksum. The image holds the app, a link to Applications, the uninstall
script, the license and a short read me.

To sign with a Developer ID certificate instead of ad hoc:

```
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/make-dmg.sh
```

Then notarize and staple the image:

```
xcrun notarytool submit dist/HWP2DOC-1.1.0.dmg --keychain-profile notary --wait
xcrun stapler staple dist/HWP2DOC-1.1.0.dmg
```

## Build flags

Three parts of the app are compiled in or out by a flag. A flag is turned
on or off with the script, which writes the flag and its compile condition
together:

```
python3 scripts/set-build-flag.py App/HWP2DOC.xcodeproj PDF_ENABLED on
python3 scripts/set-build-flag.py App/HWP2DOC.xcodeproj PDF_ENABLED off
```

| Flag | In the published build | What it turns on |
| --- | --- | --- |
| `PDF_ENABLED` | on | The PDF output |
| `UPDATE_CHECK_ENABLED` | off | A daily check for a newer version |
| `COMPLIANCE_ENABLED` | off | The installation report described in `PRIVACY.md` |

With the last two off the app makes no network request.

## The project file

`App/HWP2DOC.xcodeproj` is written by `scripts/write-app-project.sh`. Change
the script and run it rather than editing the project in Xcode, so the
settings stay in one place.

## The version

The version is `CFBundleShortVersionString` and `CFBundleVersion` in
`App/HWP2DOC/Resources/Info.plist`. Raise both for every release.

## The app icon

`App/HWP2DOC/Resources/AppIcon.icns` is made from
`assets/hwp2doc-app-icon.svg` (the symbol on the rounded tile). To make it
again on a Mac with librsvg (`brew install librsvg`):

```
mkdir -p /tmp/AppIcon.iconset
for s in 16 32 128 256 512; do
  rsvg-convert -w $s assets/hwp2doc-app-icon.svg -o /tmp/AppIcon.iconset/icon_${s}x${s}.png
  rsvg-convert -w $((s*2)) assets/hwp2doc-app-icon.svg -o /tmp/AppIcon.iconset/icon_${s}x${s}@2x.png
done
iconutil -c icns /tmp/AppIcon.iconset -o App/HWP2DOC/Resources/AppIcon.icns
```

## The disk image window and the install guide

`scripts/make-dmg.sh` lays out the window with Finder: the first run asks
whether Terminal may control Finder. Without that permission the image
still works, only without the background. The backgrounds are in
`scripts/dmg` (`background.svg` is the source).

`docs/install/Install Guide.pdf` is copied into the image when it exists.
It is built from the screenshots in `docs/install` by
`docs/install/build-guide.py` (Python 3 and Google Chrome for the PDF).
