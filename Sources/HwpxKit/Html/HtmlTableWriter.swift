// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Writes the tables of the document. Section 8.
///
/// A table becomes a `table` with `table-layout: fixed` and
/// `border-collapse: collapse`, a `colgroup` that carries the column widths,
/// and `colspan` and `rowspan` on the cells that merge. The header rows go
/// in a `thead`, and a row that must not break across pages gets
/// `break-inside: avoid` when the table breaks cell by cell.
extension HtmlWriter {
    /// Writes one table.
    func table(_ table: Table, counter: inout HtmlCounter) -> String {
        counter.countTable(table)

        var out = ""
        if let paragraphs = table.captions[.top], !paragraphs.isEmpty {
            out += "<div class=\"caption caption-top\">\n"
            out += self.paragraphs(paragraphs, counter: &counter)
            out += "</div>\n"
        }

        var classes = "hwpx-table"
        if let borderFillID = table.borderFillID {
            classes += " \(HtmlStyleSheet.borderFillClass(borderFillID))"
        }
        out += "<table class=\"\(classes)\">\n"
        out += self.colgroup(table)
        out += self.tableRows(table, counter: &counter)
        out += "</table>\n"

        if let paragraphs = table.captions[.bottom], !paragraphs.isEmpty {
            out += "<div class=\"caption caption-bottom\">\n"
            out += self.paragraphs(paragraphs, counter: &counter)
            out += "</div>\n"
        }
        return out
    }

    /// Writes the `colgroup` with the column widths.
    ///
    /// The document gives the width of every cell. The width of a column is
    /// the width of the first cell that sits in it, so the colgroup carries
    /// one width per column.
    ///
    /// A table cannot be wider than the page it stands on. When the columns
    /// ask for more room than the page has, they are scaled down to the
    /// width of the text area, or the last columns would fall off the page.
    func colgroup(_ table: Table) -> String {
        let widths = HtmlWriter.columnWidths(of: table)
        guard !widths.isEmpty else { return "" }
        var out = "<colgroup>"
        for width in self.fittedWidths(widths) {
            let points = width.points
            if points > 0 {
                out += "<col style=\"width: \(points)pt\" />"
            } else {
                out += "<col />"
            }
        }
        out += "</colgroup>\n"
        return out
    }

    /// The column widths, scaled down when they do not fit the page.
    ///
    /// The columns keep their relative sizes. Only the whole set is scaled,
    /// so a table that fits is left alone.
    func fittedWidths(_ widths: [Unit]) -> [Unit] {
        let printable = printableWidth
        guard printable > 0 else { return widths }
        let total = widths.reduce(0.0) { $0 + $1.points }
        guard total > printable else { return widths }
        let factor = printable / total
        return widths.map { Unit.points($0.points * factor) }
    }

    /// The width of the text area of the page, in points.
    ///
    /// The width of the page without its left and right margins. It is the
    /// room a table has. A document without a page setup gets the width of
    /// A4 with the usual margins, which is what the writer falls back to.
    var printableWidth: Double {
        guard let section = pageSection else { return 0 }
        let width = section.page.width.points
        let left = section.page.marginLeft.points
        let right = section.page.marginRight.points
        let hasMargin = left > 0 || right > 0
        let pageWidth = width > 0 ? width : HtmlStyleSheet.fallbackPageWidth
        let marginLeft = hasMargin ? left : HtmlStyleSheet.fallbackMarginLeft
        let marginRight = hasMargin ? right : HtmlStyleSheet.fallbackMarginRight
        let usable = pageWidth - marginLeft - marginRight
        return usable > 0 ? usable : 0
    }

    /// The section whose page setup the writer uses.
    var pageSection: Section? {
        firstSection
    }

    /// The width of every column of a table.
    ///
    /// The width of a column is the width of the first cell that sits in it.
    /// A cell that spans several columns gives its width to the column it
    /// starts in.
    static func columnWidths(of table: Table) -> [Unit] {
        if !table.columnWidths.isEmpty {
            return table.columnWidths
        }
        var widths: [Int: Unit] = [:]
        for cell in table.cells {
            if widths[cell.column] == nil {
                widths[cell.column] = cell.width
            }
        }
        guard let last = table.cells.map(\.column).max() else { return [] }
        return (0...last).map { widths[$0] ?? .hwp(0) }
    }

    /// Writes the rows of the table, split into the header and the body.
    func tableRows(_ table: Table, counter: inout HtmlCounter) -> String {
        var headerRows: [Int] = []
        var bodyRows: [Int] = []
        for row in 0..<max(table.rowCount, table.cells.map(\.row).max().map { $0 + 1 } ?? 0) {
            let cells = table.cells(inRow: row)
            if cells.contains(where: \.isHeader) {
                headerRows.append(row)
            } else {
                bodyRows.append(row)
            }
        }

        var out = ""
        if !headerRows.isEmpty {
            out += "<thead>\n"
            for row in headerRows {
                out += self.tableRow(table, row: row, counter: &counter)
            }
            out += "</thead>\n"
        }
        if !bodyRows.isEmpty {
            out += "<tbody>\n"
            for row in bodyRows {
                out += self.tableRow(table, row: row, counter: &counter)
            }
            out += "</tbody>\n"
        }
        return out
    }

    /// Writes one row of the table.
    func tableRow(_ table: Table, row: Int, counter: inout HtmlCounter) -> String {
        var attributes = ""
        if table.pageBreak == .cell {
            attributes += " style=\"break-inside: avoid\""
        }
        var out = "<tr\(attributes)>"
        for cell in table.cells(inRow: row).sorted(by: { $0.column < $1.column }) {
            out += self.tableCell(cell, counter: &counter)
        }
        out += "</tr>\n"
        return out
    }

    /// Writes one cell of the table.
    func tableCell(_ cell: TableCell, counter: inout HtmlCounter) -> String {
        let tag = cell.isHeader ? "th" : "td"
        var classes = "cell"
        if cell.isHeader {
            classes += " header"
        }
        if let borderFillID = cell.borderFillID {
            classes += " \(HtmlStyleSheet.borderFillClass(borderFillID))"
        }
        var attributes = " class=\"\(classes)\""
        if cell.columnSpan > 1 {
            attributes += " colspan=\"\(cell.columnSpan)\""
        }
        if cell.rowSpan > 1 {
            attributes += " rowspan=\"\(cell.rowSpan)\""
        }

        var out = "<\(tag)\(attributes)>"
        out += self.paragraphs(cell.paragraphs, counter: &counter)
        out += "</\(tag)>"
        return out
    }
}
