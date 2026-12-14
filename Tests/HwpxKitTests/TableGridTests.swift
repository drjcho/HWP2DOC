// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// The table grid solver shared by the writers. Section 7 and section 9.
///
/// The DOCX writer and the layout engine must agree on the columns of a
/// table, so they share one solver. The test proves the two agree on the
/// column widths of the same table.
final class TableGridTests: XCTestCase {
    /// A table of three columns with a merged cell.
    func sampleTable() -> Table {
        Table(
            rowCount: 2,
            columnCount: 3,
            width: .hwp(30000),
            cells: [
                TableCell(row: 0, column: 0, width: .hwp(10000)),
                TableCell(row: 0, column: 1, width: .hwp(10000)),
                TableCell(row: 0, column: 2, width: .hwp(10000)),
                TableCell(row: 1, column: 0, width: .hwp(10000)),
                TableCell(row: 1, column: 1, columnSpan: 2, width: .hwp(20000)),
            ]
        )
    }

    /// The shared solver and the DOCX writer give the same column widths.
    func testTheDocxWriterAndTheSharedSolverAgree() {
        let table = sampleTable()
        let shared = TableGrid.solve(for: table)
        let docx = DocxTableGrid.solve(for: table)
        XCTAssertEqual(shared.columnCount, docx.columnCount)
        XCTAssertEqual(
            shared.widths.map { DocxUnits.twips(fromHwp: $0) },
            docx.widths,
            "the DOCX writer and the layout engine read the same grid"
        )
    }

    /// The widths the document gives for the columns win over the widths of
    /// the cells.
    func testTheColumnWidthsOfTheDocumentWin() {
        let table = Table(
            rowCount: 1,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                TableCell(row: 0, column: 0, width: .hwp(8000)),
                TableCell(row: 0, column: 1, width: .hwp(8000)),
            ],
            columnWidths: [.hwp(5000), .hwp(15000)]
        )
        let grid = TableGrid.solve(for: table)
        XCTAssertEqual(grid.widths, [5000, 15000])
    }

    /// A column no cell of its own gives keeps an even share of the table
    /// width.
    func testAColumnWithoutACellKeepsAnEvenShare() {
        let table = Table(
            rowCount: 1,
            columnCount: 3,
            width: .hwp(30000),
            cells: [TableCell(row: 0, column: 0, width: .hwp(10000))]
        )
        let grid = TableGrid.solve(for: table)
        XCTAssertEqual(grid.widths, [10000, 10000, 10000])
    }

    /// A cell that spans columns makes the grid wider than the column count
    /// the document says.
    func testASpanningCellMakesTheGridWider() {
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(20000),
            cells: [TableCell(row: 0, column: 0, columnSpan: 3, width: .hwp(20000))]
        )
        let grid = TableGrid.solve(for: table)
        XCTAssertEqual(grid.columnCount, 3)
    }

    /// The origin of a column is where the column before it ends.
    func testTheColumnOriginsFollowTheWidths() {
        let table = Table(
            rowCount: 1,
            columnCount: 3,
            width: .hwp(30000),
            cells: [
                TableCell(row: 0, column: 0, width: .hwp(10000)),
                TableCell(row: 0, column: 1, width: .hwp(5000)),
                TableCell(row: 0, column: 2, width: .hwp(15000)),
            ]
        )
        let grid = TableGrid.solve(for: table)
        XCTAssertEqual(grid.columnOrigins, [0, 10000, 15000])
        XCTAssertEqual(grid.totalWidth, 30000)
    }
}
