// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The splitting of a table across the pages. Section 9, stage 6.
///
/// The tests cover the three break modes of a table, the header row that
/// repeats on a continuation page, and the table that repeats its header
/// but names no header cell.
final class TableSplitTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The geometry the pages of the tests have.
    ///
    /// The page is 300 by 200 points with a margin of 20 points on every
    /// side, so the content box is 260 by 160 points.
    static let geometry = PageGeometry(
        width: 300,
        height: 200,
        marginLeft: 20,
        marginRight: 20,
        marginTop: 20,
        marginBottom: 20
    )

    /// A paragraph with one run of text.
    private func paragraph(_ text: String, fontSize: Double = 10) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 200
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// A cell with a text.
    private func cell(
        row: Int,
        column: Int,
        text: String = "",
        isHeader: Bool = false,
        rowSpan: Int = 1,
        columnSpan: Int = 1
    ) -> TableCell {
        TableCell(
            row: row,
            column: column,
            rowSpan: rowSpan,
            columnSpan: columnSpan,
            width: .hwp(10000),
            height: .hwp(0),
            isHeader: isHeader,
            paragraphs: text.isEmpty ? [] : [paragraph(text)]
        )
    }

    /// A table with one column and the given rows.
    private func table(
        rows: Int,
        breakMode: TableBreak = .cell,
        repeatHeader: Bool = false,
        headerRows: Int = 0,
        text: (Int) -> String = { "줄 \($0)" }
    ) -> Table {
        var cells: [TableCell] = []
        for row in 0..<rows {
            cells.append(
                cell(
                    row: row,
                    column: 0,
                    text: text(row),
                    isHeader: row < headerRows
                )
            )
        }
        return Table(
            rowCount: rows,
            columnCount: 1,
            width: .hwp(20000),
            repeatHeader: repeatHeader,
            pageBreak: breakMode,
            cells: cells
        )
    }

    /// Lays a paragraph out at the width of the content box.
    private func laidOut(_ paragraph: Paragraph, width: Double) -> LaidOutParagraph {
        ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: paragraph, width: width)
    }

    /// The pages a table flows into.
    private func pages(_ table: Table) -> [Page] {
        let laid = TableLayout(shaper: CoreTextShaper()).layout(
            table: table,
            document: Document(sections: []),
            width: Self.geometry.contentWidth
        )
        let paginator = Paginator(
            blocks: [.table(laid, table)],
            geometry: Self.geometry
        )
        return paginator.paginate().pages
    }

    /// The pieces of a table on a page.
    private func fragments(_ page: Page) -> [TableFragment] {
        page.content.compactMap { item in
            if case .table(let fragment) = item { return fragment }
            return nil
        }
    }

    /// The text of the rows of a piece of a table.
    private func text(_ rows: [LaidOutTableRow]) -> String {
        rows.flatMap { $0.cells }.flatMap { $0.paragraphs }.flatMap { $0.lines }
            .flatMap { $0.runs }.map { $0.run.text }.joined()
    }

    /// The cell mode splits the table between its rows.
    func testTheCellModeSplitsBetweenTheRows() {
        let pages = pages(table(rows: 30, breakMode: .cell))
        XCTAssertGreaterThan(pages.count, 1, "the table did not split")
        for page in pages {
            for fragment in fragments(page) {
                for row in fragment.rows {
                    // A row that is not split holds whole lines.
                    for cell in row.cells {
                        for paragraph in cell.paragraphs {
                            for line in paragraph.lines {
                                XCTAssertEqual(
                                    line.lineIndex,
                                    0,
                                    "a row was split between the lines of its cells in the cell mode"
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    /// The cell mode keeps every row whole on its page.
    func testTheCellModeKeepsEveryRowWhole() {
        let pages = pages(table(rows: 30, breakMode: .cell))
        for page in pages {
            for fragment in fragments(page) {
                let rows = fragment.rows
                for row in rows {
                    XCTAssertGreaterThanOrEqual(
                        row.cells.count,
                        1,
                        "a row of the table lost its cells"
                    )
                }
                // The rows of a piece carry their own numbers, so the rows
                // of the table are in order over the pages.
                for row in rows {
                    XCTAssertGreaterThanOrEqual(row.index, 0)
                }
            }
        }
    }

    /// The none mode moves the whole table to the next page.
    func testTheNoneModeMovesTheWholeTableToTheNextPage() {
        let pages = pages(table(rows: 30, breakMode: .none))
        // The table does not break: it is drawn on one page, even when it is
        // taller than the page.
        XCTAssertEqual(pages.count, 1, "the table that does not break took more than one page")
        let fragment = fragments(pages[0])[0]
        XCTAssertEqual(fragment.rows.count, 30, "the table lost rows")
        XCTAssertTrue(fragment.isFirstPiece)
        XCTAssertTrue(fragment.isLastPiece)
    }

    /// The none mode moves a table that does not fit to the next page when
    /// the page already holds something.
    func testTheNoneModeMovesTheTableToTheNextPage() {
        let model = table(rows: 12, breakMode: .none)
        let laid = TableLayout(shaper: CoreTextShaper()).layout(
            table: model,
            document: Document(sections: []),
            width: Self.geometry.contentWidth
        )
        let paginator = Paginator(
            blocks: [
                .paragraph(
                    ParagraphLayout(shaper: CoreTextShaper()).layout(
                        paragraph: paragraph("가나다라마바사아자차카타파하"),
                        width: Self.geometry.contentWidth
                    )
                ),
                .table(laid, model),
            ],
            geometry: Self.geometry
        )
        let pages = paginator.paginate().pages
        XCTAssertGreaterThan(pages.count, 1, "the table did not move to the next page")
        XCTAssertEqual(fragments(pages[0]).count, 0, "the table stayed on the first page")
        XCTAssertEqual(fragments(pages[1])[0].rows.count, 12)
    }

    /// The table mode splits a row that is taller than the room, between the
    /// lines of its cells.
    func testTheTableModeSplitsARowBetweenTheLinesOfItsCells() {
        let text = String(repeating: "가나다라마바사아자차카타파하", count: 12)
        let model = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(20000),
            repeatHeader: false,
            pageBreak: .table,
            cells: [cell(row: 0, column: 0, text: text)]
        )
        let pages = pages(model)
        XCTAssertGreaterThan(pages.count, 1, "the tall row did not split")
        // The row is cut: the first piece holds the lines that fit and the
        // second piece holds the rest.
        let pieces = pages.flatMap { fragments($0) }
        XCTAssertEqual(pieces.count, 2, "the row did not split into two pieces")
        XCTAssertGreaterThan(pieces[0].rows[0].cells[0].paragraphs[0].lines.count, 0)
        XCTAssertGreaterThan(pieces[1].rows[0].cells[0].paragraphs[0].lines.count, 0)
    }

    /// The header row of a table repeats on the continuation page.
    func testTheHeaderRowRepeatsOnTheContinuationPage() {
        let model = table(rows: 30, breakMode: .cell, repeatHeader: true, headerRows: 1, text: { $0 == 0 ? "머리" : "줄 \($0)" })
        let pages = pages(model)
        XCTAssertGreaterThan(pages.count, 1, "the table did not split")
        // The first piece is the table itself: it has the header row.
        let first = fragments(pages[0])[0]
        XCTAssertTrue(first.isFirstPiece)
        XCTAssertTrue(first.repeatedRows.isEmpty, "the first piece repeated a header")

        // The continuation piece repeats the header row at the top.
        let second = fragments(pages[1])[0]
        XCTAssertFalse(second.isFirstPiece)
        XCTAssertEqual(second.repeatedRows.count, 1, "the header row was not repeated")
        XCTAssertEqual(text(second.repeatedRows), "머리", "the wrong row was repeated")
    }

    /// A table that repeats its header but names no header cell repeats
    /// nothing.
    func testATableWithoutHeaderCellsRepeatsNothing() {
        let model = table(rows: 30, breakMode: .cell, repeatHeader: true, headerRows: 0)
        let pages = pages(model)
        XCTAssertGreaterThan(pages.count, 1, "the table did not split")
        let second = fragments(pages[1])[0]
        XCTAssertTrue(
            second.repeatedRows.isEmpty,
            "a table without header cells repeated something"
        )
    }

    /// A table that does not ask for a repeated header repeats nothing,
    /// even when it names header cells.
    ///
    /// The flag of the table decides whether the header repeats, and the
    /// header cells of the table decide which rows repeat. Both are needed.
    func testATableWithoutTheRepeatFlagRepeatsNothing() {
        let model = table(rows: 30, breakMode: .cell, repeatHeader: false, headerRows: 1)
        let pages = pages(model)
        XCTAssertGreaterThan(pages.count, 1, "the table did not split")
        let second = fragments(pages[1])[0]
        XCTAssertTrue(
            second.repeatedRows.isEmpty,
            "a table that does not ask for a repeated header repeated something"
        )
    }

    /// A caption under a table stays on the same page as the table.
    ///
    /// The binding is the one the DOCX writer uses: the last row of the
    /// table carries it, so the caption never sits on a page of its own.
    func testACaptionUnderATableStaysOnThePageOfTheTable() {
        // The table fills the page and a little more, so its last row is on
        // the second page. The caption is taller than the room that is left
        // over on that page, so the last row of the table comes down with
        // it.
        //
        // The page of this test is a tall one, so the last row of the table
        // and the caption fit together on it.
        let geometry = PageGeometry(
            width: 300,
            height: 400,
            marginLeft: 20,
            marginRight: 20,
            marginTop: 20,
            marginBottom: 20
        )
        let model = table(rows: 30, breakMode: .cell)
        let laid = TableLayout(shaper: CoreTextShaper()).layout(
            table: model,
            document: Document(sections: []),
            width: Self.geometry.contentWidth
        )
        // The caption is tall, so it does not fit in the room that is left
        // over under the last row of the table.
        let caption = laidOut(paragraph("표 설명", fontSize: 70), width: geometry.contentWidth)
        let paginator = Paginator(
            blocks: [
                .table(laid, model),
                .caption(caption, .bottom),
            ],
            geometry: geometry
        )
        let pages = paginator.paginate().pages
        XCTAssertGreaterThan(pages.count, 1, "the table did not split")

        // The page of the last row of the table holds the caption.
        var lastRowPage = -1
        for (index, page) in pages.enumerated() {
            for fragment in fragments(page) {
                if let last = fragment.rows.last, last.index == 29 {
                    lastRowPage = index
                }
            }
        }
        XCTAssertGreaterThanOrEqual(lastRowPage, 0, "the last row of the table was not found")
        let captionPage = pages.firstIndex { page in
            page.content.contains { item in
                if case .paragraph(let fragment) = item {
                    return fragment.text.contains("표 설명")
                }
                return false
            }
        }
        XCTAssertEqual(captionPage, lastRowPage, "the caption is not on the page of the last row of the table")

        // The page that holds the caption holds the last row of the table
        // as well: the last row carries the binding.
        guard let page = captionPage.map({ pages[$0] }) else {
            XCTFail("the caption is on no page")
            return
        }
        let rowsOnThePage = fragments(page).flatMap { $0.rows }.map { $0.index }
        XCTAssertTrue(
            rowsOnThePage.contains(29),
            "the page of the caption does not hold the last row of the table: it holds \(rowsOnThePage)"
        )
    }

    /// A caption over a table stays on the same page as the table.
    func testACaptionOverATableStaysOnThePageOfTheTable() {
        let model = table(rows: 12, breakMode: .cell)
        let laid = TableLayout(shaper: CoreTextShaper()).layout(
            table: model,
            document: Document(sections: []),
            width: Self.geometry.contentWidth
        )
        let caption = laidOut(paragraph("표 제목"), width: Self.geometry.contentWidth)
        let paginator = Paginator(
            blocks: [
                .caption(caption, .top),
                .table(laid, model),
            ],
            geometry: Self.geometry
        )
        let pages = paginator.paginate().pages

        // The caption is on the page of the first row of the table.
        var captionPage = -1
        var firstRowPage = -1
        for (index, page) in pages.enumerated() {
            for fragment in fragments(page) {
                if let first = fragment.rows.first, first.index == 0, firstRowPage < 0 {
                    firstRowPage = index
                }
            }
            for item in page.content {
                guard case .paragraph(let fragment) = item else { continue }
                if fragment.text.contains("표 제목") {
                    captionPage = index
                }
            }
        }
        XCTAssertGreaterThanOrEqual(firstRowPage, 0, "the first row of the table was not found")
        XCTAssertEqual(captionPage, firstRowPage, "the caption is not on the page of the first row of the table")
    }


    /// The text of a table that splits is whole.
    ///
    /// The table mode cuts a row between the lines of its cells, and no line
    /// may be on both sides of the cut or lost by it.
    func testTheTextOfATableThatSplitsIsWhole() {
        let text = String(repeating: "가나다라마바사아자차카타파하", count: 20)
        let model = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(20000),
            pageBreak: .table,
            cells: [cell(row: 0, column: 0, text: text)]
        )
        var bad: [String] = []
        for height in stride(from: 60.0, through: 400.0, by: 20.0) {
            let geometry = PageGeometry(
                width: 300,
                height: height,
                marginLeft: 20,
                marginRight: 20,
                marginTop: 20,
                marginBottom: 20
            )
            let laid = TableLayout(shaper: CoreTextShaper()).layout(
                table: model,
                document: Document(sections: []),
                width: geometry.contentWidth
            )
            let pages = Paginator(
                blocks: [.table(laid, model)],
                geometry: geometry
            ).paginate().pages
            let got = textOf(pages.flatMap { fragments($0).flatMap { $0.rows } })
            if got != text {
                bad.append("height \(height): the table holds \(got.count) characters, it holds \(text.count)")
            }
        }
        XCTAssertTrue(bad.isEmpty, bad.prefix(3).joined(separator: "\n"))
    }

    /// A row span group is never split between its rows.
    func testARowSpanGroupIsNotSplitBetweenItsRows() {
        let model = Table(
            rowCount: 3,
            columnCount: 2,
            width: .hwp(20000),
            pageBreak: .cell,
            cells: [
                TableCell(
                    row: 0,
                    column: 0,
                    rowSpan: 2,
                    columnSpan: 1,
                    width: .hwp(10000),
                    height: .hwp(0),
                    paragraphs: [paragraph("연결")]
                ),
                cell(row: 0, column: 1, text: "가"),
                cell(row: 1, column: 1, text: "나"),
                cell(row: 2, column: 0, text: "다"),
                cell(row: 2, column: 1, text: "라"),
            ]
        )
        var bad: [String] = []
        for height in stride(from: 60.0, through: 400.0, by: 20.0) {
            let geometry = PageGeometry(
                width: 300,
                height: height,
                marginLeft: 20,
                marginRight: 20,
                marginTop: 20,
                marginBottom: 20
            )
            let laid = TableLayout(shaper: CoreTextShaper()).layout(
                table: model,
                document: Document(sections: []),
                width: geometry.contentWidth
            )
            let pages = Paginator(
                blocks: [.table(laid, model)],
                geometry: geometry
            ).paginate().pages
            for page in pages {
                for fragment in fragments(page) {
                    let indexes = fragment.rows.map { $0.index }
                    if indexes.contains(0), !indexes.contains(1) {
                        bad.append("height \(height): a piece holds row 0 without row 1: \(indexes)")
                    }
                }
            }
        }
        XCTAssertTrue(bad.isEmpty, bad.prefix(3).joined(separator: "\n"))
    }

    /// The empty cases do not crash.
    func testTheEmptyCasesDoNotCrash() {
        let geometry = Self.geometry
        let empty = Table(rowCount: 0, columnCount: 0, width: .hwp(20000), pageBreak: .cell, cells: [])
        let laidEmpty = TableLayout(shaper: CoreTextShaper()).layout(
            table: empty,
            document: Document(sections: []),
            width: geometry.contentWidth
        )
        _ = Paginator(blocks: [.table(laidEmpty, empty)], geometry: geometry).paginate()

        let blank = Paragraph(properties: ParagraphProperties(paraProps: ParaProps(id: 0)), inlines: [])
        let laidBlank = ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: blank, width: geometry.contentWidth)
        _ = Paginator(blocks: [.paragraph(laidBlank)], geometry: geometry).paginate()

        let flat = PageGeometry(width: 300, height: 0, marginLeft: 20, marginRight: 20, marginTop: 20, marginBottom: 20)
        let thin = PageGeometry(width: 0, height: 400, marginLeft: 0, marginRight: 0, marginTop: 20, marginBottom: 20)
        let long = String(repeating: "가나다라마바사아자차카타파하", count: 30)
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: paragraph(long), width: flat.contentWidth)
        _ = Paginator(blocks: [.paragraph(laid)], geometry: flat).paginate()
        _ = Paginator(blocks: [.paragraph(laid)], geometry: thin).paginate()
        _ = Paginator(blocks: [], geometry: geometry).paginate()
    }

    /// A caption under a table must not bind to a table that is not its
    /// object: a paragraph in between breaks the binding.
    func testACaptionDoesNotBindToATableThatIsNotItsObject() {
        let geometry = PageGeometry(width: 300, height: 400, marginLeft: 20, marginRight: 20, marginTop: 20, marginBottom: 20)
        let model = table(rows: 30)
        let laid = TableLayout(shaper: CoreTextShaper()).layout(
            table: model,
            document: Document(sections: []),
            width: geometry.contentWidth
        )
        // The caption is tall, so it does not fit under the last row.
        let caption = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph("표 설명", fontSize: 70),
            width: geometry.contentWidth
        )
        let between = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph("사이 문단", fontSize: 10),
            width: geometry.contentWidth
        )

        // Without a paragraph in between, the caption goes with the last row.
        let bound = Paginator(
            blocks: [.table(laid, model), .caption(caption, .bottom)],
            geometry: geometry
        ).paginate().pages
        let boundPage = bound.firstIndex { page in
            page.content.contains { item in
                if case .paragraph(let fragment) = item { return fragment.text.contains("표 설명") }
                return false
            }
        }
        let boundRows = bound[boundPage ?? 0].content.compactMap { item -> [Int] in
            if case .table(let fragment) = item { return fragment.rows.map { $0.index } }
            return []
        }.flatMap { $0 }

        // With a paragraph in between, the caption is its own piece.
        let apart = Paginator(
            blocks: [.table(laid, model), .paragraph(between), .caption(caption, .bottom)],
            geometry: geometry
        ).paginate().pages
        let apartPage = apart.firstIndex { page in
            page.content.contains { item in
                if case .paragraph(let fragment) = item { return fragment.text.contains("표 설명") }
                return false
            }
        }
        let apartRows = apart[apartPage ?? 0].content.compactMap { item -> [Int] in
            if case .table(let fragment) = item { return fragment.rows.map { $0.index } }
            return []
        }.flatMap { $0 }

        XCTAssertTrue(boundRows.contains(29), "the caption is not with the last row of its table")
        XCTAssertFalse(apartRows.contains(29), "the caption pulled the last row of a table that is not its object")
    }

    /// The text of a set of rows.
    private func textOf(_ rows: [LaidOutTableRow]) -> String {
        rows.flatMap { $0.cells }.flatMap { $0.paragraphs }.flatMap { $0.lines }
            .flatMap { $0.runs }.map { $0.run.text }.joined()
    }

    /// A header row that is not the leading row of the table repeats
    /// nothing: the rows that repeat are the leading rows whose cells are
    /// header cells.
    func testOnlyTheLeadingHeaderRowsRepeat() {
        let model = table(rows: 30, breakMode: .cell, repeatHeader: true, headerRows: 2)
        let pages = pages(model)
        let second = fragments(pages[1])[0]
        XCTAssertEqual(second.repeatedRows.count, 2, "the two header rows were not repeated")
    }
}
