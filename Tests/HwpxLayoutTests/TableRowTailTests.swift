// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The tests of the row of a table that is taller than the page.
///
/// In the `.table` break mode a row that does not fit on the page is cut
/// between the lines of its cells. `TableSplitter.splitInsideRows` cut the
/// row **once**: the head went on the page and the tail went on the next
/// page whole, so every line of the tail that did not fit on that page was
/// drawn over the bottom of the content box, was clipped by the geometry
/// check and was lost. A row of two pages of text lost the second page of
/// text, and a row of three pages of text lost the second and the third.
///
/// The tests count the words in the **text of the PDF**, the way a reader counts them, and not the lines of the layout: a
/// layout that drops the lines passes a count of the lines and proves
/// nothing. They also read the drawn place of the lines out of the PDF, so
/// that a line over the bottom of the content box is seen even when the
/// words of it are still in the text of the PDF.
///
final class TableRowTailTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The bottom of the content box of the page of the fixture, in the
    /// coordinates of the PDF. The page of the fixture is 300 by 400 points
    /// with a margin of 20 points on every side, and the coordinates of a
    /// PDF run from the bottom of the page upwards, so the content box runs
    /// from 20 to 380.
    static let contentBottom = 20.0

    /// The room under the baseline that the box of a line takes, in points.
    ///
    /// The box of a line reaches under its baseline, so a line that sits on
    /// the bottom of the content box reaches 1.5 points under it. The box of
    /// a line that is drawn over the bottom of the content box reaches
    /// further under it than this.
    static let descent = 1.5

    /// The top of the content box of the page of the fixture, in the
    /// coordinates of the PDF.
    static let contentTop = 380.0

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.5

    /// The text of a cell paragraph that is three pages of text long.
    ///
    /// The page of the fixture is 400 points tall with a margin of 20
    /// points, so the content box is 360 points tall and holds about
    /// thirty six lines of ten points. The text of 450 words is about
    /// fifty lines, so the row of the cell is taller than a page and
    /// taller than two pages.
    private static let longText = String(repeating: "가나다 ", count: 450)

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

    /// A document with one table of one cell that holds the paragraphs, with
    /// the `.table` break mode, so the break mode cuts the cell across the
    /// pages when the cell is longer than a page.
    private func cellDocument(_ paragraphs: [Paragraph]) -> Document {
        tableDocument(rows: [paragraphs])
    }

    /// A document with one table of one column and the given rows, with the
    /// `.table` break mode, so the break mode cuts a row across the pages
    /// when the row is longer than a page.
    private func tableDocument(
        rows: [[Paragraph]],
        body: [Paragraph] = []
    ) -> Document {
        var cells: [TableCell] = []
        for (row, paragraphs) in rows.enumerated() {
            cells.append(
                TableCell(
                    row: row,
                    column: 0,
                    rowSpan: 1,
                    columnSpan: 1,
                    width: .hwp(26000),
                    height: .hwp(0),
                    margin: nil,
                    borderFillID: nil,
                    verticalAlign: .top,
                    paragraphs: paragraphs
                )
            )
        }
        let table = Table(
            rowCount: rows.count,
            columnCount: 1,
            width: .hwp(26000),
            pageBreak: .table,
            cells: cells
        )
        var document = LayoutFixture.document(paragraphs: [])
        document.sections[0].blocks = [.table(table)] + body.map { .paragraph($0) }
        return document
    }

    /// Writes the document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-table-row-tail")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        return url
    }

    /// The text of the pages of the file at the given path.
    private func text(of url: URL) throws -> String {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        var all = ""
        for number in 0..<pdf.pageCount {
            guard let page = pdf.page(at: number) else { continue }
            all += page.string ?? ""
        }
        return all
    }

    /// The boxes of the drawn lines of every page of the file at the given
    /// path.
    private func lineBoxes(of url: URL) throws -> [CGRect] {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        var boxes: [CGRect] = []
        for number in 0..<pdf.pageCount {
            guard let page = pdf.page(at: number) else { continue }
            let media = page.bounds(for: .mediaBox)
            guard let selection = page.selection(for: media) else { continue }
            boxes.append(
                contentsOf: selection.selectionsByLine()
                    .map { $0.bounds(for: page) }
                    .filter { $0.width > 0.1 }
            )
        }
        return boxes
    }

    /// The number of the times the word is in the text of the file.
    private func count(of word: String, in url: URL) throws -> Int {
        let all = try text(of: url)
        return all.components(separatedBy: word).count - 1
    }

    /// The number of the drawn lines that sit over the bottom of the
    /// content box of the page.
    ///
    /// The coordinates of a PDF run from the bottom of the page upwards, so
    /// a line over the bottom of the content box reaches under it: its box
    /// starts below the bottom of the content box less the room under the
    /// baseline that the box of every line takes.
    private func linesOverTheBottom(of url: URL) throws -> [CGRect] {
        try lineBoxes(of: url).filter {
            $0.minY < Self.contentBottom - Self.descent - Self.tolerance
        }
    }

    /// The number of the drawn lines of every page of the file at the given
    /// path, in the order of the pages.
    private func lineCounts(of url: URL) throws -> [Int] {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        var counts: [Int] = []
        for number in 0..<pdf.pageCount {
            guard let page = pdf.page(at: number) else { continue }
            let media = page.bounds(for: .mediaBox)
            guard let selection = page.selection(for: media) else { continue }
            counts.append(
                selection.selectionsByLine()
                    .filter { $0.bounds(for: page).width > 0.1 }
                    .count
            )
        }
        return counts
    }

    /// The text of every page of the file at the given path, in the order of
    /// the pages.
    private func pageTexts(of url: URL) throws -> [String] {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        var texts: [String] = []
        for number in 0..<pdf.pageCount {
            guard let page = pdf.page(at: number) else { continue }
            texts.append(page.string ?? "")
        }
        return texts
    }

    // MARK: - The tail of a row of one paragraph

    /// A cell of one paragraph that is three pages of text long: every word
    /// of it is in the text of the PDF and no line of it is drawn over the
    /// bottom of the content box.
    ///
    /// Before the fix the tail of the cut row was drawn whole on
    /// the second page, so the lines past the bottom of the page were
    /// clipped away: 351 of the 450 words were in the text of the PDF.
    func testACellOfOneLongParagraphKeepsEveryWord() throws {
        let url = try write(
            cellDocument([paragraph(Self.longText)]),
            named: "cell-plain"
        )

        let words = try count(of: "가나다", in: url)
        XCTAssertEqual(words, 450, "the cell lost \(450 - words) of its 450 words")

        let over = try linesOverTheBottom(of: url)
        XCTAssertTrue(
            over.isEmpty,
            "\(over.count) lines are drawn over the bottom of the content box"
        )
    }

    /// A cell of one paragraph with a hanging indent that is three pages of
    /// text long: every word of it is in the text of the PDF and no line of
    /// it is drawn over the bottom of the content box.
    ///
    /// Before the fix 312 of the 450 words were in the text of
    /// the PDF.
    func testACellOfOneLongHangingParagraphKeepsEveryWord() throws {
        let url = try write(
            cellDocument([paragraph(Self.longText, left: 3000, first: -2000)]),
            named: "cell-hanging"
        )

        let words = try count(of: "가나다", in: url)
        XCTAssertEqual(words, 450, "the cell lost \(450 - words) of its 450 words")

        let over = try linesOverTheBottom(of: url)
        XCTAssertTrue(
            over.isEmpty,
            "\(over.count) lines are drawn over the bottom of the content box"
        )
    }

    // MARK: - The tail of a row of two paragraphs

    /// A cell of two paragraphs that is three pages of text long: every
    /// word of the second paragraph is in the text of the PDF and no line of
    /// it is drawn over the bottom of the content box.
    ///
    /// The cell of two paragraphs is a regression case: the
    /// paragraphs of a cell stack, so the tail of the cut row holds the
    /// rest of the first paragraph and the whole of the second one. Before the
    /// fix 272 of the 300 words of the second paragraph were
    /// in the text of the PDF, and the rest was drawn over the bottom of
    /// the page.
    func testACellOfTwoLongParagraphsKeepsEveryWord() throws {
        let url = try write(
            cellDocument([
                paragraph(String(repeating: "가나다 ", count: 40)),
                paragraph(String(repeating: "라마바 ", count: 300), left: 3000, first: -2000)
            ]),
            named: "cell-two-paragraphs"
        )

        let words = try count(of: "라마바", in: url)
        XCTAssertEqual(words, 300, "the cell lost \(300 - words) of its 300 words")

        let over = try linesOverTheBottom(of: url)
        XCTAssertTrue(
            over.isEmpty,
            "\(over.count) lines are drawn over the bottom of the content box"
        )
    }

    // MARK: - The body is not touched

    /// The same text in the body of the document: every word of it is in
    /// the text of the PDF.
    ///
    /// The body is split by the paragraph splitter and not by the table
    /// splitter, so this case is the one that must not change.
    func testTheSameTextInTheBodyKeepsEveryWord() throws {
        let url = try write(
            LayoutFixture.document(paragraphs: [paragraph(Self.longText)]),
            named: "body-plain"
        )

        let words = try count(of: "가나다", in: url)
        XCTAssertEqual(words, 450, "the body lost \(450 - words) of its 450 words")

        let over = try linesOverTheBottom(of: url)
        XCTAssertTrue(
            over.isEmpty,
            "\(over.count) lines are drawn over the bottom of the content box"
        )
    }

    // MARK: - The rows after a cut row

    /// A table whose first row is taller than the page: every word of the
    /// row after it is in the text of the PDF, and so is every word of the
    /// paragraph that follows the table.
    ///
    /// The splitter of a `.table` table returned from inside the loop over
    /// the rows as soon as it had cut a row, so the rows after the cut row
    /// never became pieces of the table and their text was lost. This is
    /// a regression case: before the fix the
    /// table of two rows, the first one taller than the page, held
    /// `ROWTWO` 0 times out of 5.
    func testTheRowAfterACutRowKeepsEveryWord() throws {
        let url = try write(
            tableDocument(
                rows: [
                    [paragraph(Self.longText)],
                    [paragraph(String(repeating: "ROWTWO ", count: 5))]
                ],
                body: [paragraph(String(repeating: "NEXT ", count: 5))]
            ),
            named: "row-after-a-cut-row"
        )

        let words = try count(of: "ROWTWO", in: url)
        XCTAssertEqual(words, 5, "the row after the cut row lost \(5 - words) of its 5 words")

        let next = try count(of: "NEXT", in: url)
        XCTAssertEqual(next, 5, "the body after the table lost \(5 - next) of its 5 words")
    }

    // MARK: - A row that fits on a page of its own is not cut

    /// A table whose second row fits on a page of its own: the table takes
    /// two pages and no page holds a single line of the second row.
    ///
    /// The splitter cut a row before it tested that the rest of the row
    /// fits in the room of the page it lands on, so a row that fits on a
    /// page of its own was cut as well and the last line of it was left
    /// alone on a page of its own. This is a regression case: before
    /// the fix the table of a row of 200 points and a
    /// row of 250 points took three pages, with one line of the second row
    /// on the third.
    func testARowThatFitsOnAPageOfItsOwnIsNotCut() throws {
        let url = try write(
            tableDocument(rows: [
                [paragraph(String(repeating: "가나다 ", count: 160))],
                [paragraph(String(repeating: "라마바 ", count: 200))]
            ]),
            named: "row-that-fits"
        )

        let texts = try pageTexts(of: url)
        XCTAssertEqual(
            texts.count, 2,
            "the table took \(texts.count) pages instead of 2"
        )

        let counts = try lineCounts(of: url)
        for (number, count) in counts.enumerated() {
            let holdsSecondRow = texts[number].contains("라마바")
            XCTAssertFalse(
                holdsSecondRow && count == 1,
                "page \(number + 1) holds a single line of the second row"
            )
        }
    }
}
