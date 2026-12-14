// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The paragraphs of a cell of a table stack one below the other.
///
/// The cell drawer gave every paragraph of the cell the top of the cell as
/// the place it starts at, so the paragraphs of a cell were drawn on top of
/// each other. A cell with two paragraphs drew the lines of both paragraphs
/// on the same lines of the page, so the text of the cell was garbled.
///
/// The tests read the drawn place of the lines out of the PDF, the way the
/// tests of the cut cell read the drawn place of its first line.
final class CellParagraphStackTests: XCTestCase {
    let face = "Apple SD Gothic Neo"

    func paragraph(_ text: String, left: Int = 0, first: Int = 0) -> Paragraph {
        var cp = CharProps(id: 0)
        cp.height = 1000
        cp.fonts = [.hangul: face, .latin: face, .hanja: face]
        var run = Run(text: text, charProps: cp)
        run.fonts = cp.fonts
        var pp = ParaProps(id: 0)
        pp.lineSpacingType = .percent
        pp.lineSpacingValue = 100
        pp.indentLeft = left
        pp.indentFirstLine = first
        return Paragraph(properties: ParagraphProperties(paraProps: pp), inlines: [.text(run)])
    }

    /// A table of one cell with two paragraphs in it.
    ///
    /// The first paragraph is plain and the second one has a hanging indent,
    /// so the two of them draw their lines at different x places and the
    /// test can tell which line belongs to which paragraph.
    func documentWithTwoParagraphs() -> Document {
        let first = paragraph(String(repeating: "가나다 ", count: 30))
        let second = paragraph(String(repeating: "라마바 ", count: 30), left: 3000, first: -2000)
        let cell = TableCell(
            row: 0, column: 0, rowSpan: 1, columnSpan: 1,
            width: .hwp(26000), height: .hwp(0), margin: nil, borderFillID: nil,
            verticalAlign: .top, paragraphs: [first, second]
        )
        let table = Table(
            rowCount: 1, columnCount: 1, width: .hwp(26000),
            pageBreak: .none, cells: [cell]
        )
        var document = LayoutFixture.document(paragraphs: [])
        document.sections[0].blocks = [.table(table)]
        return document
    }

    /// The lines of the first page of the PDF, with the place they are drawn at.
    func drawnLines(of document: Document) throws -> [CGRect] {
        var renderer = PdfRenderer(document: document)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("m4b-cell-paragraph-stack.pdf")
        try? FileManager.default.removeItem(at: url)
        try renderer.write(to: url)
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let page = try XCTUnwrap(pdf.page(at: 0))
        let selection = try XCTUnwrap(page.selection(for: page.bounds(for: .mediaBox)))
        return selection.selectionsByLine()
            .map { $0.bounds(for: page) }
            .filter { $0.width > 0.1 }
    }

    /// The lines of the first paragraph are the ones that start at the left
    /// edge of the text of the cell, and the first line of the second
    /// paragraph is the one that starts at its left indent.
    func lines(of document: Document, atX x: Double) throws -> [CGRect] {
        let lines = try drawnLines(of: document)
            .filter { abs($0.minX - x) < 0.5 }
            .sorted { $0.minY > $1.minY }
        return lines
    }

    /// The paragraphs of the cell are drawn one below the other.
    ///
    /// The first line of the second paragraph sits below the last line of
    /// the first one, by at least the height of a line, so the two of them
    /// do not share a line of the page.
    func testTheParagraphsOfACellAreDrawnBelowEachOther() throws {
        let document = documentWithTwoParagraphs()
        let first = try lines(of: document, atX: 20)
        let second = try lines(of: document, atX: 50)
        XCTAssertEqual(first.count, 4, "the first paragraph draws four lines")
        XCTAssertEqual(second.count, 1, "the second paragraph draws its first line")

        // The lines of the first paragraph, from the top of the cell down.
        let firstTop = try XCTUnwrap(first.map(\.minY).max())
        let firstBottom = try XCTUnwrap(first.map(\.minY).min())
        // The line of the second paragraph.
        let secondTop = try XCTUnwrap(second.first?.minY)

        // The pitch of the lines of the cell: the distance between two
        // lines of the first paragraph.
        let pitch = (firstTop - firstBottom) / Double(first.count - 1)
        XCTAssertGreaterThan(pitch, 0, "the lines of a paragraph sit at different heights")

        XCTAssertLessThan(
            secondTop, firstBottom,
            "the first line of the second paragraph is drawn on the line of the last line of the first one"
        )
        XCTAssertLessThanOrEqual(
            secondTop, firstBottom - pitch,
            "the first line of the second paragraph is at least one line pitch below the last line of the first one"
        )
    }

    /// The height of the cell covers the lines of both of its paragraphs.
    ///
    /// The layout counted the lines of every paragraph of the cell, so the
    /// cell is as tall as the lines of the two paragraphs need it to be.
    func testTheCellIsAsTallAsBothOfItsParagraphs() throws {
        let document = documentWithTwoParagraphs()
        var renderer = PdfRenderer(document: document)
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        let laid = renderer.paginate(
            document.sections[0], firstPageNumber: 1, memos: &memos, losses: &losses
        )
        var cells: [LaidOutTableCell] = []
        for page in laid.pages {
            for item in page.content {
                guard case .table(let fragment) = item else { continue }
                for row in fragment.rows {
                    cells.append(contentsOf: row.cells)
                }
            }
        }
        let cell = try XCTUnwrap(cells.first)
        XCTAssertEqual(cell.paragraphs.count, 2)
        let contentHeight = cell.paragraphs.reduce(0.0) { $0 + $1.totalHeight }
        XCTAssertEqual(cell.contentHeight, contentHeight, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(
            cell.height, cell.contentHeight,
            "the cell is as tall as the content of its two paragraphs"
        )
    }
}
