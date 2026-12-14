#!/bin/bash
# Copyright (c) 2026 Academetry. All rights reserved.
# Licensed under the PolyForm Strict License 1.0.0 with an additional
# restriction. See LICENSE.md in the project root.
#
# Removes HWP2DOC from this Mac.
#
#   bash uninstall.sh              remove the app and its settings
#   bash uninstall.sh --fonts      also remove the four Nanum fonts the app
#                                  offered to install in ~/Library/Fonts
#   bash uninstall.sh --dry-run    only list what would be removed
#
# What it removes:
#   - HWP2DOC.app in /Applications and in ~/Applications
#   - the settings of the app (defaults domain ai.academetry.hwp2doc)
#   - its caches, saved window state, HTTP storage and preferences file
#   - its registration with Launch Services and the Finder service
#     "Convert to HWPX"
# Your documents and the files the app converted are never touched.

set -u

BUNDLE_ID="ai.academetry.hwp2doc"
APP_NAME="HWP2DOC.app"
DRY_RUN=0
REMOVE_FONTS=0
for argument in "$@"; do
    case "$argument" in
        --dry-run) DRY_RUN=1 ;;
        --fonts) REMOVE_FONTS=1 ;;
        -h|--help) sed -n '7,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $argument" >&2; exit 2 ;;
    esac
done

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
removed=0

remove() {
    local path="$1"
    [ -e "$path" ] || return 0
    if [ "$DRY_RUN" = 1 ]; then
        echo "would remove: $path"
        return 0
    fi
    if rm -rf "$path" 2>/dev/null; then
        echo "removed: $path"
    else
        echo "removing $path needs your administrator password"
        sudo rm -rf "$path" && echo "removed: $path"
    fi
    removed=$((removed + 1))
}

# Quit the app first, so nothing is written again while it is removed.
if pgrep -x HWP2DOC >/dev/null 2>&1; then
    if [ "$DRY_RUN" = 1 ]; then
        echo "would quit HWP2DOC"
    else
        osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1
        sleep 2
        pkill -x HWP2DOC 2>/dev/null
    fi
fi

for folder in "/Applications" "$HOME/Applications"; do
    app="$folder/$APP_NAME"
    if [ -d "$app" ]; then
        [ "$DRY_RUN" = 1 ] || "$LSREGISTER" -u "$app" >/dev/null 2>&1
        remove "$app"
    fi
done

# The settings live in the defaults domain of the app.
if defaults read "$BUNDLE_ID" >/dev/null 2>&1; then
    if [ "$DRY_RUN" = 1 ]; then
        echo "would delete the settings: defaults domain $BUNDLE_ID"
    else
        defaults delete "$BUNDLE_ID" >/dev/null 2>&1 && echo "deleted the settings: defaults domain $BUNDLE_ID"
    fi
fi

remove "$HOME/Library/Preferences/$BUNDLE_ID.plist"
remove "$HOME/Library/Caches/$BUNDLE_ID"
remove "$HOME/Library/HTTPStorages/$BUNDLE_ID"
remove "$HOME/Library/HTTPStorages/$BUNDLE_ID.binarycookies"
remove "$HOME/Library/Saved Application State/$BUNDLE_ID.savedState"
remove "$HOME/Library/Application Support/HWP2DOC"
remove "$HOME/Library/WebKit/$BUNDLE_ID"

if [ "$REMOVE_FONTS" = 1 ]; then
    # Other apps may use these fonts too; they are only removed when asked.
    for font in NanumGothic.ttf NanumGothicBold.ttf NanumMyeongjo.ttf NanumMyeongjoBold.ttf; do
        remove "$HOME/Library/Fonts/$font"
    done
fi

if [ "$DRY_RUN" = 0 ]; then
    # The Finder forgets the service "Convert to HWPX".
    /System/Library/CoreServices/pbs -flush >/dev/null 2>&1
    /System/Library/CoreServices/pbs -update >/dev/null 2>&1
    killall cfprefsd >/dev/null 2>&1
    echo "HWP2DOC is uninstalled."
    if [ "$REMOVE_FONTS" = 0 ]; then
        echo "The Nanum fonts in ~/Library/Fonts were kept. Run again with --fonts to remove them."
    fi
fi
