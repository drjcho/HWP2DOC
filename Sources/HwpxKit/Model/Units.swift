// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The unit types the HWPX format uses and their conversion. Section 5.
///
/// HWPX measures in HWP units, where 1 HWP unit is 1/7200 inch. The model
/// keeps the original value and converts to points on demand, so a writer can
/// round-trip the exact number the document used.
public enum Unit: Equatable, Hashable, Sendable {
    /// A length in HWP units, 1/7200 inch.
    case hwp(Int)
    /// A length in points, 1/72 inch.
    case points(Double)
    /// A length in twips, 1/1440 inch.
    case twips(Int)
    /// A length in millimeters.
    case millimeters(Double)
    /// A length in inches.
    case inches(Double)

    /// The value in HWP units.
    public var hwpUnits: Int {
        switch self {
        case .hwp(let value):
            return value
        case .points(let value):
            return Int((value * 7200.0 / 72.0).rounded())
        case .twips(let value):
            return Int((Double(value) * 7200.0 / 1440.0).rounded())
        case .millimeters(let value):
            return Int((value * 7200.0 / 25.4).rounded())
        case .inches(let value):
            return Int((value * 7200.0).rounded())
        }
    }

    /// The value in points, 1/72 inch.
    public var points: Double {
        switch self {
        case .hwp(let value):
            return Double(value) * 72.0 / 7200.0
        case .points(let value):
            return value
        case .twips(let value):
            return Double(value) * 72.0 / 1440.0
        case .millimeters(let value):
            return value * 72.0 / 25.4
        case .inches(let value):
            return value * 72.0
        }
    }

    /// The value in millimeters.
    public var millimeters: Double {
        points * 25.4 / 72.0
    }

    /// The value in twips, 1/1440 inch.
    public var twips: Int {
        Int((points * 1440.0 / 72.0).rounded())
    }
}

/// The orientation of a page. Section 5, the landscape attribute.
public enum PageOrientation: String, Equatable, Sendable {
    case portrait
    case landscape
}

/// A rectangle in HWP units, used for floating objects.
public struct Frame: Equatable, Sendable {
    /// The horizontal position of the left edge.
    public var x: Unit
    /// The vertical position of the top edge.
    public var y: Unit
    /// The width.
    public var width: Unit
    /// The height.
    public var height: Unit

    public init(x: Unit, y: Unit, width: Unit, height: Unit) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
