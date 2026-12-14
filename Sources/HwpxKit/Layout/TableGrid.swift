// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The grid of a table, solved once and used by every writer. Section 7 and
/// section 9.
///
/// The DOCX writer and the layout engine need the same answer for the same
/// table: which columns the table has, how wide each of them is and where
/// each column starts. The solver lives here so the two cannot drift apart.
///
/// The grid is solved from the cells: the number of columns is the largest
/// column a cell reaches, and the width of a column is the width of the
/// cells that span only it. A column no cell of its own gives keeps an even
/// share of the table width.
public struct TableGrid: Equatable, Sendable {
    /// The width of each column, in HWP units.
    public var widths: [Int]
    /// The number of columns.
    public var columnCount: Int

    public init(widths: [Int], columnCount: Int) {
        self.widths = widths
        self.columnCount = columnCount
    }

    /// The grid of a table.
    ///
    /// The cells that span only one column give the width of their column.
    /// The widths the document gives for the columns win over the widths of
    /// the cells. A column nothing gives keeps an even share of the table
    /// width, and a table with no width at all leaves the column at one
    /// unit, so the grid always has a positive width.
    public static func solve(for table: Table) -> TableGrid {
        let columnCount = max(table.columnCount, table.cells.map { $0.column + $0.columnSpan }.max() ?? 0)
        guard columnCount > 0 else { return TableGrid(widths: [], columnCount: 0) }
        var widths = [Int](repeating: 0, count: columnCount)
        for cell in table.cells where cell.columnSpan == 1 && cell.column < columnCount {
            let width = cell.width.hwpUnits
            if width > widths[cell.column] {
                widths[cell.column] = width
            }
        }
        // The widths the document gives for the columns win over the widths
        // of the cells.
        for (index, width) in table.columnWidths.enumerated() where index < columnCount {
            let hwp = width.hwpUnits
            if hwp > 0 { widths[index] = hwp }
        }
        let tableWidth = table.width.hwpUnits
        let missing = widths.filter { $0 == 0 }.count
        if missing > 0 && tableWidth > 0 {
            let known = widths.reduce(0, +)
            let share = max(1, (tableWidth - known) / missing)
            for index in widths.indices where widths[index] == 0 {
                widths[index] = share
            }
        }
        for index in widths.indices where widths[index] == 0 {
            widths[index] = 1
        }
        return TableGrid(widths: widths, columnCount: columnCount)
    }

    /// The left edge of each column, in HWP units.
    ///
    /// The first column starts at zero and every other column starts where
    /// the column before it ends.
    public var columnOrigins: [Int] {
        var origins = [Int]()
        origins.reserveCapacity(widths.count)
        var origin = 0
        for width in widths {
            origins.append(origin)
            origin += width
        }
        return origins
    }

    /// The width of the whole grid, in HWP units.
    public var totalWidth: Int {
        widths.reduce(0, +)
    }
}
