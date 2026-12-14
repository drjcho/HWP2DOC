// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One border of a table or a cell. Section 5, border styles.
public struct BorderStyle: Equatable, Sendable {
    /// The side of the table or the cell the border sits on.
    public enum Side: String, Equatable, Sendable {
        case left = "LEFT"
        case right = "RIGHT"
        case top = "TOP"
        case bottom = "BOTTOM"
        case horizontal = "HORIZONTAL"
        case vertical = "VERTICAL"
    }

    /// The side the border sits on.
    public var side: Side
    /// The kind of the line the border uses.
    public var kind: BorderKind
    /// The width of the line, in millimeters.
    public var width: Double
    /// The colour of the line, as 0xRRGGBB.
    public var color: Int

    public init(
        side: Side = .left,
        kind: BorderKind = .none,
        width: Double = 0,
        color: Int = 0x000000
    ) {
        self.side = side
        self.kind = kind
        self.width = width
        self.color = color
    }
}

/// The line kinds a border can use. Section 5, border styles.
public enum BorderKind: String, Equatable, Sendable {
    case none = "NONE"
    case solid = "SOLID"
    case dotted = "DOTTED"
    case dashed = "DASHED"
    case double = "DOUBLE"
    case wave = "WAVE"
    case doubleWave = "DOUBLE_WAVE"
    case dashDot = "DASH_DOT"
    case dashDotDot = "DASH_DOT_DOT"
    case slantDashDot = "SLANT_DASH_DOT"
    case threeDimensionalEmbossed = "THREE_D_EMBOSSED"
    case threeDimensionalEngraved = "THREE_D_ENGRAVED"
    case outerShadow = "OUTER_SHADOW"
}
