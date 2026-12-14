#!/bin/sh
# Copyright (c) 2026 Academetry. All rights reserved.
# Licensed under the PolyForm Strict License 1.0.0 with an additional
# restriction. See LICENSE.md in the project root.
#
# The continuous integration check for this repository. It runs the build and
# every test, and it must pass before a change is integrated into main.
# CI is a local script so it runs the same on any Mac with Xcode.

set -eu

: "${DEVELOPER_DIR:=/Applications/Xcode.app/Contents/Developer}"
export DEVELOPER_DIR

repo_root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$repo_root"

echo "==> swift build"
swift build

echo "==> swift test"
swift test

echo "==> ci ok"
