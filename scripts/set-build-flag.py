#!/usr/bin/env python3
# Copyright (c) 2026 Academetry. All rights reserved.
# Licensed under the PolyForm Strict License 1.0.0 with an additional
# restriction. See LICENSE.md in the project root.

"""Turns a build flag of the app on or off.

A build flag of the app is a pair of build settings:

- the flag itself, `PDF_ENABLED`, which is `YES` or `NO`. The
  `Info.plist` of the bundle reads it, so the app knows at run time
  whether the code of the flag is in the build.

- the condition of the flag, `PDF_CONDITION`, which holds the name of
  the condition or holds nothing. The build settings of the app carry
  `SWIFT_ACTIVE_COMPILATION_CONDITIONS` as a list of the conditions of
  the flags, so the code of the flag is compiled in only when the
  condition holds the name.

The two settings are written together, so the name of the condition
cannot drift from the name of the flag: the condition of a flag is
always the name of the flag.

Xcode cannot write a setting that holds a condition, and the condition
of a build setting of the project is not one that Xcode evaluates: it
knows only the conditions of `arch`, `config`, `dialect`, `sdk`,
`target` and `variant`. So the condition is written here, as a setting
of its own that the build settings refer to.

    usage: set-build-flag.py <project> <flag> on|off

The project is the folder of the project or the file of the project.
"""

import os
import sys

# The flags of the app and the condition of each of them.
FLAGS = [
    "PDF_ENABLED",
    "UPDATE_CHECK_ENABLED",
    "COMPLIANCE_ENABLED",
]


def condition_name(flag: str) -> str:
    """The name of the condition of a flag.

    The name of the condition is the name of the flag, so the two
    cannot drift apart.
    """
    return flag[: -len("_ENABLED")] + "_CONDITION"


def setting_line(name: str, value: str) -> str:
    """The line of a build setting in the project file."""
    return f'        "{name}": "{value}",'


def find_target_settings(text: str) -> tuple[int, int]:
    """Finds the block of the build settings of the target.

    The block is the one that holds the bundle identifier of the app, so
    the settings land in the target and not in the project. The
    returned pair is the offset of the first character of the block and
    the offset of its closing brace.
    """
    marker = '"PRODUCT_BUNDLE_IDENTIFIER": "ai.academetry.hwp2doc",'
    index = text.find(marker)
    if index < 0:
        raise ValueError("the settings of the target were not found")

    open_index = text.rfind('"build-settings": {', 0, index)
    if open_index < 0:
        raise ValueError("the block of the settings of the target was not found")
    start = text.find("{", open_index)

    depth = 0
    for position in range(start, len(text)):
        char = text[position]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index, position
    raise ValueError("the end of the settings of the target was not found")


def write_setting(text: str, name: str, value: str) -> str:
    """Writes a build setting of the target, or changes its value.

    The setting is written where the settings of the target are, in the
    place of the old line of the setting when it is there already.
    """
    old = setting_line(name, "")
    # The old line may hold any value, so it is found by its name.
    for line in text.split("\n"):
        stripped = line.strip()
        if stripped.startswith(f'"{name}":'):
            old = line + "\n"
            break

    new = setting_line(name, value) + "\n"
    if old in text:
        return text.replace(old, new, 1)

    index, end = find_target_settings(text)
    line_end = text.find("\n", end)
    if line_end < 0:
        raise ValueError("the end of the line of the settings was not found")
    return text[: line_end + 1] + new + text[line_end + 1 :]


def main() -> int:
    if len(sys.argv) != 4:
        print(
            "usage: set-build-flag.py <project> <flag> on|off",
            file=sys.stderr,
        )
        return 2

    path = sys.argv[1]
    flag = sys.argv[2]
    state = sys.argv[3]

    if flag not in FLAGS:
        print(f"the flag {flag} is not a flag of the app", file=sys.stderr)
        return 2
    if state not in ("on", "off"):
        print("the state is on or off", file=sys.stderr)
        return 2

    # The project is a folder, and the file of the project is in it.
    if os.path.isdir(path):
        path = os.path.join(path, "project.xcproj")

    with open(path, encoding="utf-8") as handle:
        text = handle.read()

    # The flag is `YES` or `NO` for the `Info.plist` of the bundle, and
    # the condition of the flag holds the name of the condition when the
    # flag is on and holds nothing when it is off.
    text = write_setting(text, flag, "YES" if state == "on" else "NO")
    text = write_setting(
        text, condition_name(flag), flag if state == "on" else ""
    )

    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text)

    print(f"{flag} is {state}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
