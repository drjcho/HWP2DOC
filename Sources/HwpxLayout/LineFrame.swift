// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The frame of the lines of a paragraph. Section 9, the paragraph rules.
///
/// The frame decides where every line of a paragraph starts and how much
/// room it has. It is the one place that holds the rule, and the breaker
/// and the drawer both read it, so they cannot disagree about the lines of
/// a paragraph.
///
/// The frame of a paragraph is the box the drawer draws it in: the content
/// box of the page for a body paragraph, the box inside the cell for a
/// paragraph of a cell, and the content box of the page for the header and
/// the footer of a section. The frame of the **layout** is not the frame of
/// the drawer, and the width a line is broken to is the width of the frame
/// of the drawer.
///
/// The indents of the paragraph are part of the frame. The first line
/// indent is the **clamped** value: the first line may not start left of
/// the content box, so the first line indent is limited to the left indent,
/// and the left indent is clamped first. The clamped value is read once,
/// when the paragraph is laid out, and it is stored on the laid out
/// paragraph, so every reader of the frame sees the same one.
///
/// The frame is measured from the left edge of its own box. The drawer adds
/// the left edge of the box to the origin of a line, so a frame of the
/// layout and a frame of the drawer are the same frame with a different
/// left edge.
///
struct LineFrame: Equatable, Sendable {
    /// The left indent of the paragraph, in points.
    let indentLeft: Double
    /// The right indent of the paragraph, in points.
    let indentRight: Double
    /// The clamped first line indent of the paragraph, in points.
    ///
    /// A positive value moves the first line to the right of the left
    /// indent. A negative value is a hanging indent: the first line starts
    /// that much left of the left indent, and the lines after the first
    /// start at the left indent.
    let firstIndent: Double
    /// The alignment of the paragraph.
    let alignment: TextAlignment
    /// The width of the box the paragraph is drawn in, in points.
    let width: Double

    /// A frame with the given indents and the given width.
    ///
    /// - Parameters:
    ///   - indentLeft: the left indent of the paragraph, in points.
    ///   - indentRight: the right indent of the paragraph, in points.
    ///   - firstIndent: the clamped first line indent of the paragraph, in
    ///     points.
    ///   - alignment: the alignment of the paragraph.
    ///   - width: the width of the box the paragraph is drawn in, in points.
    init(
        indentLeft: Double,
        indentRight: Double,
        firstIndent: Double,
        alignment: TextAlignment,
        width: Double
    ) {
        self.indentLeft = indentLeft
        self.indentRight = indentRight
        self.firstIndent = firstIndent
        self.alignment = alignment
        self.width = width
    }

    /// The frame of a paragraph that is drawn in a box of the given width,
    /// with the indents of the given properties.
    ///
    /// The first line indent is clamped here, so the frame of a paragraph
    /// and the frame of the same paragraph read by another path are the same
    /// frame.
    ///
    /// - Parameters:
    ///   - properties: the properties of the paragraph.
    ///   - width: the width of the box the paragraph is drawn in, in points.
    /// - Returns: The frame of the paragraph.
    static func frame(properties: ParaProps, width: Double) -> LineFrame {
        let indents = properties.clampedIndents
        return LineFrame(
            indentLeft: Double(indents.left) / 100.0,
            indentRight: Double(indents.right) / 100.0,
            firstIndent: Double(indents.first) / 100.0,
            alignment: properties.alignment,
            width: width
        )
    }

    /// The width of the text of the paragraph.
    var boxWidth: Double { max(0, width - indentLeft - indentRight) }

    /// How far the first line is pulled left of the left indent by a
    /// hanging indent.
    var hanging: Double { max(0, -firstIndent) }

    /// The width the line of the given index is broken to.
    ///
    /// The width is the room of the line in the box of the frame, so the
    /// breaker breaks the line to the width the line is drawn in. The
    /// lines after the first of a hanging paragraph have the whole room of
    /// the box, and the first line has the room of the hanging area too.
    ///
    /// - Parameter index: The number of the line in the paragraph.
    /// - Returns: The width the line is broken to, in points.
    func breakWidth(for index: Int) -> Double {
        room(for: index)
    }

    /// The room the line of the given index has in the box.
    ///
    /// The room is the width of the box of the text of the paragraph, less
    /// the room a first line indent takes away and plus the room a hanging
    /// indent gives: the first line of a hanging paragraph starts left of
    /// the left indent, so it may use that room too. The lines after the
    /// first have the whole room of the box.
    ///
    /// - Parameter index: The number of the line in the paragraph.
    /// - Returns: The room the line has, in points.
    func room(for index: Int) -> Double {
        index == 0
            ? max(0, boxWidth - max(0, firstIndent) + hanging)
            : boxWidth
    }

    /// The x the line of the given index starts at, from the left edge of
    /// the box of the frame.
    ///
    /// The first line starts at the left indent, moved by the first line
    /// indent of the paragraph: to the right when the indent is positive,
    /// and to the left of the left indent when the paragraph hangs its
    /// first line. The lines after the first start at the left indent.
    ///
    /// The offset of the alignment of the paragraph is applied inside the
    /// room of the line, so a right aligned line ends at the right edge of
    /// the box and a centred line is centred in it.
    ///
    /// - Parameters:
    ///   - index: The number of the line in the paragraph.
    ///   - textWidth: The natural width of the text of the line, in points.
    /// - Returns: The x the line starts at, in points.
    func originX(for index: Int, textWidth: Double) -> Double {
        let room = self.room(for: index)
        let start = indentLeft + (index == 0 ? firstIndent : 0)
        switch alignment {
        case .right:
            return start + max(0, room - textWidth)
        case .center:
            return start + max(0, (room - textWidth) / 2)
        case .justify, .distribute, .left:
            return start
        }
    }
}
