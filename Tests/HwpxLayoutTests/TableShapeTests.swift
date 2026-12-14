// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The shapes of a table that the layout must hold. Section 9, stage 5.
///
/// Every test states a rule of the specification and checks the layout
/// against it. The tests came out of an adversarial pass over the table
/// layout, and they hold the rules that pass found broken: the border fill
/// of the table reaches the cells that have none, and an edge that two
/// cells share is drawn once, with the wider of the two definitions, over
/// the whole length of the edge.
final class TableShapeTests: XCTestCase {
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
    private func cell(
        row: Int,
        column: Int,
        width: Int = 10000,
        height: Int = 0,
        rowSpan: Int = 1,
        columnSpan: Int = 1,
        text: String = "",
        margin: Insets? = nil,
        verticalAlign: VerticalAlignment = .top,
        borderFillID: Int? = nil
    ) -> TableCell {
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

    /// A border fill with the same border on every side.
    private func borderFill(_ id: Int, width: Double) -> BorderFill {
        BorderFill(
            id: id,
            borders: [
                BorderStyle(kind: .solid, width: width, color: 0),
                BorderStyle(kind: .solid, width: width, color: 0),
                BorderStyle(kind: .solid, width: width, color: 0),
                BorderStyle(kind: .solid, width: width, color: 0),
            ]
        )
    }

    // MARK: - 1: a cell that spans both rows and columns

    /// A cell that spans two rows and two columns covers the room of the
    /// four cells it covers, and the borders of the table follow it.
    func testACellThatSpansRowsAndColumns() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 20000, height: 4000, rowSpan: 2, columnSpan: 2, text: "가"),
            ]
        )
        let laid = layout(table)
        XCTAssertEqual(laid.rows.count, 2)
        XCTAssertEqual(laid.rows[0].cells.count, 1, "the merged cell is the only cell of the first row")
        let merged = try! XCTUnwrap(laid.rows[0].cells.first)
        XCTAssertEqual(merged.width, 200, accuracy: Self.tolerance, "the cell takes both columns")
        XCTAssertEqual(
            merged.height,
            laid.rows[0].height + laid.rows[1].height,
            accuracy: Self.tolerance,
            "the cell takes both rows"
        )
        XCTAssertEqual(merged.contentY, 0, accuracy: Self.tolerance, "the content starts at the top")
        // The second row holds no cell of its own, so the row has no height
        // of its own and the merged cell covers the whole table.
        XCTAssertEqual(
            laid.height,
            merged.height,
            accuracy: Self.tolerance,
            "the table is as tall as the merged cell"
        )
    }

    /// A merged cell that spans two rows and two columns, with other cells
    /// around it, keeps the room of the four cells it covers.
    func testAMergedCellKeepsTheRoomOfTheCellsItCovers() {
        let table = Table(
            rowCount: 3,
            columnCount: 3,
            width: .hwp(30000),
            cells: [
                cell(row: 0, column: 0, width: 20000, height: 4000, rowSpan: 2, columnSpan: 2, text: "가"),
                cell(row: 0, column: 2, width: 10000, height: 1000),
                cell(row: 1, column: 2, width: 10000, height: 1000),
                cell(row: 2, column: 0, width: 10000, height: 1000),
                cell(row: 2, column: 1, width: 10000, height: 1000),
                cell(row: 2, column: 2, width: 10000, height: 1000),
            ]
        )
        let laid = layout(table)
        let merged = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 0 })
        XCTAssertEqual(merged.width, 200, accuracy: Self.tolerance, "the cell takes both columns")
        XCTAssertEqual(
            merged.height,
            laid.rows[0].height + laid.rows[1].height,
            accuracy: Self.tolerance,
            "the cell takes both rows"
        )
        XCTAssertEqual(
            merged.originY + merged.height,
            laid.rows[2].originY,
            accuracy: Self.tolerance,
            "the merged cell ends where the third row begins"
        )
    }

    // MARK: - 2: a row span cell and a normal cell in the same row

    /// A row span cell and a normal cell of the same row both get the room
    /// they need, and the content of the spanning cell stays inside it.
    func testARowSpanCellAndANormalCellOfTheSameRow() {
        // The spanning cell needs 60 points and the normal cell of the same
        // row needs 10 points. The row cannot be shorter than either, so
        // the row that holds the spanning cell is at least 10 points and
        // the last row of the span takes the rest.
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, height: 6000, rowSpan: 2, text: "가"),
                cell(row: 0, column: 1, width: 10000, height: 1000),
                cell(row: 1, column: 1, width: 10000, height: 1000),
            ]
        )
        let laid = layout(table)
        let spanned = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 0 })
        XCTAssertEqual(spanned.height, 60, accuracy: Self.tolerance, "the spanning cell keeps its height")
        XCTAssertEqual(
            spanned.originY + spanned.height,
            laid.rows[1].originY + laid.rows[1].height,
            accuracy: Self.tolerance,
            "the spanning cell ends where the last row of the span ends"
        )
        // The content of the spanning cell sits inside the cell.
        XCTAssertGreaterThanOrEqual(
            spanned.contentY,
            spanned.originY,
            "the content does not start above the cell"
        )
        XCTAssertLessThanOrEqual(
            spanned.contentY + spanned.contentHeight,
            spanned.originY + spanned.height + Self.tolerance,
            "the content stays inside the cell"
        )
    }

    /// A row span cell whose content is taller than the normal cell of the
    /// same row keeps its own content inside the cell it spans.
    func testTheContentOfARowSpanCellStaysInsideTheCell() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, rowSpan: 2, text: "가나다라마바사아자차카타파하가나다라마바"),
                cell(row: 0, column: 1, width: 10000, height: 1000),
                cell(row: 1, column: 1, width: 10000, height: 1000),
            ]
        )
        let laid = layout(table)
        let spanned = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 0 })
        XCTAssertGreaterThanOrEqual(
            spanned.contentY,
            spanned.originY,
            "the content does not start above the cell"
        )
        XCTAssertLessThanOrEqual(
            spanned.contentY + spanned.contentHeight,
            spanned.originY + spanned.height + Self.tolerance,
            "the content stays inside the cell"
        )
    }

    // MARK: - 3: content taller than the declared height

    /// A cell whose content is taller than the height it declares gets a
    /// row that is tall enough for the content.
    func testACellTallerThanItsDeclaredHeightGrowsTheRow() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, height: 1000, rowSpan: 2, text: "가"),
                cell(row: 0, column: 1, width: 10000, height: 1000, text: "나나다라마바사아자차카타파하"),
                cell(row: 1, column: 1, width: 10000, height: 1000),
            ]
        )
        let laid = layout(table)
        let tall = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 1 })
        XCTAssertGreaterThanOrEqual(
            tall.height,
            tall.contentHeight,
            "the cell is at least as tall as its content"
        )
        XCTAssertGreaterThanOrEqual(
            laid.rows[0].height,
            tall.contentHeight,
            "the row is at least as tall as the content of the cell"
        )
    }

    /// A cell whose content is taller than the height it declares, in a row
    /// that also holds a row span cell, is neither clipped nor does it
    /// overflow the cell.
    func testTheContentIsNotClippedAndDoesNotOverflow() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, height: 1000, rowSpan: 2, text: "가"),
                cell(row: 0, column: 1, width: 10000, height: 1000, text: "나나다라마바사아자차카타파하가나다라"),
                cell(row: 1, column: 1, width: 10000, height: 1000),
            ]
        )
        let laid = layout(table)
        let tall = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 1 })
        XCTAssertGreaterThanOrEqual(
            tall.height,
            tall.contentHeight,
            "the cell is at least as tall as its content, the content is not clipped"
        )
        XCTAssertLessThanOrEqual(
            tall.contentY + tall.contentHeight,
            tall.originY + tall.height + Self.tolerance,
            "the content does not overflow the cell"
        )
        // The whole content is laid out, none of it is dropped.
        let text = try! XCTUnwrap(tall.paragraphs.first)
        let laidText = text.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
        XCTAssertEqual(laidText, "나나다라마바사아자차카타파하가나다라", "no content is clipped away")
    }

    // MARK: - 4: the shared vertical edge of a row span cell

    /// The vertical edge that a row span cell shares with the cell of the
    /// next row is drawn once, and it is the wider of the two definitions
    /// along its whole length.
    func testTheSharedVerticalEdgeIsDrawnOnce() {
        // The spanning cell has a border of 0.1 mm on every side, and the
        // cell of the next row has a border of 0.5 mm on its left, which is
        // the edge the two cells share.
        let document = Document(
            borderFills: [
                1: borderFill(1, width: 0.1),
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
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, height: 2000, rowSpan: 2, borderFillID: 1),
                cell(row: 0, column: 1, width: 10000, height: 1000, borderFillID: 1),
                cell(row: 1, column: 1, width: 10000, height: 1000, borderFillID: 2),
            ]
        )
        let laid = layout(table, document: document)
        let edges = TableBorders.edges(of: laid, document: document)
        let verticals = edges.filter { $0.kind == .left || $0.kind == .right }
        // The table has three vertical lines: the left of the column, the
        // shared one and the right of the table.
        XCTAssertEqual(
            verticals.count,
            3,
            "the shared edge is drawn once, got \(verticals.map { "\($0.kind)@\($0.from.x)" })"
        )
        // The shared edge carries the wider of the two definitions.
        let shared = verticals.filter { $0.from.x == 100 }
        XCTAssertEqual(shared.count, 1, "one edge at the place of the two cells")
        let edge = try! XCTUnwrap(shared.first)
        XCTAssertEqual(edge.border.width, 0.5, "the wider of the two definitions is drawn")
        // The edge covers the whole height of the spanning cell.
        XCTAssertEqual(
            edge.to.y - edge.from.y,
            laid.rows[0].height + laid.rows[1].height,
            accuracy: Self.tolerance,
            "the edge is as tall as the spanning cell"
        )
    }

    /// The horizontal edge between two rows is drawn once, even when the
    /// cell above spans two rows.
    func testTheHorizontalEdgeIsDrawnOnceAcrossARowSpan() {
        let document = Document(
            borderFills: [
                1: borderFill(1, width: 0.1),
            ]
        )
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000, height: 2000, rowSpan: 2, borderFillID: 1),
                cell(row: 0, column: 1, width: 10000, height: 1000, borderFillID: 1),
                cell(row: 1, column: 1, width: 10000, height: 1000, borderFillID: 1),
            ]
        )
        let laid = layout(table, document: document)
        let edges = TableBorders.edges(of: laid, document: document)
        let horizontals = edges.filter { $0.kind == .top || $0.kind == .bottom }
        // Two horizontal lines: the top of the table and the bottom of the
        // table. The line between the two rows exists only under the
        // second column, because the first column is a single cell that
        // spans both rows.
        let betweenRows = horizontals.filter { abs($0.from.y - laid.rows[1].originY) < Self.tolerance }
        XCTAssertEqual(
            betweenRows.count,
            1,
            "the line between the rows is drawn once, got \(betweenRows.count)"
        )
    }

    // MARK: - 5: a cell with no border fill of its own

    /// A cell that has no border fill of its own uses the border fill of
    /// the table.
    func testACellWithoutABorderFillUsesTheBorderFillOfTheTable() {
        let document = Document(
            borderFills: [
                1: borderFill(1, width: 0.2),
            ]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            borderFillID: 1,
            cells: [cell(row: 0, column: 0, text: "가")]
        )
        let laid = layout(table, document: document)
        let edges = TableBorders.edges(of: laid, document: document)
        XCTAssertEqual(
            edges.count,
            4,
            "the cell of the table has the four borders of the table, got \(edges.count)"
        )
    }

    /// The fill of the table reaches the cells that have no fill of their
    /// own.
    func testTheFillOfTheTableReachesTheCellsWithoutOne() {
        let document = Document(
            borderFills: [
                1: BorderFill(id: 1, fillColor: 0xFF0000),
            ]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            borderFillID: 1,
            cells: [cell(row: 0, column: 0, text: "가")]
        )
        let laid = layout(table, document: document)
        let fills = TableBorders.fills(of: laid, document: document)
        XCTAssertEqual(fills.count, 1, "the cell of the table has the fill of the table")
    }

    // MARK: - 6: a cell outside the grid

    /// A cell whose column is beyond the columns of the table does not
    /// crash and does not take a place it has no room for.
    func testACellBeyondTheGridDoesNotCrash() {
        let table = Table(
            rowCount: 1,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, width: 10000),
                cell(row: 0, column: 1, width: 10000),
                cell(row: 0, column: 5, width: 10000),
            ]
        )
        let laid = layout(table)
        XCTAssertGreaterThanOrEqual(laid.origins.count, 2)
        for cell in laid.cells {
            XCTAssertLessThanOrEqual(
                cell.originX + cell.width,
                laid.origins.last! + laid.widths.last! + Self.tolerance,
                "no cell reaches past the right edge of the grid"
            )
        }
    }

    /// A cell whose row is beyond the rows of the table does not crash.
    func testACellBeyondTheRowsDoesNotCrash() {
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            cells: [
                cell(row: 0, column: 0, width: 10000),
                cell(row: 9, column: 0, width: 10000),
            ]
        )
        let laid = layout(table)
        XCTAssertEqual(laid.rows.count, 10, "the table grows to hold the cell")
    }

    // MARK: - 7: vertical alignment with content taller than the cell

    /// The content of a cell that is taller than the cell does not start
    /// above the top of the cell, whatever the alignment is.
    func testTheContentOfATallCellDoesNotStartAboveTheCell() {
        for align in [VerticalAlignment.top, .center, .bottom] {
            let table = Table(
                rowCount: 1,
                columnCount: 1,
                width: .hwp(10000),
                cells: [
                    cell(
                        row: 0,
                        column: 0,
                        width: 10000,
                        height: 1000,
                        text: "가나다라마바사아자차카타파하가나다라마바",
                        verticalAlign: align
                    ),
                ]
            )
            let laid = layout(table)
            let cell = try! XCTUnwrap(laid.rows[0].cells.first)
            XCTAssertGreaterThanOrEqual(
                cell.contentY,
                cell.originY,
                "the content of a \(align) cell does not start above the cell"
            )
        }
    }

    /// The content of a cell with a row span that is taller than the cell
    /// does not start above the cell, whatever the alignment is.
    func testTheContentOfATallRowSpanCellDoesNotStartAboveTheCell() {
        for align in [VerticalAlignment.top, .center, .bottom] {
            let table = Table(
                rowCount: 2,
                columnCount: 2,
                width: .hwp(20000),
                cells: [
                    cell(
                        row: 0,
                        column: 0,
                        width: 10000,
                        rowSpan: 2,
                        text: "가나다라마바사아자차카타파하가나다라마바가나다라마바사아자차카타파하",
                        verticalAlign: align
                    ),
                    cell(row: 0, column: 1, width: 10000, height: 1000),
                    cell(row: 1, column: 1, width: 10000, height: 1000),
                ]
            )
            let laid = layout(table)
            let spanned = try! XCTUnwrap(laid.rows[0].cells.first { $0.column == 0 })
            XCTAssertGreaterThanOrEqual(
                spanned.contentY,
                spanned.originY,
                "the content of a \(align) row span cell does not start above the cell"
            )
        }
    }

    // MARK: - The order of the row span extra height

    /// The extra height of a row span cell goes to the last row of the
    /// span, and the result does not depend on the order of the cells.
    func testTheRowSpanExtraHeightDoesNotDependOnTheOrderOfTheCells() {
        func heights(_ cells: [TableCell]) -> [Double] {
            let table = Table(
                rowCount: 2,
                columnCount: 2,
                width: .hwp(20000),
                cells: cells
            )
            return layout(table).rows.map { $0.height }
        }
        let first = heights([
            cell(row: 0, column: 0, width: 10000, height: 6000, rowSpan: 2),
            cell(row: 0, column: 1, width: 10000, height: 1000),
            cell(row: 1, column: 1, width: 10000, height: 1000),
        ])
        let second = heights([
            cell(row: 1, column: 1, width: 10000, height: 1000),
            cell(row: 0, column: 1, width: 10000, height: 1000),
            cell(row: 0, column: 0, width: 10000, height: 6000, rowSpan: 2),
        ])
        XCTAssertEqual(first, second, "the order of the cells does not change the layout")
        XCTAssertEqual(first[0], 10, accuracy: Self.tolerance)
        XCTAssertEqual(first[1], 50, accuracy: Self.tolerance, "the extra height goes to the last row")
    }
}
