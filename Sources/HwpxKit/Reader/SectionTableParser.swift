// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Where the margin sides being read belong.
enum MarginTarget {
    /// No margin is being read.
    case none
    /// The margin of the cell being read.
    case cell
    /// The margin inside the cells of the table being read.
    case tableInner
    /// The margin outside the table being read.
    case tableOuter
}

/// The tables of a body part. Section 6.2.
///
/// A table is a stack of rows and cells. The parser keeps the rows of the
/// table it is inside and hands them over when the table closes.
extension SectionState {
    mutating func closeRow() {
        guard case .row = contexts.last else { return }
        contexts.removeLast()
        tableRows.append(rowCells)
        rowCells = []
    }

    mutating func closeCell() {
        guard case .cell(var cell) = contexts.last else { return }
        contexts.removeLast()
        cell.paragraphs = cellParagraphs
        cellParagraphs = []
        rowCells.append(cell)
    }

    /// The cell the parser is inside.
    func currentCell() -> TableCell? {
        guard case .cell(let cell) = contexts.last else { return nil }
        return cell
    }

    mutating func setCurrentCell(_ value: TableCell) {
        guard !contexts.isEmpty else { return }
        contexts[contexts.count - 1] = .cell(value)
    }

    /// Sets one of the margins of the table being read.
    ///
    /// The margin of a table has an inner side and an outer side, and each
    /// side is read on its own element, so the helper takes the side it
    /// sets and leaves the other one alone.
    mutating func setCurrentTableMargin(inner: Insets? = nil, outer: Insets? = nil) {
        guard case .table(var table) = contexts.last else { return }
        if let inner { table.innerMargin = inner }
        if let outer { table.outerMargin = outer }
        contexts[contexts.count - 1] = .table(table)
    }

    /// Closes the table and puts it where it belongs.
    ///
    /// A table that sits inside a paragraph is an item of that paragraph. A
    /// table that stands on its own is a block of the body, or it would be
    /// lost.
    mutating func closeTable() {
        guard case .table(var table) = contexts.last else { return }
        contexts.removeLast()
        table.cells = tableRows.flatMap { $0 }
        table.placement.outerMargin = table.outerMargin
        // A real file names the counts on the table. A cell that spans to
        // the last column has no cell of its own there, so the span counts.
        table.rowCount = max(table.rowCount, tableRows.count)
        let spannedColumns = table.cells.map { $0.column + max(1, $0.columnSpan) }.max() ?? 0
        table.columnCount = max(table.columnCount, spannedColumns)
        captionParagraphs = []
        table.captions = captions
        table.caption = Self.primaryCaption(from: captions)
        tableRows = []
        if paragraphStack.isEmpty {
            bodyBlocks.append(.table(table))
            return
        }
        appendInline(.table(table))
    }
}
