// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The mode a paragraph was laid out in. Section 9.
///
/// The replay mode uses the line breaks the document carries in its cached
/// line segments. The reflow mode breaks the lines again, and is the
/// fallback when the segments are missing or do not fit.
enum LayoutMode: String, Equatable, Sendable {
    /// The lines of the paragraph are the lines of the cached segments.
    case replay
    /// The lines of the paragraph were broken again.
    case reflow
}

/// A paragraph that has been laid out.
struct LaidOutParagraph: Equatable, Sendable {
    /// The lines of the paragraph.
    public var lines: [LaidOutLine]
    /// The alignment of the paragraph.
    public var alignment: TextAlignment
    /// The indent on the left.
    public var indentLeft: Double
    /// The indent on the right.
    public var indentRight: Double
    /// The indent of the first line.
    public var indentFirstLine: Double
    /// The space above the paragraph.
    public var spaceBefore: Double
    /// The space below the paragraph.
    public var spaceAfter: Double
    /// The properties the paragraph was laid out with.
    public var properties: ParaProps
    /// The mode the paragraph was laid out in.
    ///
    /// The replay mode is the preferred path of section 9, and the reflow
    /// mode is the fallback.
    public var mode: LayoutMode
    /// The step the fitting of the lines ended on.
    ///
    /// A paragraph in the reflow mode has no step: it was never fitted.
    public var fit: ReplayLayout.FitStep?

    public init(
        lines: [LaidOutLine],
        alignment: TextAlignment,
        indentLeft: Double,
        indentRight: Double,
        indentFirstLine: Double,
        spaceBefore: Double,
        spaceAfter: Double,
        properties: ParaProps,
        mode: LayoutMode = .reflow,
        fit: ReplayLayout.FitStep? = nil
    ) {
        self.lines = lines
        self.alignment = alignment
        self.indentLeft = indentLeft
        self.indentRight = indentRight
        self.indentFirstLine = indentFirstLine
        self.spaceBefore = spaceBefore
        self.spaceAfter = spaceAfter
        self.properties = properties
        self.mode = mode
        self.fit = fit
    }

    /// The text of the paragraph.
    ///
    /// The runs of a line are split by their script class, so the text of
    /// the paragraph is the text of its lines joined.
    public var text: String {
        lines.flatMap { $0.runs }.map { $0.run.text }.joined()
    }

    /// The height of the paragraph, without the space above and below it.
    public var height: Double {
        lines.reduce(0.0) { $0 + $1.height }
    }

    /// The height of the paragraph with the space above and below it.
    public var totalHeight: Double {
        height + spaceBefore + spaceAfter
    }
}

/// A run of a line with the place it sits at.
struct PositionedRun: Equatable, Sendable {
    /// The run.
    public var run: StyledRun
    /// The place the run starts at.
    public var origin: LayoutPoint
    /// The width the run takes.
    public var width: Double

    public init(run: StyledRun, origin: LayoutPoint, width: Double) {
        self.run = run
        self.origin = origin
        self.width = width
    }
}

/// One line of a laid out paragraph.
struct LaidOutLine: Equatable, Sendable {
    /// The runs of the line, with the places they sit at.
    public var runs: [PositionedRun]
    /// The place the line starts at.
    public var origin: LayoutPoint
    /// The width the text of the line takes.
    public var width: Double
    /// The height of the line.
    public var height: Double
    /// The distance from the top of the line to the baseline.
    public var baseline: Double
    /// The number of the line in the paragraph.
    public var lineIndex: Int

    public init(
        runs: [PositionedRun],
        origin: LayoutPoint,
        width: Double,
        height: Double,
        baseline: Double,
        lineIndex: Int
    ) {
        self.runs = runs
        self.origin = origin
        self.width = width
        self.height = height
        self.baseline = baseline
        self.lineIndex = lineIndex
    }
}
