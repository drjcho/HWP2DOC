// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The table layout of section 9, stage 5.
///
/// The tests cover a table without spans, a table with merged cells in both
/// directions, the border styles, the fill, the row height rule including a
/// row span giving the room it has left to its last row, and the vertical
/// alignment.
final class TableLayoutTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A paragraph with one run of text.
    private func paragraph(_ text: String, fontSize: Double = 10) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 160
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// A cell with a text and a width in HWP units.
    private func cell(row: Int, column: Int, width: Int = 10000, height: Int = 0, rowSpan: Int = 1, columnSpan: Int = 1, text: String = "", margin: Insets? = nil, verticalAlign: VerticalAlignment = .top, borderFillID: Int? = nil) -> TableCell {
        TableCell(
            row: row,
            column: column,
            rowSpan: rowSpan,
            columnSpan: columnSpan,
            width: .hwp(width),
            height: .hwp(height),
            margin: margin,
            borderFillID: borderFillID,
            verticalAlign: verticalAlign,
            paragraphs: text.isEmpty ? [] : [paragraph(text)]
        )
    }

    /// Lays a table out.
    private func layout(
        _ table: Table,
        document: Document = Document(sections: []),
        width: Double = 300
    ) -> LaidOutTable {
        TableLayout(shaper: CoreTextShaper()).layout(
            table: table,
            document: document,
            width: width
        )
    }

    /// A table without spans lays its cells out in the columns of the grid.
    func testATableWithoutSpans() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, text: "가"),
                cell(row: 0, column: 1, text: "나"),
                cell(row: 1, column: 0, text: "다"),
                cell(row: 1, column: 1, text: "라"),
            ]
        )
        let laid = layout(table)
        XCTAssertEqual(laid.rows.count, 2)
        XCTAssertEqual(laid.rows[0].cells.count, 2)
        XCTAssertEqual(laid.widths[0], 100, accuracy: Self.tolerance)
        XCTAssertEqual(laid.widths[1], 100, accuracy: Self.tolerance)
        XCTAssertEqual(laid.origins[0], 0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.origins[1], 100, accuracy: Self.tolerance)
        XCTAssertEqual(laid.rows[1].originY, laid.rows[0].height, accuracy: Self.tolerance)
    }

    /// The columns of the table come from the solver the DOCX writer uses.
    func testTheColumnsComeFromTheSharedSolver() {
        let table = Table(
            rowCount: 1,
            columnCount: 3,
            width: .hwp(30000),
            cells: [
                cell(row: 0, column: 0, width: 10000),
                cell(row: 0, column: 1, width: 10000),
                cell(row: 0, column: 2, width: 10000),
            ]
        )
        let shared = TableGrid.solve(for: table)
        let docx = DocxTableGrid.solve(for: table)
        let laid = layout(table)
        XCTAssertEqual(
            laid.widths.map { Int(($0 * 100).rounded()) },
            shared.widths,
            "the layout uses the grid of the shared solver"
        )
        XCTAssertEqual(
            shared.widths.map { DocxUnits.twips(fromHwp: $0) },
            docx.widths,
            "the DOCX writer and the layout read the same grid"
        )
    }

    /// A cell that spans columns takes the room of every column it covers.
    func testACellThatSpansColumnsTakesTheRoomOfTheColumns() {
        let table = Table(
            rowCount: 1,
            columnCount: 3,
            width: .hwp(30000),
            cells: [
                cell(row: 0, column: 0, width: 30000, columnSpan: 3),
            ]
        )
        let laid = layout(table)
        let cell = try! XCTUnwrap(laid.rows[0].cells.first)
        XCTAssertEqual(cell.width, 300, accuracy: Self.tolerance, "the cell covers the whole table")
    }

    /// A cell that spans rows covers the rows it spans.
    func testACellThatSpansRowsCoversThem() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, rowSpan: 2),
                cell(row: 0, column: 1, width: 10000),
                cell(row: 1, column: 1, width: 10000),
            ]
        )
        let laid = layout(table)
        let spanned = try! XCTUnwrap(laid.rows[0].cells.first)
        XCTAssertEqual(spanned.rowSpan, 2)
        XCTAssertEqual(
            spanned.height,
            laid.rows[0].height + laid.rows[1].height,
            accuracy: Self.tolerance,
            "the cell covers the two rows"
        )
        // The second row holds only the cell of the second column.
        XCTAssertEqual(laid.rows[1].cells.count, 1)
    }

    /// The height of a row is the larger of the declared height and the
    /// height the content needs.
    func testTheHeightOfARowIsTheLargerOfTheTwo() {
        let table = Table(
            rowCount: 2,
            columnCount: 1,
            width: .hwp(10000),
            cells: [
                cell(row: 0, column: 0, height: 5000, text: "가"),
                cell(row: 1, column: 0, text: "나"),
            ]
        )
        let laid = layout(table)
        // The declared height of 5000 HWP units is 50 points, and the
        // content of one line of 10 point text needs 16 points.
        XCTAssertEqual(laid.rows[0].height, 50, accuracy: Self.tolerance, "the declared height wins")
        XCTAssertEqual(laid.rows[1].height, 16, accuracy: Self.tolerance, "the content decides")
    }

    /// A cell that spans rows gives the room it has left to its last row.
    func testARowSpanGivesTheExtraHeightToItsLastRow() {
        // The first cell spans two rows and needs 60 points, and the row
        // below it holds a cell of 10 points. The spanning cell has 50
        // points more than the rows it covers, so the last row is taller.
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, height: 6000, rowSpan: 2),
                cell(row: 0, column: 1, height: 1000),
                cell(row: 1, column: 1, height: 1000),
            ]
        )
        let laid = layout(table)
        XCTAssertEqual(laid.rows[0].height, 10, accuracy: Self.tolerance)
        XCTAssertEqual(laid.rows[1].height, 50, accuracy: Self.tolerance, "the extra height goes to the last row")
    }

    /// The text of a cell sits at the top, the middle or the bottom of the
    /// cell.
    func testTheVerticalAlignmentOfACell() {
        for (align, expected) in [
            (VerticalAlignment.top, 0.0),
            (.center, 50.0),
            (.bottom, 100.0),
        ] {
            let table = Table(
                rowCount: 1,
                columnCount: 1,
                width: .hwp(10000),
                cells: [
                    cell(row: 0, column: 0, height: 11600, text: "가", verticalAlign: align),
                ]
            )
            let laid = layout(table)
            let cell = try! XCTUnwrap(laid.rows[0].cells.first)
            XCTAssertEqual(cell.height, 116, accuracy: Self.tolerance)
            XCTAssertEqual(cell.contentHeight, 16, accuracy: Self.tolerance)
            XCTAssertEqual(cell.contentY, expected, accuracy: Self.tolerance, "the content of the cell")
        }
    }

    /// The paragraphs of a cell are laid out at the inner width of the cell,
    /// which is the width of the cell minus its margins.
    func testTheCellContentIsLaidOutAtTheInnerWidth() {
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            cells: [
                cell(
                    row: 0,
                    column: 0,
                    width: 10000,
                    text: "가나다라마바사아자차카타파하가나다라마바",
                    margin: Insets(left: .hwp(500), right: .hwp(500), top: .hwp(0), bottom: .hwp(0))
                ),
            ]
        )
        let laid = layout(table)
        let cell = try! XCTUnwrap(laid.rows[0].cells.first)
        XCTAssertEqual(cell.width, 100, accuracy: Self.tolerance)
        XCTAssertEqual(cell.innerWidth, 90, accuracy: Self.tolerance, "the margins come off the width")
        let text = try! XCTUnwrap(cell.paragraphs.first)
        let line = try! XCTUnwrap(text.lines.first)
        XCTAssertLessThanOrEqual(line.width, 90 + Self.tolerance, "the text fits the inner width")
    }

    /// The fill of a cell is drawn before the content and the borders.
    func testTheFillOfACell() {
        let document = Document(
            borderFills: [
                1: BorderFill(id: 1, fillColor: 0xFF0000),
            ]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            cells: [cell(row: 0, column: 0, text: "가", borderFillID: 1)]
        )
        let laid = layout(table, document: document)
        let fills = TableBorders.fills(of: laid, document: document)
        XCTAssertEqual(fills.count, 1)
        XCTAssertEqual(fills[0].rect.width, 100, accuracy: Self.tolerance)
        XCTAssertEqual(fills[0].color.red, 1, accuracy: 0.001)
        XCTAssertEqual(fills[0].color.green, 0, accuracy: 0.001)
    }

    /// An edge that two cells share is drawn once, with the wider of the two
    /// border definitions.
    func testASharedEdgeIsDrawnOnceWithTheWiderBorder() {
        // The first cell has a border of 0.1 mm on every side, and the
        // second cell has a border of 0.5 mm on its left, which is the edge
        // the two cells share.
        let document = Document(
            borderFills: [
                1: BorderFill(
                    id: 1,
                    borders: [
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                    ]
                ),
                2: BorderFill(
                    id: 2,
                    borders: [
                        BorderStyle(kind: .solid, width: 0.5, color: 0),
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                        BorderStyle(kind: .solid, width: 0.1, color: 0),
                    ]
                ),
            ]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, borderFillID: 1),
                cell(row: 0, column: 1, width: 10000, borderFillID: 2),
            ]
        )
        let laid = layout(table, document: document)
        let edges = TableBorders.edges(of: laid, document: document)
        // The two cells share one vertical edge, so the edge is drawn once:
        // the table has three vertical edges, the left, the shared one and
        // the right.
        let verticals = edges.filter { $0.kind == .left || $0.kind == .right }
        XCTAssertEqual(verticals.count, 3, "the left, the shared edge and the right")
        // The shared edge is drawn once, at the place of the two cells.
        let shared = try! XCTUnwrap(verticals.first { $0.from.x == 100 })
        XCTAssertEqual(shared.border.width, 0.5, "the wider of the two definitions is drawn")
        XCTAssertEqual(shared.from.x, 100, accuracy: Self.tolerance)
    }

    /// The border styles of section 9 map to the styles of the canvas.
    func testTheBorderStyles() {
        XCTAssertEqual(TableBorders.style(of: BorderStyle(kind: .solid)), .solid)
        XCTAssertEqual(TableBorders.style(of: BorderStyle(kind: .dashed)), .dashed)
        XCTAssertEqual(TableBorders.style(of: BorderStyle(kind: .dotted)), .dotted)
        XCTAssertEqual(TableBorders.style(of: BorderStyle(kind: .dashDot)), .dashDot)
        XCTAssertEqual(TableBorders.style(of: BorderStyle(kind: .double)), .double)
        XCTAssertEqual(TableBorders.style(of: BorderStyle(kind: .none)), .none)
    }

    /// A definition with a diagonal draws the diagonal.
    func testTheDiagonalsOfACell() {
        let document = Document(
            borderFills: [
                1: BorderFill(
                    id: 1,
                    diagonalDown: BorderStyle(kind: .solid, width: 0.1, color: 0)
                ),
            ]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            cells: [cell(row: 0, column: 0, borderFillID: 1)]
        )
        let laid = layout(table, document: document)
        let diagonals = TableBorders.diagonals(of: laid, document: document)
        XCTAssertEqual(diagonals.count, 1)
        XCTAssertEqual(diagonals[0].from.x, 0, accuracy: Self.tolerance)
        XCTAssertEqual(diagonals[0].to.x, 100, accuracy: Self.tolerance)
    }

    /// A table with merged cells in both directions lays out.
    func testATableWithMergedCellsInBothDirections() {
        let table = Table(
            rowCount: 3,
            columnCount: 3,
            width: .hwp(30000),
            cells: [
                cell(row: 0, column: 0, width: 10000, text: "가"),
                cell(row: 0, column: 1, width: 20000, columnSpan: 2, text: "나"),
                cell(row: 1, column: 0, width: 10000, rowSpan: 2, text: "다"),
                cell(row: 1, column: 1, width: 10000, text: "라"),
                cell(row: 1, column: 2, width: 10000, text: "마"),
                cell(row: 2, column: 2, width: 10000, text: "바"),
            ]
        )
        let laid = layout(table)
        XCTAssertEqual(laid.rows.count, 3)
        XCTAssertEqual(laid.rows[0].cells.count, 2, "the first row has two cells")
        XCTAssertEqual(laid.rows[1].cells.count, 3)
        XCTAssertEqual(laid.rows[2].cells.count, 1, "the last row has one cell")
        // The cell that spans two columns takes the room of both.
        let wide = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 1 })
        XCTAssertEqual(wide.width, 200, accuracy: Self.tolerance)
    }
}
