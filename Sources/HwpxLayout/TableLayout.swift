// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The layout of a table. Section 9, stage 5.
///
/// The columns of the table come from the grid solver of `HwpxKit`, the one
/// the DOCX writer uses, so the PDF and the DOCX of a table agree on the
/// columns.
///
/// The rules:
///
/// - the paragraphs of a cell are laid out at the inner width of the cell,
///   which is the width of the cell minus its margins;
/// - the height of a row is the larger of the heights the cells declare and
///   the heights their content needs, and a cell that spans rows gives the
///   room it has left to its last row;
/// - the text of a cell sits at the top, the middle or the bottom of the
///   cell, as the cell says.
struct TableLayout {
    /// The shaper the layout uses.
    private let shaper: TextShaper

    init(shaper: TextShaper) {
        self.shaper = shaper
    }

    /// Lays a table out.
    ///
    /// - Parameters:
    ///   - table: the table to lay out.
    ///   - document: the document the table belongs to, for the border
    ///     fills the cells refer to.
    ///   - width: the width the table may take.
    ///   - bullets: the bullets of the document.
    ///   - tabStops: the tab stops of the document.
    /// - Returns: the laid out table.
    func layout(
        table: Table,
        document: Document,
        width: Double,
        bullets: [BulletDefinition] = [],
        tabStops: [TabDef] = []
    ) -> LaidOutTable {
        let grid = TableGrid.solve(for: table)
        let origins = grid.columnOrigins.map { Double($0) / 100.0 }
        let widths = grid.widths.map { Double($0) / 100.0 }

        // The number of rows of the table: a cell that spans rows makes the
        // table taller than the document says.
        let rowCount = max(table.rowCount, table.cells.map { $0.row + $0.rowSpan }.max() ?? 0)

        // The content of every cell is laid out first, so the heights of
        // the rows can be worked out from the content.
        var contentHeights = [Double](repeating: 0, count: rowCount)
        var laidOutCells: [String: LaidOutTableCell] = [:]

        for cell in table.cells {
            guard cell.row < rowCount, cell.column < widths.count else { continue }
            let cellWidth = widthOf(cell: cell, widths: widths, origins: origins)
            let margin = margins(of: cell, table: table)
            let inner = max(0, cellWidth - margin.left - margin.right)

            var paragraphs: [LaidOutParagraph] = []
            var contentHeight = 0.0
            for paragraph in cell.paragraphs {
                let laid = ParagraphLayout(shaper: shaper).layout(
                    paragraph: paragraph,
                    width: inner,
                    bullets: bullets,
                    tabStops: tabStops
                )
                contentHeight += laid.totalHeight
                paragraphs.append(laid)
            }

            let declared = cell.height.points
            let needed = max(contentHeight, declared)
            laidOutCells[Self.address(row: cell.row, column: cell.column)] = LaidOutTableCell(
                row: cell.row,
                column: cell.column,
                rowSpan: cell.rowSpan,
                columnSpan: cell.columnSpan,
                originX: origins[cell.column],
                originY: 0,
                width: cellWidth,
                height: needed,
                margin: margin,
                paragraphs: paragraphs,
                contentHeight: contentHeight,
                contentY: 0,
                verticalAlign: cell.verticalAlign,
                borderFillID: cell.borderFillID
            )
        }

        // The height of a row is the larger of the heights the cells of the
        // row declare and the heights their content needs.
        for cell in laidOutCells.values where cell.rowSpan <= 1 {
            guard cell.row < contentHeights.count else { continue }
            contentHeights[cell.row] = max(contentHeights[cell.row], cell.height)
        }

        // A cell that spans rows has one height for the whole span, so the
        // rows it covers share it. The room that is left over goes to the
        // last row of the span.
        for cell in laidOutCells.values where cell.rowSpan > 1 {
            let lastRow = min(cell.row + cell.rowSpan - 1, contentHeights.count - 1)
            guard lastRow >= cell.row, lastRow < contentHeights.count else { continue }
            // The rows the cell covers are the rows of the span, and the
            // last one of them takes the room that is left over.
            let covered = contentHeights[cell.row...lastRow].reduce(0, +)
            let extra = max(0, cell.height - covered)
            contentHeights[lastRow] += extra
        }

        // The rows of the table, one after the other.
        var rows: [LaidOutTableRow] = []
        var y = 0.0
        for index in 0..<rowCount {
            rows.append(
                LaidOutTableRow(
                    index: index,
                    originY: y,
                    height: contentHeights[index],
                    cells: []
                )
            )
            y += contentHeights[index]
        }

        // The cells of every row, in the order of the columns.
        for row in rows.indices {
            var cells: [LaidOutTableCell] = []
            for cell in table.cells where cell.row == row && cell.column < widths.count {
                guard var laid = laidOutCells[Self.address(row: cell.row, column: cell.column)] else { continue }
                laid.originY = rows[row].originY
                laid.height = heightOfSpan(cell: laid, rows: rows)
                laid.contentY = contentY(of: laid)
                cells.append(laid)
            }
            rows[row].cells = cells.sorted { $0.column < $1.column }
        }

        return LaidOutTable(
            rows: rows,
            grid: grid,
            widths: widths,
            origins: origins,
            width: width,
            height: y,
            borderFillID: table.borderFillID
        )
    }

    /// The address of a cell, as the key of the cells of a table.
    private static func address(row: Int, column: Int) -> String {
        "\(row):\(column)"
    }

    /// The width of a cell.
    ///
    /// A cell that spans columns takes the room of every column it covers.
    private func widthOf(
        cell: TableCell,
        widths: [Double],
        origins: [Double]
    ) -> Double {
        guard cell.column < widths.count else { return 0 }
        let last = min(cell.column + cell.columnSpan, widths.count) - 1
        guard last >= cell.column else { return widths[cell.column] }
        return origins[last] + widths[last] - origins[cell.column]
    }

    /// The margins inside a cell, in points.
    ///
    /// A cell that has margins of its own uses them, and a cell without
    /// them uses the margins of the table.
    private func margins(of cell: TableCell, table: Table) -> TableMargins {
        TableMargins(cell.margin ?? table.innerMargin)
    }

    /// The height of a cell that spans rows.
    ///
    /// The cell covers the rows it spans, so it takes their height.
    private func heightOfSpan(cell: LaidOutTableCell, rows: [LaidOutTableRow]) -> Double {
        guard cell.rowSpan > 1 else { return cell.height }
        let lastRow = min(cell.row + cell.rowSpan - 1, rows.count - 1)
        guard lastRow >= cell.row, lastRow < rows.count else { return cell.height }
        let bottom = rows[lastRow].originY + rows[lastRow].height
        return max(cell.height, bottom - rows[cell.row].originY)
    }

    /// The position of the content of a cell inside the cell.
    ///
    /// The content of a cell sits at the top, the middle or the bottom of
    /// the cell, as the cell says.
    private func contentY(of cell: LaidOutTableCell) -> Double {
        let room = max(0, cell.height - cell.margin.top - cell.margin.bottom)
        switch cell.verticalAlign {
        case .top:
            return cell.margin.top
        case .center:
            return cell.margin.top + max(0, (room - cell.contentHeight) / 2)
        case .bottom:
            return cell.margin.top + max(0, room - cell.contentHeight)
        }
    }
}
