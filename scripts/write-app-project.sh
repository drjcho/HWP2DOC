#!/bin/sh
# Copyright (c) 2026 Academetry. All rights reserved.
# Licensed under the PolyForm Strict License 1.0.0 with an additional
# restriction. See LICENSE.md in the project root.
#
# Writes the Xcode project of the app.
#
# The project is written from this script, so the settings of the app are
# in one place and the build checks them, instead of being spread over a
# file that no one reads. The project it writes is committed, so a clone of
# the repository builds with xcodebuild and no other tool.
#
# The script uses the `xcodeproj` tool of Xcode 27, which writes the JSON
# project format. Run it when the project is changed:
#
#     scripts/write-xcodeproj.sh

set -eu

: "${DEVELOPER_DIR:=/Applications/Xcode.app/Contents/Developer}"
export DEVELOPER_DIR

repo_root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repo_root"

XCODEPROJ="$DEVELOPER_DIR/usr/bin/xcodeproj"
project="App/HWP2DOC.xcodeproj"

if [ ! -x "$XCODEPROJ" ]; then
    echo "the xcodeproj tool of Xcode was not found at $XCODEPROJ" >&2
    exit 1
fi

rm -rf "$project"
"$XCODEPROJ" init "$project" >/dev/null

P="--project $project"

# The groups of the project navigator. The paths are relative to the folder
# of the project, which is App.
"$XCODEPROJ" group add $P HWP2DOC --path HWP2DOC >/dev/null
"$XCODEPROJ" group add $P Resources --parent /HWP2DOC --path Resources >/dev/null
"$XCODEPROJ" group add $P en.lproj --parent /HWP2DOC/Resources --path en.lproj >/dev/null
"$XCODEPROJ" group add $P ko.lproj --parent /HWP2DOC/Resources --path ko.lproj >/dev/null
"$XCODEPROJ" group add $P Fonts --path ../Fonts >/dev/null

# The files of the app.
for source in HWP2DOCMain AppDelegate AppController ChoicePanel Panels FirstLaunchPanels SettingsWindow MainMenu Text PDFSupport WindowRegistry UpdatePanel; do
    "$XCODEPROJ" group add-file $P "$source.swift" --group /HWP2DOC >/dev/null
done
"$XCODEPROJ" group add-file $P "en.lproj/Localizable.strings" --group /HWP2DOC/Resources >/dev/null
"$XCODEPROJ" group add-file $P "ko.lproj/Localizable.strings" --group /HWP2DOC/Resources >/dev/null
"$XCODEPROJ" group add-file $P "Info.plist" --group /HWP2DOC/Resources >/dev/null
# The privacy document travels with the app, because the settings window
# opens it from the bundle.
"$XCODEPROJ" group add-file $P "PRIVACY.md" --group /HWP2DOC/Resources >/dev/null
"$XCODEPROJ" group add-file $P "AppIcon.icns" --group /HWP2DOC/Resources >/dev/null
for font in NanumGothic.ttf NanumGothicBold.ttf NanumMyeongjo.ttf NanumMyeongjoBold.ttf; do
    "$XCODEPROJ" group add-file $P "$font" --group /Fonts >/dev/null
done

# The target of the app.
"$XCODEPROJ" target add $P HWP2DOC --product-type application >/dev/null

# The build phases of the target. The sources come first, the frameworks
# second and the resources third.
"$XCODEPROJ" target phase add $P --target HWP2DOC sources >/dev/null
"$XCODEPROJ" target phase add $P --target HWP2DOC frameworks >/dev/null
"$XCODEPROJ" target phase add $P --target HWP2DOC resources >/dev/null

# The local Swift package of the repository holds the libraries of the app,
# so the app and the tests of the repository use the same code. The package
# is added once and every product is linked into the target.
"$XCODEPROJ" pkg add-local $P .. --product Hwp2docApp --target HWP2DOC >/dev/null
"$XCODEPROJ" pkg link $P HwpxKit --package .. --target HWP2DOC >/dev/null
"$XCODEPROJ" pkg link $P HwpxLayout --package .. --target HWP2DOC >/dev/null

# The files that go into the target.
for source in HWP2DOCMain AppDelegate AppController ChoicePanel Panels FirstLaunchPanels SettingsWindow MainMenu Text PDFSupport WindowRegistry UpdatePanel; do
    "$XCODEPROJ" group include $P "$source.swift" --group /HWP2DOC --target HWP2DOC --phase 1 >/dev/null
done
"$XCODEPROJ" group include $P "en.lproj/Localizable.strings" --group /HWP2DOC/Resources --target HWP2DOC --phase 3 >/dev/null
"$XCODEPROJ" group include $P "ko.lproj/Localizable.strings" --group /HWP2DOC/Resources --target HWP2DOC --phase 3 >/dev/null
# The privacy document goes into the bundle, so the settings window can
# open it from the bundle and not from a folder of the disk.
"$XCODEPROJ" group include $P "PRIVACY.md" --group /HWP2DOC/Resources --target HWP2DOC --phase 3 >/dev/null
"$XCODEPROJ" group include $P "AppIcon.icns" --group /HWP2DOC/Resources --target HWP2DOC --phase 3 >/dev/null
for font in NanumGothic.ttf NanumGothicBold.ttf NanumMyeongjo.ttf NanumMyeongjoBold.ttf; do
    "$XCODEPROJ" group include $P "$font" --group /Fonts --target HWP2DOC --phase 3 >/dev/null
done

# The settings of the target. The card fixes these.
"$XCODEPROJ" setting set $P --target HWP2DOC PRODUCT_NAME HWP2DOC >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC PRODUCT_BUNDLE_IDENTIFIER ai.academetry.hwp2doc >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC MARKETING_VERSION 1.0.0 >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC CURRENT_PROJECT_VERSION 1 >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC MACOSX_DEPLOYMENT_TARGET 13.0 >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC INFOPLIST_FILE HWP2DOC/Resources/Info.plist >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC GENERATE_INFOPLIST_FILE NO >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC CODE_SIGN_IDENTITY "-" >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC CODE_SIGN_STYLE Manual >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC ENABLE_HARDENED_RUNTIME YES >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC SWIFT_VERSION 5.0 >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC ENABLE_APP_SANDBOX NO >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC COMBINE_HIDPI_IMAGES YES >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC SWIFT_EMIT_LOC_STRINGS YES >/dev/null
# The PDF output is behind this setting.
"$XCODEPROJ" setting set $P --target HWP2DOC PDF_ENABLED NO >/dev/null
# The update check is off in this build. The setting of the app is off until
# the user turns it on.
"$XCODEPROJ" setting set $P --target HWP2DOC UPDATE_CHECK_ENABLED NO >/dev/null
# The compliance module is off in the published build.
"$XCODEPROJ" setting set $P --target HWP2DOC COMPLIANCE_ENABLED NO >/dev/null
# The condition of each flag is a setting of its own, and it holds the name
# of the condition when the flag is on and holds nothing when it is off.
# The build settings of the app carry the conditions of the flags, so the
# code of a flag is compiled in only when its condition is there.
#
# Xcode cannot write a setting that holds a condition, and a condition on a
# build setting of the project is not one that Xcode evaluates: it knows
# only the conditions of `arch`, `config`, `dialect`, `sdk`, `target` and
# `variant`. So the condition is a setting of its own, written here, and
# the flags are turned on and off by `scripts/set-build-flag.py`.
"$XCODEPROJ" setting set $P --target HWP2DOC PDF_CONDITION "" >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC UPDATE_CHECK_CONDITION "" >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC COMPLIANCE_CONDITION "" >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS \
  '$(PDF_CONDITION) $(UPDATE_CHECK_CONDITION) $(COMPLIANCE_CONDITION)' >/dev/null
# The app is universal: the arm64 of the Macs of today and the x86_64 of
# the older ones. The two are written out and not taken from the machine
# that runs the build, so the build of an Intel Mac is the same as the
# build of a Mac of Apple silicon.
"$XCODEPROJ" setting set-multi $P --target HWP2DOC ARCHS arm64 x86_64 >/dev/null
"$XCODEPROJ" setting set $P --target HWP2DOC ONLY_ACTIVE_ARCH NO >/dev/null

# The settings of the project.
"$XCODEPROJ" setting set $P MACOSX_DEPLOYMENT_TARGET 13.0 >/dev/null
"$XCODEPROJ" setting set $P CODE_SIGN_IDENTITY "-" >/dev/null
"$XCODEPROJ" setting set $P CODE_SIGN_STYLE Manual >/dev/null
"$XCODEPROJ" setting set $P ENABLE_HARDENED_RUNTIME YES >/dev/null
"$XCODEPROJ" setting set $P ALWAYS_SEARCH_USER_PATHS NO >/dev/null
"$XCODEPROJ" setting set $P CLANG_ENABLE_OBJC_ARC YES >/dev/null
"$XCODEPROJ" setting set $P GCC_NO_COMMON_BLOCKS YES >/dev/null

# The PDF code path is compiled out, not switched off at run time.
#
# The condition of the PDF is a setting of its own, and it holds nothing
# unless the flag of the PDF is turned on with
# `scripts/set-build-flag.py`. A build with the flag on carries the
# condition, and the code of the PDF is in the binary. A build without it
# carries no PDF code at all: the button of the choice window is not in
# the binary.
echo "wrote $project"
