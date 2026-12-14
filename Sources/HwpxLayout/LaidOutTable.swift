// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// An array that answers for an index that is out of its bounds.
extension Array {
    /// The element at the index, or nothing when the index is out of the
    /// bounds of the array.
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

/// A table that has been laid out. Section 9, stage 5.
///
/// The table is a list of rows, and every row is a list of cells. A cell
/// that spans rows or columns covers the room of the cells it covers, and
/// the borders of the table are drawn from the border fill of the cells.
struct LaidOutTable: Equatable, Sendable {
    /// The rows of the table.
    var rows: [LaidOutTableRow]
    /// The grid of the table, as the solver of `HwpxKit` solved it.
    var grid: TableGrid
    /// The width of each column, in points.
    var widths: [Double]
    /// The left edge of each column, in points.
    var origins: [Double]
    /// The width of the table.
    var width: Double
    /// The height of the table.
    var height: Double
    /// The border fill the table refers to.
    var borderFillID: Int?

    init(
        rows: [LaidOutTableRow],
        grid: TableGrid,
        widths: [Double],
        origins: [Double],
        width: Double,
        height: Double,
        borderFillID: Int? = nil
    ) {
        self.rows = rows
        self.grid = grid
        self.widths = widths
        self.origins = origins
        self.width = width
        self.height = height
        self.borderFillID = borderFillID
    }

    /// Every cell of the table, in the order of the rows.
    var cells: [LaidOutTableCell] {
        rows.flatMap { $0.cells }
    }

    /// The top edge of a row, in points.
    ///
    /// A row that the table does not have has the bottom edge of the last
    /// row the table has, so the edge of a table that ends there is drawn
    /// at the bottom of the table.
    func originY(ofRow row: Int) -> Double? {
        guard row < rows.count else {
            guard let last = rows.last else { return nil }
            return last.originY + last.height
        }
        return rows[row].originY
    }

    /// The right edge of the grid, in points.
    ///
    /// The grid may be narrower than the width the table was given, so the
    /// right edge is the end of the last column and not the width.
    var gridRight: Double {
        guard let last = origins.last else { return 0 }
        return last + (widths.last ?? 0)
    }
}

/// A row of a table that has been laid out.
struct LaidOutTableRow: Equatable, Sendable {
    /// The number of the row.
    var index: Int
    /// The top edge of the row, in points.
    var originY: Double
    /// The height of the row, in points.
    var height: Double
    /// The cells of the row.
    var cells: [LaidOutTableCell]

    init(index: Int, originY: Double, height: Double, cells: [LaidOutTableCell]) {
        self.index = index
        self.originY = originY
        self.height = height
        self.cells = cells
    }
}

/// The margin inside a cell of a table, in points.
///
/// The model keeps the margin in HWP units, and the layout works in points,
/// so the margin of a laid out cell is in points.
struct TableMargins: Equatable, Sendable {
    /// The margin on the left.
    var left: Double
    /// The margin on the right.
    var right: Double
    /// The margin at the top.
    var top: Double
    /// The margin at the bottom.
    var bottom: Double

    init(left: Double = 0, right: Double = 0, top: Double = 0, bottom: Double = 0) {
        self.left = left
        self.right = right
        self.top = top
        self.bottom = bottom
    }

    /// The margin of a model value, in points.
    init(_ insets: Insets) {
        self.init(
            left: insets.left.points,
            right: insets.right.points,
            top: insets.top.points,
            bottom: insets.bottom.points
        )
    }
}

/// A cell of a table that has been laid out.
struct LaidOutTableCell: Equatable, Sendable {
    /// The number of the row the cell sits in.
    var row: Int
    /// The number of the column the cell sits in.
    var column: Int
    /// The number of rows the cell spans.
    var rowSpan: Int
    /// The number of columns the cell spans.
    var columnSpan: Int
    /// The left edge of the cell, in points.
    var originX: Double
    /// The top edge of the cell, in points.
    var originY: Double
    /// The width of the cell, in points.
    var width: Double
    /// The height of the cell, in points.
    var height: Double
    /// The margin inside the cell, in points.
    var margin: TableMargins
    /// The paragraphs of the cell, laid out.
    var paragraphs: [LaidOutParagraph]
    /// The height the content of the cell needs.
    var contentHeight: Double
    /// The top edge of the content of the cell, in points.
    var contentY: Double
    /// Where the content of the cell sits inside the cell.
    var verticalAlign: VerticalAlignment
    /// The border fill the cell refers to.
    var borderFillID: Int?

    init(
        row: Int,
        column: Int,
        rowSpan: Int,
        columnSpan: Int,
        originX: Double,
        originY: Double,
        width: Double,
        height: Double,
        margin: TableMargins,
        paragraphs: [LaidOutParagraph],
        contentHeight: Double,
        contentY: Double,
        verticalAlign: VerticalAlignment,
        borderFillID: Int?
    ) {
        self.row = row
        self.column = column
        self.rowSpan = rowSpan
        self.columnSpan = columnSpan
        self.originX = originX
        self.originY = originY
        self.width = width
        self.height = height
        self.margin = margin
        self.paragraphs = paragraphs
        self.contentHeight = contentHeight
        self.contentY = contentY
        self.verticalAlign = verticalAlign
        self.borderFillID = borderFillID
    }

    /// The width the text of the cell may take, in points.
    var innerWidth: Double {
        max(0, width - margin.left - margin.right)
    }

    /// The rectangle of the cell.
    var frame: LayoutRect {
        LayoutRect(x: originX, y: originY, width: width, height: height)
    }
}
