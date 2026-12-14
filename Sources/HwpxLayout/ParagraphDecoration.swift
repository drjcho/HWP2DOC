// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The tab stops of a paragraph. Section 9, the paragraph rules.
///
/// A tab in the text moves the text after it to the next tab stop of the
/// paragraph. The stops are the positions of the tab definition of the
/// document, in HWP units.
enum TabStops {
    /// The stops of a tab definition, in points, sorted from the left.
    static func stops(of definition: TabDef?) -> [Double] {
        guard let definition else { return [] }
        return definition.positions
            .map { Double($0) / 100.0 }
            .sorted()
    }

    /// The stop a tab at a position moves to.
    ///
    /// The tab moves to the first stop that is past the position. A tab
    /// that is past the last stop moves to the end of the line, which is
    /// the default stop of every text program.
    ///
    /// - Parameters:
    ///   - stops: the stops of the paragraph, in points.
    ///   - position: the position the tab is at, in points.
    ///   - lineWidth: the width of the line, in points.
    /// - Returns: the position the text after the tab starts at.
    static func destination(
        stops: [Double],
        position: Double,
        lineWidth: Double
    ) -> Double {
        for stop in stops where stop > position {
            return stop
        }
        return max(position, lineWidth)
    }
}

/// The border and the shading of a paragraph. Section 9, the paragraph
/// rules.
///
/// A paragraph border is drawn around the paragraph and the shading is the
/// fill behind it. The border of the paragraph comes from the border fill
/// the paragraph properties name.
enum ParagraphDecoration {
    /// The shading colour of a paragraph, as 0xRRGGBB.
    ///
    /// The fill of the border fill is the shading of the paragraph. A
    /// paragraph with no border fill has no shading.
    static func shading(of fill: BorderFill?) -> Int? {
        fill?.fillColor
    }

    /// The rectangle the border of a paragraph is drawn around.
    ///
    /// The border is drawn around the text of the paragraph, from the left
    /// indent to the right indent, and from the top of the first line to
    /// the bottom of the last one.
    static func borderRect(
        of paragraph: LaidOutParagraph,
        width: Double,
        originY: Double
    ) -> LayoutRect {
        let height = paragraph.height
        return LayoutRect(
            x: paragraph.indentLeft,
            y: originY + paragraph.spaceBefore,
            width: max(0, width - paragraph.indentLeft - paragraph.indentRight),
            height: height
        )
    }
}
