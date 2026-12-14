// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The geometry of a page and the page number control. Section 9,
/// pagination.

/// The geometry of a page.
///
/// The content box is the page without its margins. The header and the
/// footer bands are the parts of the margins the header and the footer are
/// laid out in.
struct PageGeometry: Equatable, Sendable {
    /// The size of the page, in points.
    var width: Double
    /// The size of the page, in points.
    var height: Double
    /// The left margin, in points.
    var marginLeft: Double
    /// The right margin, in points.
    var marginRight: Double
    /// The top margin, in points.
    var marginTop: Double
    /// The bottom margin, in points.
    var marginBottom: Double
    /// The distance of the header band from the top edge, in points.
    var headerMargin: Double
    /// The distance of the footer band from the bottom edge, in points.
    var footerMargin: Double
    /// The gutter added to the left margin, in points.
    var gutter: Double

    init(
        width: Double,
        height: Double,
        marginLeft: Double = 0,
        marginRight: Double = 0,
        marginTop: Double = 0,
        marginBottom: Double = 0,
        headerMargin: Double = 0,
        footerMargin: Double = 0,
        gutter: Double = 0
    ) {
        self.width = width
        self.height = height
        self.marginLeft = marginLeft
        self.marginRight = marginRight
        self.marginTop = marginTop
        self.marginBottom = marginBottom
        self.headerMargin = headerMargin
        self.footerMargin = footerMargin
        self.gutter = gutter
    }

    /// The geometry of a section, in points.
    init(setup: PageSetup) {
        self.init(
            width: setup.width.points,
            height: setup.height.points,
            marginLeft: setup.marginLeft.points,
            marginRight: setup.marginRight.points,
            marginTop: setup.marginTop.points,
            marginBottom: setup.marginBottom.points,
            headerMargin: setup.headerMargin.points,
            footerMargin: setup.footerMargin.points,
            gutter: setup.gutterMargin.points
        )
    }

    /// The left edge of the content box, in points.
    var contentLeft: Double { marginLeft + gutter }

    /// The right edge of the content box, in points.
    var contentRight: Double { width - marginRight }

    /// The top edge of the content box, in points.
    var contentTop: Double { marginTop }

    /// The bottom edge of the content box, in points.
    var contentBottom: Double { height - marginBottom }

    /// The width of the content box, in points.
    var contentWidth: Double { contentRight - contentLeft }

    /// The height of the content box, in points.
    var contentHeight: Double { contentBottom - contentTop }

    /// The band the header is laid out in, in points.
    ///
    /// The band reaches from the top edge of the page down to the top edge
    /// of the content box. It has zero height when the header margin sits
    /// below the top margin.
    var headerBand: (top: Double, bottom: Double) {
        (marginTop - headerMargin, marginTop)
    }

    /// The band the footer is laid out in, in points.
    ///
    /// The band reaches from the bottom edge of the content box down to the
    /// bottom edge of the page. It has zero height when the footer margin
    /// sits above the bottom margin.
    var footerBand: (top: Double, bottom: Double) {
        (height - marginBottom, height - marginBottom + footerMargin)
    }
}

/// The form a page number is written in. Section 9, pagination.
enum PageNumberFormat: String, Equatable, Sendable, CaseIterable {
    /// The plain number, 1, 2, 3.
    case decimal
    /// The upper case roman number, I, II, III.
    case romanUpper
    /// The lower case roman number, i, ii, iii.
    case romanLower
    /// The upper case letter, A, B, C.
    case alphaUpper
    /// The lower case letter, a, b, c.
    case alphaLower

    /// The text of a page number in this form.
    ///
    /// - Parameter number: the number of the page, counted from one.
    func text(for number: Int) -> String {
        switch self {
        case .decimal:
            return String(number)
        case .romanUpper:
            return Self.roman(number).uppercased()
        case .romanLower:
            return Self.roman(number)
        case .alphaUpper:
            return Self.alpha(number).uppercased()
        case .alphaLower:
            return Self.alpha(number).lowercased()
        }
    }

    /// The roman number of a number.
    ///
    /// A number outside the range the roman numerals cover keeps its plain
    /// form: the page numbers of a long document stay readable.
    private static func roman(_ number: Int) -> String {
        guard number > 0, number < 4000 else { return String(number) }
        var remaining = number
        var result = ""
        for (value, numeral) in [
            (1000, "m"), (900, "cm"), (500, "d"), (400, "cd"),
            (100, "c"), (90, "xc"), (50, "l"), (40, "xl"),
            (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")
        ] {
            while remaining >= value {
                result += numeral
                remaining -= value
            }
        }
        return result
    }

    /// The letter of a number, A to Z and then AA, AB and so on.
    private static func alpha(_ number: Int) -> String {
        guard number > 0 else { return String(number) }
        var remaining = number
        var result = ""
        while remaining > 0 {
            let index = (remaining - 1) % 26
            let scalar = UnicodeScalar(UInt8(65 + index))
            result = String(Character(scalar)) + result
            remaining = (remaining - 1) / 26
        }
        return result
    }
}

/// The character a page number carries on its side.
///
/// The page number control of a document names the character that sits in
/// front of the number, behind it, or on neither side.
enum PageNumberSide: String, Equatable, Sendable, CaseIterable {
    /// No character beside the number.
    case none
    /// The character in front of the number, such as the dash of "- 1 -".
    case leading
    /// The character behind the number.
    case trailing
}

/// Where the page number sits on the page.
enum PageNumberPosition: String, Equatable, Sendable, CaseIterable {
    /// In the top margin, in the header band.
    case header
    /// In the bottom margin, in the footer band.
    case footer
}

/// The page number control of a section.
///
/// The control says where the page number is drawn, in what form the number
/// is written and which character sits beside it. Section 9, pagination.
struct PageNumberControl: Equatable, Sendable {
    /// Where the page number sits.
    var position: PageNumberPosition
    /// The form the number is written in.
    var format: PageNumberFormat
    /// The character that sits beside the number.
    var side: PageNumberSide
    /// The text of the character that sits beside the number.
    var sideText: String

    init(
        position: PageNumberPosition = .footer,
        format: PageNumberFormat = .decimal,
        side: PageNumberSide = .none,
        sideText: String = ""
    ) {
        self.position = position
        self.format = format
        self.side = side
        self.sideText = sideText
    }

    /// The text of a page number, in the form the control names.
    ///
    /// - Parameters:
    ///   - number: the number of the page.
    ///   - sideText: the character that sits beside the number, when the
    ///     control names none of its own.
    func text(for number: Int, sideText: String = "") -> String {
        let number = format.text(for: number)
        let character = self.sideText.isEmpty ? sideText : self.sideText
        switch side {
        case .none:
            return number
        case .leading:
            return character.isEmpty ? number : character + " " + number
        case .trailing:
            return character.isEmpty ? number : number + " " + character
        }
    }
}
