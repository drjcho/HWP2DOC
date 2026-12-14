// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The run of text with one formatting. Section 6.3.
public struct Run: Equatable, Sendable {
    /// The text of the run.
    public var text: String
    /// The character properties the run uses.
    public var charProps: CharProps
    /// The name of the font face for each script.
    public var fonts: [Script: String]
    /// The character width for each script, in percent.
    public var ratios: [Script: Int]
    /// The letter spacing for each script, in percent of the font size.
    public var spacings: [Script: Int]
    /// The relative size for each script, in percent.
    public var relativeSizes: [Script: Int]
    /// The vertical offset for each script, in 1/100 pt.
    public var offsets: [Script: Int]

    public init(
        text: String,
        charProps: CharProps = CharProps(id: 0),
        fonts: [Script: String] = [:],
        ratios: [Script: Int] = [:],
        spacings: [Script: Int] = [:],
        relativeSizes: [Script: Int] = [:],
        offsets: [Script: Int] = [:]
    ) {
        self.text = text
        self.charProps = charProps
        self.fonts = fonts
        self.ratios = ratios
        self.spacings = spacings
        self.relativeSizes = relativeSizes
        self.offsets = offsets
    }

    /// The font name for a script, falling back to the latin face.
    public func font(for script: Script) -> String {
        fonts[script] ?? fonts[.latin] ?? ""
    }

    /// The highlight colour of the run, when it has one.
    public var highlightColor: Int? {
        charProps.shadeColor
    }
}

/// The paragraph level formatting. Section 6.3.
public struct ParagraphProperties: Equatable, Sendable {
    /// The paragraph properties the paragraph uses.
    public var paraProps: ParaProps
    /// The name of the style the paragraph uses.
    public var styleName: String?
    /// The identifier of the style the paragraph uses.
    public var styleID: Int?

    public init(
        paraProps: ParaProps = ParaProps(id: 0),
        styleName: String? = nil,
        styleID: Int? = nil
    ) {
        self.paraProps = paraProps
        self.styleName = styleName
        self.styleID = styleID
    }
}

/// The alignment of a line of text.
public enum TextAlignment: String, Equatable, Sendable {
    case justify
    case left
    case right
    case center
    case distribute
}
