// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The cell drawer gives the frame the number of the line **in the paragraph**, not
/// the number of the line in the cell.
///
/// Before the fix the cell drawer iterated the lines of the cell paragraph
/// and passed the enumerated index to `LineFrame.originX(for:)`. The
/// `.table` break mode cuts a cell across a page, and `TableSplitter.cutCell`
/// gives the head cell the lines before the cut and the tail cell the lines
/// after it, so the first line of the tail cell is line N of the paragraph,
/// not line zero. The drawer enumerated the lines of the cell from zero, so
/// the continuation line was given the first line frame: a cell paragraph
/// with a first line indent of 2000 drew its continuation line twenty
/// points too far left, so the line overflowed the box of the cell and the
/// geometry assertion fired, and a hanging paragraph drew its continuation
/// line at the hanging origin instead of at the left indent.
///
/// The body drawer had the same defect and was fixed in round one. The
/// header and the footer iterate whole paragraphs, where the enumerated
/// index is the number of the line in the paragraph, and are correct.
///
/// The tests read the drawn place of the lines out of the PDF, because the
/// defect is in the place the drawer draws the line at. A test that only
/// checks that nothing crashed would miss the hanging case, which draws a
/// line in the wrong place without any warning.
///
final class CellContinuationLineTests: XCTestCase {
    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.5

    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The text of a cell paragraph that is long enough for the `.table`
    /// break mode to cut the cell across a page break.
    ///
    /// The page of the fixture is 400 points tall with a margin of 20
    /// points, so the content box is 360 points tall and holds about
    /// thirty six lines of ten points. The text is long enough for the cell
    /// to run onto a second page.
    private static let longText = String(repeating: "가나다 ", count: 450)

    /// The left of the content box of the page of the fixture: the page is
    /// 300 by 400 points with a margin of 20 points on every side.
    private static let contentLeft = 20.0

    /// The right of the content box of the page of the fixture.
    private static let contentRight = 280.0

    /// A paragraph with one run of text and the given indents.
    private func paragraph(
        _ text: String,
        left: Int = 0,
        first: Int = 0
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
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// A document with one table of one cell that holds the paragraph, with
    /// the `.table` break mode, so the break mode cuts the cell across a
    /// page when the cell is longer than the page.
    private func cellDocument(_ paragraph: Paragraph) -> Document {
        let cell = TableCell(
            row: 0,
            column: 0,
            rowSpan: 1,
            columnSpan: 1,
            width: .hwp(26000),
            height: .hwp(0),
            margin: nil,
            borderFillID: nil,
            verticalAlign: .top,
            paragraphs: [paragraph]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(26000),
            pageBreak: .table,
            cells: [cell]
        )
        var document = LayoutFixture.document(paragraphs: [])
        document.sections[0].blocks = [.table(table)]
        return document
    }

    /// Writes the document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-m4b-cell-fragment")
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

    // MARK: - The first line indent over a break inside a cell

    /// A cell paragraph with a first line indent of 2000 that the `.table`
    /// break mode cuts across a page: the first line of page two is a
    /// continuation line, and it is drawn at the left indent of the cell,
    /// not at the first line origin.
    ///
    /// This is the shape that crashed before the fix: the first line of the
    /// tail cell was drawn at 40 points (the text left of 20 plus the first
    /// line indent of 20) instead of at 20 points, and because the line is
    /// a full width line it took 294.59 points in a box of 260 points, so
    /// the geometry assertion of the drawer fired and the run died.
    ///
    /// This test proves the first line indent shape: a first line indent
    /// that is not zero on a cell paragraph that the break mode cuts.
    func testTheFirstLineOfTheSecondPageOfACutCellIsDrawnAtTheLeftIndentWithAFirstLineIndent() throws {
        let url = try write(
            cellDocument(paragraph(Self.longText, first: 2000)),
            named: "cell-first-indent-over-a-break"
        )
        let boxes = try lineBoxes(of: url, page: 1)
        XCTAssertGreaterThanOrEqual(boxes.count, 1, "the cell does not cross a page break")

        let first = boxes[0]
        // The first line of the tail cell is a continuation line of the
        // paragraph, so it is drawn at the left indent of the paragraph,
        // which is the left of the cell. The first line indent of 2000 does
        // not reach it.
        XCTAssertEqual(
            first.minX,
            Self.contentLeft,
            accuracy: Self.tolerance,
            "the first line of page two is drawn at \(first.minX), not at the left indent"
        )
        // The line is a full width line, so it must not reach past the right
        // edge of the cell.
        XCTAssertLessThanOrEqual(
            first.maxX,
            Self.contentRight + Self.tolerance,
            "the first line of page two ends at \(first.maxX), past the right edge of the cell"
        )
    }

    // MARK: - The hanging indent over a break inside a cell

    /// A cell paragraph with a hanging indent of left 3000 and first -2000
    /// that the `.table` break mode cuts across a page: the first line of
    /// page two is drawn where the lines after the first stand, at
    /// 70 points, not at the first line origin of 50 points.
    ///
    /// Before the fix the first line of the tail cell was the line zero of
    /// its cell, so it was given the first line frame and was drawn at the
    /// left indent of 30 points minus the hanging indent of 20 points. The
    /// line stayed inside the box of the cell, so nothing warned and
    /// nothing crashed: only the place of the line was wrong.
    ///
    /// This test proves the hanging shape: a hanging indent on a cell
    /// paragraph that the break mode cuts.
    func testTheFirstLineOfTheSecondPageOfACutCellIsDrawnAtTheLeftIndentWithAHangingIndent() throws {
        let url = try write(
            cellDocument(paragraph(Self.longText, left: 3000, first: -2000)),
            named: "cell-hanging-over-a-break"
        )
        let boxes = try lineBoxes(of: url, page: 1)
        XCTAssertGreaterThanOrEqual(boxes.count, 1, "the cell does not cross a page break")

        let first = boxes[0]
        // The left indent of the hanging paragraph is 30 points and it
        // hangs 20 points, so the continuation lines of the paragraph are
        // drawn at the text left of the cell plus 50 points.
        XCTAssertEqual(
            first.minX,
            Self.contentLeft + 50.0,
            accuracy: Self.tolerance,
            "the first line of page two is drawn at \(first.minX), not at the left indent"
        )
        XCTAssertLessThanOrEqual(
            first.maxX,
            Self.contentRight + Self.tolerance,
            "the first line of page two ends at \(first.maxX), past the right edge of the cell"
        )
    }
}
