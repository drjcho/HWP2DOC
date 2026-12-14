// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The geometry assertions of the engine. Section 9.
///
/// The engine says that no text is drawn outside the box it belongs to: the
/// box of its cell in a table, and the content box of its page. The
/// assertion runs in a debug build, so a mistake of the layout stops the
/// build that has it.
///
/// A line that is too wide is a mistake of the engine, and the assertion
/// says so. A line that is too tall is a document that asks for it: the
/// report says so, and the writing goes on.
///
/// The check is a value and not a bare `assert`, so a test can hold the
/// failure of a case and read it, instead of only crashing.

/// What did not fit.
enum GeometryFailureKind: Equatable, Sendable {
    /// The text reaches out of its box to the side: the line starts left of
    /// the box, or it is too wide for it. The engine made a mistake.
    case sideways
    /// The line does not fit in the height of its box: it hangs over the top
    /// of the box or over its bottom. The document asks for it.
    case vertical
}

/// The failure of a geometry check.
struct GeometryFailure: Equatable, Sendable {
    /// What did not fit.
    var kind: GeometryFailureKind
    /// The name of the thing that does not fit.
    var name: String
    /// The box the thing has to stay in.
    var box: LayoutRect
    /// The place the thing sits at.
    var place: LayoutPoint
    /// The width the thing takes.
    var width: Double
    /// The height the thing takes.
    var height: Double

    /// The message of the failure.
    ///
    /// The message names the thing and the box, so the reader of the crash
    /// knows what did not fit and where it had to fit.
    var message: String {
        switch kind {
        case .sideways:
            return "The text of \(name) is drawn outside its box: the line at (\(place.x), \(place.y)) "
                + "takes \(width) points and does not fit in the box at (\(box.x), \(box.y)) "
                + "of \(box.width) by \(box.height) points."
        case .vertical:
            return "The line of \(name) at (\(place.x), \(place.y)) is \(height) points tall "
                + "and does not fit in the box at (\(box.x), \(box.y)) "
                + "of \(box.width) by \(box.height) points."
        }
    }
}

/// The warnings the drawing of the pages produced.
///
/// The drawer draws the pages and hands the warnings back to the renderer,
/// which puts them into the report of the conversion. The collector is a
/// reference type, so the drawer can fill it from the inside of its own
/// methods.
final class GeometryWarnings {
    /// The warnings.
    private(set) var failures: [GeometryFailure] = []

    /// Adds a warning.
    func add(_ failure: GeometryFailure) {
        failures.append(failure)
    }
}

/// The geometry checks of the engine.
enum GeometryCheck {
    /// The failure of a line that does not fit in a box, or nothing when it
    /// fits.
    ///
    /// - Parameters:
    ///   - line: the line of text.
    ///   - box: the box the line has to stay in.
    ///   - name: the name of the paragraph or of the cell the line is in.
    /// - Returns: the failure, or nothing when the line fits.
    static func failure(
        of line: LaidOutLine,
        in box: LayoutRect,
        name: String
    ) -> GeometryFailure? {
        guard let right = rightEdge(of: line) else { return nil }
        guard right > box.maxX + 0.5 else { return nil }
        return GeometryFailure(
            kind: .sideways,
            name: name,
            box: box,
            place: line.origin,
            width: right,
            height: line.height
        )
    }

    /// The right edge of the text of a line, in points.
    ///
    /// A space at the end of a line hangs at the end of it, the way it
    /// hangs at the end of a line of text in Word: the space may reach
    /// past the right edge of the box the text is in. The space is not
    /// text that has to stay in the box, so the edge of the text of the
    /// line is the edge of the last run that is not a space.
    ///
    /// - Parameter line: the line of text.
    /// - Returns: The right edge of the text of the line, or nothing when
    ///   the line has no runs.
    static func rightEdge(of line: LaidOutLine) -> Double? {
        var index = line.runs.count - 1
        while index >= 0, isSpace(line.runs[index].run.text) {
            index -= 1
        }
        guard index >= 0 else { return nil }
        let run = line.runs[index]
        return run.origin.x + run.width
    }

    /// Whether a text is a space.
    private static func isSpace(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { ScriptClassifier.isSpace($0) }
    }

    /// The failure of a line that reaches past the content box of its page.
    ///
    /// - Parameters:
    ///   - line: the line of text.
    ///   - geometry: the geometry of the page.
    ///   - name: the name of the paragraph the line is in.
    /// - Returns: the failure, or nothing when the line stays in the box.
    static func failure(
        of line: LaidOutLine,
        on geometry: PageGeometry,
        name: String
    ) -> GeometryFailure? {
        let area = geometry.contentBox
        // A line that is not placed on a page stands at the top of the
        // content box, so its own place is the place it is checked at.
        let box = LayoutRect(
            x: line.origin.x,
            y: area.y,
            width: line.width,
            height: line.height
        )
        return failure(of: line, at: line.origin, in: box, in: area, name: name)
    }

    /// The failure of a line that does not stay in the box it has to stay in.
    ///
    /// The line of text is placed on the page at `origin`: the x of the
    /// origin of the line, and the y of the baseline. The runs of the line
    /// carry the places they sit at, relative to the origin of the line, so
    /// the place of the text on the page is the origin of the line plus the
    /// place of the run in the line.
    ///
    /// The box of the line carries the column of the text and the vertical
    /// extent of the line: the top of the box is the top of the line and the
    /// bottom of the box is the bottom of it.
    ///
    /// - Parameters:
    ///   - line: the line of text.
    ///   - origin: the place the line sits at on the page.
    ///   - box: the box of the line: the column of the text, and the top and
    ///     the bottom of the line.
    ///   - area: the box the line has to stay in: the content box of the page
    ///     for the content of the page, the page itself for the header and
    ///     the footer, which are laid out in the margins of the page.
    ///   - name: the name of the paragraph or of the cell the line is in.
    /// - Returns: the failure, or nothing when the line stays in the box.
    static func failure(
        of line: LaidOutLine,
        at origin: LayoutPoint,
        in box: LayoutRect,
        in area: LayoutRect,
        name: String
    ) -> GeometryFailure? {
        guard let first = line.runs.first else { return nil }
        // The place of the text on the page. The runs sit at their place
        // relative to the origin of the line.
        let left = origin.x + (first.origin.x - line.origin.x)
        let right = origin.x + (rightEdge(of: line).map { $0 - line.origin.x } ?? 0)
        // The text starts left of the box, or it is too wide for it.
        if left < area.x - 0.5 || right > area.maxX + 0.5 {
            return GeometryFailure(
                kind: .sideways,
                name: name,
                box: area,
                place: LayoutPoint(x: left, y: origin.y),
                width: right - left,
                height: box.height
            )
        }
        // The line hangs over the top of the box or over its bottom.
        if box.y < area.y - 0.5 || box.maxY > area.maxY + 0.5 {
            return GeometryFailure(
                kind: .vertical,
                name: name,
                box: area,
                place: LayoutPoint(x: left, y: box.y),
                width: right - left,
                height: box.height
            )
        }
        return nil
    }

    /// The failure of a box that reaches past the content box of its page.
    ///
    /// A box holds a picture or an object the engine cannot draw, and the
    /// box has to stay inside the content box of the page like the text
    /// does.
    ///
    /// - Parameters:
    ///   - rect: the rectangle the box is drawn in.
    ///   - geometry: the geometry of the page.
    ///   - name: the name of the box.
    /// - Returns: the failure, or nothing when the box stays in the box.
    static func failure(
        of rect: LayoutRect,
        on geometry: PageGeometry,
        name: String
    ) -> GeometryFailure? {
        let box = geometry.contentBox
        if rect.maxX > box.maxX + 0.5 || rect.maxY > box.maxY + 0.5 {
            return GeometryFailure(
                kind: .sideways,
                name: name,
                box: box,
                place: LayoutPoint(x: rect.x, y: rect.y),
                width: rect.maxX,
                height: rect.height
            )
        }
        return nil
    }
}

extension PageGeometry {
    /// The content box of the page: the page without its margins.
    var contentBox: LayoutRect {
        LayoutRect(
            x: contentLeft,
            y: contentTop,
            width: contentWidth,
            height: contentHeight
        )
    }

    /// The box the header and the footer have to stay in.
    ///
    /// The header and the footer are laid out in the margins of the page,
    /// so they stay on the page and within the width of the content box.
    var furnitureBox: LayoutRect {
        LayoutRect(
            x: contentLeft,
            y: 0,
            width: contentWidth,
            height: height
        )
    }
}
