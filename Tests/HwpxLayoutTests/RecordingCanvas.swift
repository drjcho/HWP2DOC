// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// A canvas that remembers what was drawn on it.
///
/// The content of a page is drawn through the canvas, and the canvas is
/// the only place where the drawing is visible. The recording canvas keeps
/// the fills, the images and the lines, so a test can say what the page
/// holds.
final class RecordingCanvas: Canvas {
    /// The fills of the canvas.
    var fills: [(rect: LayoutRect, color: LayoutColor)] = []
    /// The images of the canvas, with the crop they were drawn with.
    var images: [(rect: LayoutRect, crop: Crop?)] = []
    /// The lines of the canvas, with the place they start at.
    var lines: [(line: ShapedLine, origin: LayoutPoint)] = []
    /// The strokes of the canvas.
    var strokes: [(from: LayoutPoint, to: LayoutPoint)] = []
    /// The pages the canvas began.
    var pages: [LayoutSize] = []
    /// The order the things were drawn in.
    ///
    /// The name of each thing is enough to say what came first.
    var order: [String] = []

    func beginPage(size: LayoutSize) {
        pages.append(size)
        order.append("page")
    }

    func endPage() {
        order.append("end")
    }

    func fill(_ rect: LayoutRect, color: LayoutColor) {
        fills.append((rect, color))
        order.append("fill")
    }

    func stroke(
        from: LayoutPoint,
        to: LayoutPoint,
        width: Double,
        style: LineStyle,
        color: LayoutColor
    ) {
        strokes.append((from, to))
        order.append("stroke")
    }

    func draw(image: ImageData, in rect: LayoutRect) {
        images.append((rect, nil))
        order.append("image")
    }

    func draw(image: ImageData, in rect: LayoutRect, crop: Crop) {
        images.append((rect, crop))
        order.append("image")
    }

    func draw(line: ShapedLine, baselineOrigin: LayoutPoint) {
        lines.append((line, baselineOrigin))
        order.append("text")
    }

    func clip(to rect: LayoutRect, _ body: () -> Void) {
        body()
    }

    /// The text of the lines that were drawn.
    var text: String {
        lines.map { $0.line.runs.map { $0.text }.joined() }.joined()
    }
}
