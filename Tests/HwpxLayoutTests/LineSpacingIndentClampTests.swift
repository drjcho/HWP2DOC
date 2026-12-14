// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The pitch of the line spacing rules
/// that carry a value, and the clamp of the first line indent.
final class LineSpacingIndentClampTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A paragraph with one run of text and the given paragraph properties.
    private func paragraph(
        _ text: String,
        fontSize: Double = 10,
        lineSpacingType: LineSpacingType = .percent,
        lineSpacingValue: Int = 100,
        indentLeft: Int = 0,
        indentFirstLine: Int = 0
    ) -> Paragraph {
        var charProps = CharProps(id: 0)
        charProps.height = Int(fontSize * 100)
        charProps.fonts = [.hangul: Self.face, .latin: Self.face, .hanja: Self.face]
        var run = Run(text: text, charProps: charProps)
        run.fonts = charProps.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = lineSpacingType
        paraProps.lineSpacingValue = lineSpacingValue
        paraProps.indentLeft = indentLeft
        paraProps.indentFirstLine = indentFirstLine
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// The pitch of the lines of a paragraph, in points.
    private func pitch(
        of rule: LineSpacingType,
        value: Int,
        fontSize: Double = 10
    ) -> Double {
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph(
                "하나",
                fontSize: fontSize,
                lineSpacingType: rule,
                lineSpacingValue: value
            ),
            width: 400
        )
        return laid.lines[0].height
    }

    /// The AT_LEAST rule reads its value: the pitch of the line is the
    /// value of the paragraph, or the pitch of the font lines when the
    /// text of the line needs more of it.
    func testTheAtLeastRuleReadsItsValue() {
        // A value of thirty points on a ten point font gives a pitch of
        // thirty points.
        XCTAssertEqual(
            pitch(of: .betweenFontLinesAtLeast, value: 3000),
            30.0,
            accuracy: Self.tolerance
        )
        // A value of ten points is the pitch of the font lines.
        XCTAssertEqual(
            pitch(of: .betweenFontLinesAtLeast, value: 1000),
            10.0,
            accuracy: Self.tolerance
        )
        // A value of two points is smaller than the pitch of the font
        // lines, so the pitch of the font lines wins.
        XCTAssertEqual(
            pitch(of: .betweenFontLinesAtLeast, value: 200),
            10.0,
            accuracy: Self.tolerance
        )
        // A value of zero is the pitch of the font lines.
        XCTAssertEqual(
            pitch(of: .betweenFontLinesAtLeast, value: 0),
            10.0,
            accuracy: Self.tolerance
        )
    }

    /// The BETWEEN_FONT_LINES rule reads its value as well, so the two
    /// rules agree with the writer of the DOCX, which writes both of them
    /// as an at least rule with the value in twips.
    func testTheBetweenFontLinesRuleReadsItsValue() {
        XCTAssertEqual(
            pitch(of: .betweenFontLines, value: 3000),
            30.0,
            accuracy: Self.tolerance
        )
        XCTAssertEqual(
            pitch(of: .betweenFontLines, value: 1000),
            10.0,
            accuracy: Self.tolerance
        )
        XCTAssertEqual(
            pitch(of: .betweenFontLines, value: 200),
            10.0,
            accuracy: Self.tolerance
        )
        XCTAssertEqual(
            pitch(of: .betweenFontLines, value: 0),
            10.0,
            accuracy: Self.tolerance
        )
    }

    /// The pitch of the PDF is the pitch of the engine: the lines of the
    /// written PDF stand thirty points apart when the paragraph asks for
    /// thirty points.
    func testTheWrittenPDFHoldsThePitchOfTheValue() throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-m4r2")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("pitch.pdf")
        try? FileManager.default.removeItem(at: url)

        let text = String(repeating: "하나 ", count: 40)
        let document = LayoutFixture.document(paragraphs: [
            paragraph(
                text,
                lineSpacingType: .betweenFontLinesAtLeast,
                lineSpacingValue: 3000
            )
        ])
        var renderer = PdfRenderer(document: document)
        let warnings = renderer.write(to: url)
        XCTAssertTrue(warnings.isEmpty, "the writing produced warnings: \(warnings)")

        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let page = try XCTUnwrap(pdf.page(at: 0))
        let selection = try XCTUnwrap(page.selection(for: page.bounds(for: .mediaBox)))
        let lines = selection.selectionsByLine()
        XCTAssertGreaterThan(lines.count, 1, "the paragraph has to break into lines")
        let first = try XCTUnwrap(lines.first).bounds(for: page)
        let second = try XCTUnwrap(lines.dropFirst().first).bounds(for: page)
        // The lines of the PDF stand the pitch of the paragraph apart.
        let distance = abs(first.minY - second.minY)
        XCTAssertEqual(distance, 30.0, accuracy: 0.5)
    }

    /// The first line of a paragraph with a negative first line indent
    /// stands inside the content box: the text of the line may not be
    /// drawn left of the box of the page.
    func testTheFirstLineOfANegativeFirstLineIndentStaysInTheContentBox() throws {
        for indentLeft in [0, -2000] {
            let document = LayoutFixture.document(paragraphs: [
                paragraph(
                    "하나 하나 하나 하나",
                    indentLeft: indentLeft,
                    indentFirstLine: -2000
                )
            ])
            let folder = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("hwpx2doc-m4r2")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("indent-\(indentLeft).pdf")
            try? FileManager.default.removeItem(at: url)

            var renderer = PdfRenderer(document: document)
            let warnings = renderer.write(to: url)
            XCTAssertTrue(warnings.isEmpty, "the writing produced warnings: \(warnings)")

            let pdf = try XCTUnwrap(PDFDocument(url: url))
            let page = try XCTUnwrap(pdf.page(at: 0))
            let selection = try XCTUnwrap(page.selection(for: page.bounds(for: .mediaBox)))
            let bounds = selection.bounds(for: page)
            // The content box of the page of the fixture starts at the
            // left margin of the page, twenty points from its edge.
            let contentLeft = page.bounds(for: .mediaBox).minX + 20
            XCTAssertGreaterThanOrEqual(
                bounds.minX,
                contentLeft - Self.tolerance,
                "the first line of the paragraph starts left of the content box"
            )
        }
    }

    /// The first line of a hanging paragraph never starts left of the left
    /// indent: HWP keeps the first line at the left indent and moves the
    /// other lines right, so the layout's left indent grows by the hanging.
    func testTheFirstLineIndentIsLimitedToTheLeftIndent() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        // A paragraph with no left indent hangs its other lines twenty
        // points right; its first line stays at the edge of the box.
        let laid = layout.layout(
            paragraph: paragraph("하나", indentLeft: 0, indentFirstLine: -2000),
            width: 400
        )
        XCTAssertEqual(laid.indentFirstLine, -20.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.indentLeft, 20.0, accuracy: Self.tolerance)
        // A paragraph with a left indent of thirty points: the first line
        // at thirty, the other lines at fifty.
        let hanging = layout.layout(
            paragraph: paragraph("하나", indentLeft: 3000, indentFirstLine: -2000),
            width: 400
        )
        XCTAssertEqual(hanging.indentFirstLine, -20.0, accuracy: Self.tolerance)
        XCTAssertEqual(hanging.indentLeft, 50.0, accuracy: Self.tolerance)
    }

    /// The hanging indent of a paragraph still works: the first line of
    /// the paragraph stands at the left indent, and the other lines stand
    /// right of it by the hanging indent.
    func testTheHangingIndentStillWorks() {
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph(
                "가나다라마바사아자차카타파하",
                indentLeft: 3000,
                indentFirstLine: -2000
            ),
            width: 60
        )
        XCTAssertGreaterThan(laid.lines.count, 1)
        // The first line starts at the left indent of thirty points, and
        // the other lines twenty points further right.
        XCTAssertEqual(laid.lines[0].origin.x, 30.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.lines[1].origin.x, 50.0, accuracy: Self.tolerance)
    }
}
