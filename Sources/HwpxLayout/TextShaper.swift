// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The text shaping seam. Section 4, platform seams, and section 9.
///
/// The shaper turns styled text into shaped lines. It knows nothing about
/// drawing and nothing about pages: a canvas draws what the shaper
/// produced.
///
/// The payload of a shaped line is opaque outside the shaper and the canvas
/// that matches it. `CoreTextShaper` and `CoreGraphicsPdfCanvas` are that
/// matched pair; a later Windows port replaces both, and the caller does not
/// change.
protocol TextShaper {
    /// The metrics of a run: the width it takes and how it sits in its
    /// line.
    func measure(_ run: StyledRun) -> RunMetrics

    /// The offsets in a text where a line may break.
    ///
    /// The offsets are the legal positions of the break: at a space for the
    /// scripts set to KEEP_WORD, at any character for BREAK_WORD, with the
    /// Korean punctuation rules at the start and the end of a line.
    func breakCandidates(_ text: StyledText) -> [Int]

    /// Shapes runs into a line of the given width.
    ///
    /// - Parameters:
    ///   - runs: the runs of the line.
    ///   - width: the width the line may take.
    ///   - fit: the rule that fits the line into the width.
    func shape(_ runs: [StyledRun], width: Double, fit: FitRule) -> ShapedLine
}

/// The rule that fits a line into the width it may take.
enum FitRule: Equatable, Sendable {
    /// The line is broken at the legal positions until it fits.
    case breakAtLegalPositions
    /// The line is broken at any character until it fits.
    case breakAnywhere
    /// The line keeps the breaks of the document and is not fitted.
    ///
    /// This is the rule of the replay mode: the document says where the
    /// lines are, and the line is only measured.
    case asDocumented
}

/// The metrics of a run.
struct RunMetrics: Equatable, Sendable {
    /// The width of the run, in points.
    public var advance: Double
    /// The height of the run above the baseline, in points.
    public var ascent: Double
    /// The height of the run below the baseline, in points.
    public var descent: Double

    public init(advance: Double, ascent: Double = 0, descent: Double = 0) {
        self.advance = advance
        self.ascent = ascent
        self.descent = descent
    }

    /// The height of the run, in points.
    public var height: Double {
        ascent + descent
    }
}

/// A run of text with the properties it is drawn with.
///
/// The font, the width ratio and the letter spacing of a run come from the
/// character properties of the script class of the run.
struct StyledRun: Equatable, Sendable {
    /// The text of the run.
    public var text: String
    /// The script class of the run.
    public var script: Script
    /// The character properties of the run.
    public var properties: CharProps

    public init(text: String, script: Script, properties: CharProps) {
        self.text = text
        self.script = script
        self.properties = properties
    }

    /// The size of the font of the run, in points.
    ///
    /// The size of the character properties is in a hundredth of a point.
    public var fontSize: Double {
        Double(properties.height) / 100.0
    }

    /// The name of the font of the run.
    public var fontName: String {
        properties.fonts[script]
            ?? properties.fonts[.latin]
            ?? properties.fonts[.hangul]
            ?? ""
    }

    /// The horizontal scale of the run, from the width ratio of the
    /// properties. One is the natural width.
    public var widthRatio: Double {
        Double(properties.ratios[script] ?? 100) / 100.0
    }

    /// The letter spacing of the run, in points, after every glyph.
    public var letterSpacing: Double {
        fontSize * Double(properties.spacings[script] ?? 0) / 100.0
    }
}

/// A piece of text that a line may break.
struct StyledText: Equatable, Sendable {
    /// The text.
    public var text: String
    /// The break setting of the paragraph the text is in.
    public var breakSetting: String

    public init(text: String, breakSetting: String = "") {
        self.text = text
        self.breakSetting = breakSetting
    }
}

/// A line of shaped runs.
struct ShapedLine: Equatable, Sendable {
    /// The runs of the line, in order.
    public var runs: [ShapedRun]
    /// The width of the line, in points.
    public var width: Double
    /// The height of the line above the baseline, in points.
    public var ascent: Double
    /// The height of the line below the baseline, in points.
    public var descent: Double
    /// The payload the shaper and the canvas that matches it share.
    ///
    /// The value is opaque outside the pair. A canvas that does not know the
    /// payload draws nothing rather than guessing at it.
    public var platformPayload: PlatformPayload?

    public init(
        runs: [ShapedRun] = [],
        width: Double = 0,
        ascent: Double = 0,
        descent: Double = 0,
        platformPayload: PlatformPayload? = nil
    ) {
        self.runs = runs
        self.width = width
        self.ascent = ascent
        self.descent = descent
        self.platformPayload = platformPayload
    }

    /// The height of the line, in points.
    public var height: Double {
        ascent + descent
    }
}

/// The payload a shaper and the canvas that matches it share.
///
/// The payload is opaque outside the pair. The type is a box of a value of
/// any type, so a `ShapedLine` stays `Sendable` and `Equatable` while the
/// value it carries stays out of sight.
///
/// The box carries the name of the type of the value. A canvas asks for
/// the value by that name and not by a cast, because a cast of a value of
/// one Core Foundation type to another is not a safe thing to do: the
/// runtime cannot tell the two apart and the cast reads the wrong fields.
struct PlatformPayload: @unchecked Sendable, Equatable {
    /// The value the payload carries.
    public let value: Any
    /// The name of the type of the value.
    public let typeName: String
    /// The identity of the payload.
    ///
    /// Two payloads are equal when they carry the same value. The identity
    /// is the fallback, so two payloads that carry values that cannot be
    /// compared are equal only when they are the same box.
    private let identity: ObjectIdentifier

    public init<T>(_ value: T) {
        self.value = value
        self.typeName = String(describing: T.self)
        self.identity = ObjectIdentifier(value as AnyObject)
    }

    /// The value as a type the caller expects, or nothing.
    ///
    /// A payload of another platform is not a match, so the caller draws
    /// nothing rather than guessing at it. The name of the type is checked
    /// first: a cast to a Core Foundation type is not safe to make on a
    /// value of another type.
    public func value<T>(as type: T.Type) -> T? {
        guard typeName == String(describing: T.self) else { return nil }
        return value as? T
    }

    /// Two payloads are equal when they carry the same value.
    public static func == (lhs: PlatformPayload, rhs: PlatformPayload) -> Bool {
        lhs.identity == rhs.identity
    }
}

/// A failure of the shaper.
enum ShapeError: Error, Equatable, Sendable {
    /// The font of the run does not exist on the Mac.
    case fontNotAvailable(name: String)
}
