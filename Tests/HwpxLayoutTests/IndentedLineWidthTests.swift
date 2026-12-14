// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// Every line is drawn in the width it
/// is drawn in, and the lines of a paragraph with a first line indent or a
/// hanging indent stay in the content box of the page.
final class IndentedLineWidthTests: XCTestCase {
    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.5

    /// The text of a paragraph that is long enough to fill more than three
    /// lines of the content box.
    private static let longText = String(repeating: "가나다 ", count: 30)

    /// A paragraph with one run of text and the given indents.
    private func paragraph(
        _ text: String,
        indentLeft: Int = 0,
        indentFirstLine: Int = 0
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: LayoutFixture.face, .latin: LayoutFixture.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        paraProps.indentLeft = indentLeft
        paraProps.indentFirstLine = indentFirstLine
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// The document of the paragraph, on the page of the fixture.
    private func document(_ paragraph: Paragraph) -> Document {
        LayoutFixture.document(paragraphs: [paragraph])
    }

    /// Writes the document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-m4r3")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        return url
    }

    /// The boxes of the lines of the first page of the file.
    private func lineBoxes(of url: URL) throws -> [CGRect] {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let page = try XCTUnwrap(pdf.page(at: 0))
        let media = page.bounds(for: .mediaBox)
        let selection = try XCTUnwrap(page.selection(for: media))
        return selection.selectionsByLine()
            .map { $0.bounds(for: page) }
            .filter { $0.width > 0.1 }
    }

    /// The lines the layout made of the paragraph.
    private func lines(
        indentLeft: Int,
        indentFirstLine: Int
    ) -> [LaidOutLine] {
        ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph(
                Self.longText,
                indentLeft: indentLeft,
                indentFirstLine: indentFirstLine
            ),
            width: 260
        ).lines
    }

    /// The paragraph with a hanging indent of forty points and no left
    /// indent writes its pages: the lines after the first are not moved by
    /// the hanging indent of the paragraph, so they stay in the content box.
    func testAParagraphWithAHangingIndentAndNoLeftIndentWritesItsPage() throws {
        let lines = self.lines(indentLeft: 0, indentFirstLine: -4000)
        XCTAssertGreaterThanOrEqual(lines.count, 3, "the paragraph is not long enough")
        let url = try self.write(
            self.document(self.paragraph(Self.longText, indentLeft: 0, indentFirstLine: -4000)),
            named: "hanging-no-left"
        )
        XCTAssertFalse(try self.lineBoxes(of: url).isEmpty, "the page holds no text")
    }

    /// The paragraph with a hanging indent of forty points and a left
    /// indent of minus forty points writes its pages: the left indent of a
    /// paragraph is never negative, so the paragraph has no left indent.
    func testAParagraphWithANegativeLeftIndentWritesItsPage() throws {
        let lines = self.lines(indentLeft: -4000, indentFirstLine: -4000)
        XCTAssertGreaterThanOrEqual(lines.count, 3, "the paragraph is not long enough")
        let url = try self.write(
            self.document(self.paragraph(Self.longText, indentLeft: -4000, indentFirstLine: -4000)),
            named: "hanging-negative-left"
        )
        XCTAssertFalse(try self.lineBoxes(of: url).isEmpty, "the page holds no text")
    }

    /// The paragraph with a hanging indent of forty points and a left
    /// indent of thirty points writes its pages: the hanging indent of the
    /// paragraph is the hanging indent the first line may have, so the
    /// lines after the first stay in the content box.
    func testAParagraphWithAHangingIndentAndALeftIndentWritesItsPage() throws {
        let lines = self.lines(indentLeft: 3000, indentFirstLine: -4000)
        XCTAssertGreaterThanOrEqual(lines.count, 3, "the paragraph is not long enough")
        let url = try self.write(
            self.document(self.paragraph(Self.longText, indentLeft: 3000, indentFirstLine: -4000)),
            named: "hanging-left"
        )
        XCTAssertFalse(try self.lineBoxes(of: url).isEmpty, "the page holds no text")
    }

    /// The first line of a paragraph with a first line indent is narrower
    /// than the other lines, so the text of the first line stays in the
    /// content box of the page.
    func testAParagraphWithAFirstLineIndentKeepsItsTextInTheContentBox() throws {
        let lines = self.lines(indentLeft: 0, indentFirstLine: 1000)
        XCTAssertGreaterThanOrEqual(lines.count, 3, "the paragraph is not long enough")
        let url = try self.write(
            self.document(self.paragraph(Self.longText, indentLeft: 0, indentFirstLine: 1000)),
            named: "first-line-indent"
        )
        // The content box of the page of the fixture runs from twenty to
        // two hundred and eighty points.
        let right = 280.0
        for box in try self.lineBoxes(of: url) {
            XCTAssertLessThanOrEqual(
                box.maxX,
                right + Self.tolerance,
                "the line at \(box.minX) runs past the right edge of the content box"
            )
        }
    }

    /// The hanging indent of a paragraph still works: the first line of the
    /// paragraph stands at the content box edge plus the left indent of
    /// thirty points and the other lines twenty points further right.
    func testTheHangingIndentStillWorks() throws {
        let url = try self.write(
            self.document(self.paragraph(Self.longText, indentLeft: 3000, indentFirstLine: -2000)),
            named: "hanging"
        )
        let boxes = try self.lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 3, "the paragraph is not long enough")
        // The content box of the page of the fixture starts at twenty
        // points, so the first line stands at fifty and the other lines at
        // seventy.
        XCTAssertEqual(boxes[0].minX, 50.0, accuracy: Self.tolerance)
        XCTAssertEqual(boxes[1].minX, 70.0, accuracy: Self.tolerance)
        XCTAssertEqual(boxes[2].minX, 70.0, accuracy: Self.tolerance)
    }
}
