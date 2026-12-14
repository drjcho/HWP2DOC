// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The counting rule of `textPos`. Section 5 and section 6.2.
///
/// `textPos` in a cached line segment counts UTF 16 code units. Text counts
/// its code units, an inline control counts 8 and a tab or a line break
/// counts 1. Milestone 4 depends on this rule, so it lives in one place and
/// is tested against the fixtures.
public enum TextPosition {
    /// The number of code units an inline control occupies.
    public static let controlWidth = 8

    /// The number of code units a tab or a line break occupies.
    public static let breakWidth = 1

    /// The position of the text in UTF 16 code units.
    public static func count(text: String) -> Int {
        text.utf16.count
    }

    /// The position of an inline control.
    public static func count(control: Bool) -> Int {
        control ? controlWidth : 0
    }

    /// The position of a tab or a line break.
    public static func count(tab: Bool) -> Int {
        tab ? breakWidth : 0
    }
}
