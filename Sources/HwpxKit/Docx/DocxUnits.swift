// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The unit conversions of section 7, in one place.
///
/// Every conversion of the DOCX writer goes through this type, so the numbers
/// can be checked against the table of the specification in one file.
public enum DocxUnits {
    /// HWP units to twips, 1/1440 inch. Section 7: `hwp / 5`.
    public static func twips(fromHwp hwp: Int) -> Int {
        Int((Double(hwp) / 5.0).rounded())
    }

    /// HWP units to EMU, for drawings. Section 7: `hwp * 127`.
    public static func emu(fromHwp hwp: Int) -> Int {
        hwp * 127
    }

    /// The character height in 1/100 pt to half points. Section 7:
    /// `height / 50`.
    public static func halfPoints(fromHeight height: Int) -> Int {
        height / 50
    }

    /// The character width percent to the DOCX percent, clamped to 1 through
    /// 600. Section 7.
    public static func widthPercent(fromRatio ratio: Int) -> Int {
        min(600, max(1, ratio))
    }

    /// The letter spacing in twips. Section 7: `height * pct / 500`.
    public static func letterSpacingTwips(height: Int, percent: Int) -> Int {
        Int((Double(height) * Double(percent) / 500.0).rounded())
    }

    /// The border width in eighths of a point. Section 7:
    /// `mm * 2.83465 * 8`, rounded, minimum 2.
    public static func borderEighthPoints(millimeters: Double) -> Int {
        let value = Int((millimeters * 2.83465 * 8.0).rounded())
        return max(2, value)
    }

    /// The line spacing in twips. Section 7:
    /// `maxHeightInParagraph * pct / 500`.
    public static func lineSpacingTwips(maxHeight: Int, percent: Int) -> Int {
        Int((Double(maxHeight) * Double(percent) / 500.0).rounded())
    }

    /// The points per inch used by the border width conversion.
    public static let pointsPerInch = 2.83465
}
