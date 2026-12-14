// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The canvas over Core Graphics. Section 9, the PDF output.
///
/// The glyphs are drawn as text and never as outlines, so the PDF stays
/// searchable and selectable. The test draws a line into a PDF context and
/// reads the text back out of the PDF.
final class CanvasTests: XCTestCase {
    /// The face the test draws with.
    static let face = "Apple SD Gothic Neo"

    /// The properties of a run of a size and a face.
    private func properties(size: Double = 12) -> CharProps {
        var props = CharProps(id: 0)
        props.height = Int(size * 100)
        props.fonts = [.hangul: Self.face, .latin: Self.face]
        return props
    }

    /// A styled run of a text.
    private func run(_ text: String, size: Double = 12) -> StyledRun {
        StyledRun(text: text, script: .hangul, properties: properties(size: size))
    }

    /// A PDF with the lines drawn on it, and the text the PDF holds.
    ///
    /// - Returns: the text of the PDF, and the number of the pages.
    private func pdf(with lines: [(ShapedLine, LayoutPoint)]) throws -> (text: String, pages: Int) {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data) else {
            throw NSError(domain: "HWP2DOC", code: 1)
        }
        var box = CGRect(x: 0, y: 0, width: 300, height: 300)
        let info: [CFString: Any] = [kCGPDFContextCreator: "HWP2DOC tests"]
        guard let context = CGContext(
            consumer: consumer,
            mediaBox: &box,
            info as CFDictionary
        ) else {
            throw NSError(domain: "HWP2DOC", code: 2)
        }

        context.beginPDFPage(nil)
        let canvas = CoreGraphicsPdfCanvas(context: context)
        for (line, origin) in lines {
            canvas.draw(line: line, baselineOrigin: origin)
        }
        context.endPDFPage()
        context.closePDF()

        guard let document = PDFDocument(data: data as Data) else {
            throw NSError(domain: "HWP2DOC", code: 3)
        }
        var text = ""
        for index in 0..<document.pageCount {
            text += document.page(at: index)?.string ?? ""
        }
        return (text, document.pageCount)
    }

    /// The text that is drawn is in the PDF as text, so the PDF can be
    /// searched and the text can be selected.
    func testTheTextIsInThePDFAsText() throws {
        let shaper = CoreTextShaper()
        let line = shaper.shape([run("한글 문장")], width: 300, fit: .asDocumented)
        let result = try pdf(with: [(line, LayoutPoint(x: 20, y: 200))])
        XCTAssertEqual(result.pages, 1)
        // The PDF holds the text of the line, not an image of it.
        let text = result.text.replacingOccurrences(of: "\n", with: "")
        XCTAssertTrue(
            text.contains("한글") || text.contains("문장"),
            "the PDF holds '\(text)' and not the text that was drawn"
        )
    }

    /// Two lines are drawn at two places, and both are in the PDF.
    func testTwoLinesAreBothInThePDF() throws {
        let shaper = CoreTextShaper()
        let first = shaper.shape([run("가나다")], width: 300, fit: .asDocumented)
        let second = shaper.shape([run("라마바")], width: 300, fit: .asDocumented)
        let result = try pdf(with: [
            (first, LayoutPoint(x: 20, y: 200)),
            (second, LayoutPoint(x: 20, y: 150)),
        ])
        XCTAssertEqual(result.pages, 1)
        let text = result.text.replacingOccurrences(of: "\n", with: "")
        XCTAssertTrue(text.contains("가나다"), "the PDF holds '\(text)'")
        XCTAssertTrue(text.contains("라마바"), "the PDF holds '\(text)'")
    }

    /// A line of two runs is drawn as a whole: every part of the line is
    /// drawn, not only the first one.
    ///
    /// A line of a paragraph carries one run per script class, and each of
    /// them has its own font. The PDF holds all of them.
    func testALineOfTwoRunsIsDrawnAsAWhole() throws {
        let shaper = CoreTextShaper()
        var hangul = properties()
        hangul.fonts = [.hangul: Self.face]
        var latin = properties()
        latin.fonts = [.latin: "Times New Roman"]
        let line = shaper.shape(
            [
                StyledRun(text: "한글", script: .hangul, properties: hangul),
                StyledRun(text: "English", script: .latin, properties: latin),
            ],
            width: 300,
            fit: .asDocumented
        )
        XCTAssertEqual(line.runs.count, 2)
        let result = try pdf(with: [(line, LayoutPoint(x: 20, y: 200))])
        XCTAssertEqual(result.pages, 1)
        let text = result.text.replacingOccurrences(of: "\n", with: "")
        XCTAssertTrue(text.contains("한글"), "the PDF holds '\(text)'")
        XCTAssertTrue(text.contains("English"), "the PDF holds '\(text)'")
    }

    /// A line whose payload the canvas does not know is skipped, not drawn
    /// as something wrong.
    ///
    /// The payload of a line belongs to the shaper that made it and to the
    /// canvas that matches it. A payload of another pair is not drawn.
    func testAForeignPayloadIsNotDrawn() throws {
        var line = ShapedLine(width: 10)
        line.platformPayload = PlatformPayload("not a Core Text line")
        let result = try pdf(with: [(line, LayoutPoint(x: 20, y: 200))])
        XCTAssertEqual(result.pages, 1)
        let text = result.text.replacingOccurrences(of: "\n", with: "")
        XCTAssertFalse(text.contains("가나다"))
    }

    /// A line with no payload at all is skipped too.
    func testALineWithoutAPayloadIsNotDrawn() throws {
        let line = ShapedLine(width: 10)
        let result = try pdf(with: [(line, LayoutPoint(x: 20, y: 200))])
        XCTAssertEqual(result.pages, 1)
        let text = result.text.replacingOccurrences(of: "\n", with: "")
        XCTAssertFalse(text.contains("가나다"))
    }

    /// A rectangle is filled with a colour, and a line is stroked.
    ///
    /// The fill and the stroke reach the page: the test checks that the
    /// drawing does not throw and that the PDF holds a page.
    func testTheCanvasFillsAndStrokes() throws {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data) else {
            throw NSError(domain: "HWP2DOC", code: 1)
        }
        var box = CGRect(x: 0, y: 0, width: 300, height: 300)
        guard let context = CGContext(
            consumer: consumer,
            mediaBox: &box,
            nil
        ) else {
            throw NSError(domain: "HWP2DOC", code: 2)
        }
        context.beginPDFPage(nil)
        let canvas = CoreGraphicsPdfCanvas(context: context)
        canvas.fill(
            LayoutRect(x: 10, y: 10, width: 100, height: 50),
            color: LayoutColor(rgb: 0x3366CC)
        )
        canvas.stroke(
            from: LayoutPoint(x: 10, y: 100),
            to: LayoutPoint(x: 200, y: 100),
            width: 2,
            style: .solid,
            color: .black
        )
        canvas.clip(to: LayoutRect(x: 0, y: 0, width: 100, height: 100)) {
            canvas.fill(
                LayoutRect(x: 0, y: 0, width: 10, height: 10),
                color: .black
            )
        }
        context.endPDFPage()
        context.closePDF()

        guard let document = PDFDocument(data: data as Data) else {
            throw NSError(domain: "HWP2DOC", code: 3)
        }
        XCTAssertEqual(document.pageCount, 1)
    }
}
