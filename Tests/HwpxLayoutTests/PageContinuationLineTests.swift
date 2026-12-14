// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The body drawer gives the frame the number of the line **in the paragraph**, not the
/// number of the line in the page fragment.
///
/// Before the fix the body drawer iterated the lines of a page fragment and
/// passed the enumerated index to `LineFrame.originX(for:)`. That index
/// restarts at zero on every page, so the first line of every continuation
/// page was treated as the first line of the paragraph and was given the
/// first line frame: a paragraph with a first line indent of 2000 drew its
/// continuation line twenty points too far left, so the line overflowed the
/// box of the page, and a hanging paragraph drew its continuation line at
/// the first line origin instead of the left indent.
///
/// The three other call sites (header, footer, table cell) iterate a whole
/// paragraph, so the enumerated index is the number of the line in the
/// paragraph there. They are correct and are not touched.
///
/// The tests read the drawn place of the lines out of the PDF, because the
/// defect is in the place the drawer draws the line at, and a test that only
/// checks that nothing crashed would miss it.
///
final class PageContinuationLineTests: XCTestCase {
    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.5

    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The text of a paragraph that is long enough to cross a page break of
    /// the page of the fixture.
    ///
    /// The page of the fixture is 400 points tall with a margin of 20
    /// points, so the content box is 360 points tall and holds about
    /// thirty six lines of ten points. The text is long enough for the
    /// paragraph to run onto a second page.
    private static let longText = String(repeating: "가나다 ", count: 450)

    /// The content box of the page of the fixture: the page is 300 by 400
    /// points with a margin of 20 points on every side.
    private static let contentLeft = 20.0
    private static let contentRight = 280.0

    /// A paragraph with one run of text and the given indents.
    private func paragraph(
        _ text: String,
        left: Int = 0,
        first: Int = 0,
        right: Int = 0
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        paraProps.indentLeft = left
        paraProps.indentFirstLine = first
        paraProps.indentRight = right
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// Writes the document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-m4b-fragment")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        return url
    }

    /// The boxes of the lines of the page of the file at the given number.
    private func lineBoxes(of url: URL, page number: Int) throws -> [CGRect] {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let page = try XCTUnwrap(pdf.page(at: number))
        let media = page.bounds(for: .mediaBox)
        let selection = try XCTUnwrap(page.selection(for: media))
        return selection.selectionsByLine()
            .map { $0.bounds(for: page) }
            .filter { $0.width > 0.1 }
    }

    // MARK: - The first line indent over a page break

    /// A paragraph with a first line indent of 2000 that crosses a page
    /// break: the first line of page two is a continuation line, and it is
    /// drawn at the left indent, not at the first line origin.
    ///
    /// Before the fix the drawer gave the frame the index of the line inside
    /// the page fragment, so the first line of page two was the line zero of
    /// its fragment and was given the first line frame. The line was drawn
    /// at 40 points (the content left plus the first line indent of 20)
    /// instead of at 20 points (the content left), and because the line is
    /// a full width line it overflowed the box of the page and the geometry
    /// assertion fired.
    func testTheFirstLineOfTheSecondPageIsDrawnAtTheLeftIndentWithAFirstLineIndent() throws {
        let url = try write(
            LayoutFixture.document(paragraphs: [
                paragraph(Self.longText, first: 2000)
            ]),
            named: "first-indent-over-a-break"
        )
        let boxes = try lineBoxes(of: url, page: 1)
        XCTAssertGreaterThanOrEqual(boxes.count, 1, "the paragraph does not cross a page break")

        let first = boxes[0]
        // The first line of page two is a continuation line, so it is drawn
        // at the left indent of the paragraph, which is the left of the
        // content box: the first line indent of 2000 does not reach it.
        XCTAssertEqual(
            first.minX,
            Self.contentLeft,
            accuracy: Self.tolerance,
            "the first line of page two is drawn at \(first.minX), not at the left indent"
        )
        // The line is a full width line, so it must not reach past the right
        // margin of the content box.
        XCTAssertLessThanOrEqual(
            first.maxX,
            Self.contentRight + Self.tolerance,
            "the first line of page two ends at \(first.maxX), past the right margin"
        )
    }

    // MARK: - The hanging indent over a page break

    /// A hanging paragraph of left 3000 and first -2000 that crosses a page
    /// break: the first line of page two is drawn where the lines after the
    /// first stand, at 70 points, not at the first line origin of 50 points.
    ///
    /// Before the fix the first line of page two was the line zero of its
    /// fragment, so it was given the first line frame and was drawn at the
    /// left indent of 30 points minus the hanging indent of 20 points.
    func testTheFirstLineOfTheSecondPageIsDrawnAtTheLeftIndentWithAHangingIndent() throws {
        let url = try write(
            LayoutFixture.document(paragraphs: [
                paragraph(Self.longText, left: 3000, first: -2000)
            ]),
            named: "hanging-over-a-break"
        )
        let boxes = try lineBoxes(of: url, page: 1)
        XCTAssertGreaterThanOrEqual(boxes.count, 1, "the paragraph does not cross a page break")

        let first = boxes[0]
        // The left indent of the hanging paragraph is 30 points and it
        // hangs 20 points, so the continuation lines of the paragraph are
        // drawn at the content left plus 50 points.
        XCTAssertEqual(
            first.minX,
            Self.contentLeft + 50.0,
            accuracy: Self.tolerance,
            "the first line of page two is drawn at \(first.minX), not at the left indent"
        )
        XCTAssertLessThanOrEqual(
            first.maxX,
            Self.contentRight + Self.tolerance,
            "the first line of page two ends at \(first.maxX), past the right margin"
        )
    }
}
