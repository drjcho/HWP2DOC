// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// Splits a table across the pages. Section 9, stage 6.
///
/// The break mode of the table decides how it splits: the cell mode splits
/// between the rows, the table mode splits between the lines of the cells of
/// a row, and the none mode moves the whole table to the next page.
///
/// The splitter takes the laid out table and the model table beside it: the
/// model carries the break mode, the repeat header flag and the header cells,
/// and the laid out table carries the places the rows and the cells sit at.
struct TableSplitter {
    /// The laid out table.
    var table: LaidOutTable
    /// The model table.
    var model: Table
    /// The room left on the page, in points.
    var room: Double
    /// The height the content of the page already takes, in points.
    var used: Double
    /// The warnings the split produced.
    var warnings: [String] = []

    init(
        table: LaidOutTable,
        model: Table,
        room: Double,
        used: Double = 0,
        warnings: [String] = []
    ) {
        self.table = table
        self.model = model
        self.room = room
        self.used = used
        self.warnings = warnings
    }

    /// The pieces of the table, one for each page it takes.
    mutating func split() -> [TableFragment] {
        let rows = table.rows
        guard !rows.isEmpty else {
            return [fragment(rows: [], repeated: [], isFirst: true, isLast: true)]
        }

        switch model.pageBreak {
        case .none:
            return splitWithoutBreak()
        case .cell:
            return splitBetweenRows()
        case .table:
            return splitInsideRows()
        }
    }

    /// The table does not break: it moves to the next page whole.
    private mutating func splitWithoutBreak() -> [TableFragment] {
        let height = table.rows.reduce(0.0) { $0 + $1.height }
        if height <= room {
            return [fragment(rows: table.rows, repeated: [], isFirst: true, isLast: true)]
        }
        if used > 0 {
            // The table fits on a page of its own: it moves there.
            return []
        }
        warnings.append("A table that does not break across pages did not fit on the page, so it was drawn over the bottom of the page.")
        return [fragment(rows: table.rows, repeated: [], isFirst: true, isLast: true)]
    }

    /// The table splits between its rows.
    ///
    /// A row span group is not split between its rows, unless the group is
    /// taller than a whole page.
    private mutating func splitBetweenRows() -> [TableFragment] {
        var pieces: [TableFragment] = []
        var current: [LaidOutTableRow] = []
        var taken = 0.0

        for group in rowSpanGroups() {
            let groupHeight = group.reduce(0.0) { $0 + $1.height }
            if taken + groupHeight <= room || current.isEmpty {
                if taken + groupHeight > room && current.isEmpty {
                    warnings.append("A group of rows that spans rows is taller than the room on the page, so it was drawn over the bottom of the page.")
                }
                current.append(contentsOf: group)
                taken += groupHeight
                continue
            }
            pieces.append(fragment(rows: current, repeated: [], isFirst: pieces.isEmpty, isLast: false))
            current = group
            taken = groupHeight
        }

        if !current.isEmpty {
            pieces.append(fragment(rows: current, repeated: [], isFirst: pieces.isEmpty, isLast: true))
        }
        return pieces
    }

    /// The table splits inside its rows, between the lines of the cells.
    ///
    /// This is the break mode that lets a row taller than the room split:
    /// the cells of the row keep their lines, and the row is cut between
    /// them.
    ///
    /// A row that is taller than a page is cut into as many pieces as it
    /// needs: the head of the cut goes on the page and the tail goes on
    /// the page after it, and the tail is cut again when it does not fit
    /// on that page either. Every piece but the last fits in the room of
    /// its page, so no line of the row is drawn over the bottom of a page.
    private mutating func splitInsideRows() -> [TableFragment] {
        var pieces: [TableFragment] = []
        var current: [LaidOutTableRow] = []
        var taken = 0.0
        // The room the rows of `current` are measured against. It is the
        // room that is left over on the page the table starts on, and the
        // room of a page of its own once the table has been cut.
        var room = self.room

        for (index, row) in table.rows.enumerated() {
            if taken + row.height <= room {
                current.append(row)
                taken += row.height
                continue
            }
            if !current.isEmpty {
                pieces.append(fragment(rows: current, repeated: [], isFirst: pieces.isEmpty, isLast: false))
                current = []
                taken = 0.0
            }
            // The row does not fit on a page of its own: the cells of the row
            // are cut between their lines. The row is the last row of the
            // table when no row follows it.
            let isLastRow = index == table.rows.count - 1
            pieces.append(
                contentsOf: cutRowIntoPieces(
                    row,
                    isFirst: pieces.isEmpty,
                    isLast: isLastRow
                )
            )
            // The rows after the cut row are rows of the table as well: they
            // go on the page that follows the pieces of the cut row.
            if !isLastRow {
                room = roomOfAFreshPage()
            }
        }

        if !current.isEmpty {
            pieces.append(fragment(rows: current, repeated: [], isFirst: pieces.isEmpty, isLast: true))
        }
        // The last piece of the table is the last one, and every piece
        // before it is not the last.
        if let last = pieces.indices.last {
            pieces[last].isLastPiece = true
            for index in pieces.indices.dropLast() {
                pieces[index].isLastPiece = false
            }
        }
        return pieces
    }

    /// The pieces of a row that is cut between the lines of its cells.
    ///
    /// The first piece goes on the page the table starts on, so it has the
    /// room that is left over on that page. Every piece after it goes on a
    /// page of its own, so it has the room of a whole page, less the
    /// height of the header rows the piece repeats at its top.
    ///
    /// The cut repeats until the row is consumed: the tail of a cut that
    /// does not fit on the page after it is cut again, the same way.
    ///
    /// A rest of the row that fits in the room of the page it lands on is
    /// one piece and is not cut: the row that fits on a page of its own is
    /// drawn on that page as it is.
    ///
    /// - Parameters:
    ///   - row: the row that is cut.
    ///   - isFirst: whether the first piece of the row is the first piece
    ///     of the table. A piece that is not the first piece of the table
    ///     repeats the header rows at its top, the way a piece that follows
    ///     a split between the rows does.
    ///   - isLast: whether the row is the last row of the table. The last
    ///     piece of the row is then the last piece of the table as well.
    private func cutRowIntoPieces(
        _ row: LaidOutTableRow,
        isFirst: Bool,
        isLast: Bool
    ) -> [TableFragment] {
        var pieces: [TableFragment] = []
        var rest = row
        // The first piece of the row goes on the page the table starts on
        // when it is the first piece of the table, and on a page of its own
        // when it is not, because every piece of a table after the first
        // one goes on a page of its own.
        var room = isFirst ? self.room : roomOfAFreshPage()
        var first = isFirst

        while true {
            if rest.height <= room {
                // The rest of the row fits on the page it lands on: it is
                // one piece and it is not cut.
                pieces.append(
                    fragment(rows: [rest], repeated: [], isFirst: first, isLast: isLast)
                )
                return pieces
            }
            let cut = cutRow(rest, room: room)
            guard let head = cut.head, let tail = cut.tail else {
                // The row cannot be cut any further: it is drawn as it is.
                pieces.append(
                    fragment(rows: [rest], repeated: [], isFirst: first, isLast: isLast)
                )
                return pieces
            }
            pieces.append(
                fragment(rows: [head], repeated: [], isFirst: first, isLast: false)
            )
            first = false
            rest = tail
            room = roomOfAFreshPage()
        }
    }

    /// The room of a page of its own, in points.
    ///
    /// The room that is left over on the page the table starts on and the
    /// height the page already takes add up to the room of a whole page, so
    /// the room of the pages after the first one is the sum of the two.
    /// The header rows that a piece repeats at its top come out of that
    /// room, because they are drawn at the top of the piece.
    private func roomOfAFreshPage() -> Double {
        var room = room + used
        if model.repeatHeader {
            for row in headerRows() {
                room -= row.height
            }
        }
        return room
    }

    /// Cuts a row between the lines of its cells.
    ///
    /// The cells of the row keep the same height on both sides of the cut,
    /// so the borders of the row line up on the two pages.
    func cutRow(_ row: LaidOutTableRow, room: Double) -> (head: LaidOutTableRow?, tail: LaidOutTableRow?) {
        guard room > 0 else { return (nil, nil) }
        guard !row.cells.isEmpty else { return (nil, nil) }

        // The lines of the tallest cell decide the cut.
        var tallest = 0
        for cell in row.cells {
            tallest = max(tallest, cell.paragraphs.reduce(0) { $0 + $1.lines.count })
        }
        guard tallest > 1 else { return (nil, nil) }

        // The cut that leaves the most lines on the page and still fits.
        //
        // The room is measured the way the drawer draws the row: the
        // paragraphs of a cell stack, so the height of the head of a cell
        // is the height of the paragraphs that stay in it. The head grows
        // with the cut, so the last cut that fits is the one that leaves
        // the most lines on the page.
        var cut = 0
        var headHeight = 0.0
        for count in 1..<tallest {
            let height = heightOfHead(row, at: count)
            if height > room { break }
            cut = count
            headHeight = height
        }
        guard cut > 0 else { return (nil, nil) }

        var headCells: [LaidOutTableCell] = []
        var tailCells: [LaidOutTableCell] = []
        for cell in row.cells {
            // The cut is at the line of the cell, so the paragraphs of the
            // cell keep their own lines on both sides of the cut.
            let cut = cutCell(cell, at: cut)
            headCells.append(cut.head)
            tailCells.append(cut.tail)
        }

        // The tail is as tall as the row it came from less the head, so
        // the two sides of the cut take the room of the row together. The
        // tail is never shorter than its own content, so the text of the
        // tail is never drawn over the bottom of the row.
        let tailHeight = max(
            tailCells.reduce(0.0) { max($0, $1.height) },
            row.height - headHeight
        )

        let head = LaidOutTableRow(index: row.index, originY: row.originY, height: headHeight, cells: headCells)
        let tail = LaidOutTableRow(index: row.index, originY: row.originY + headHeight, height: tailHeight, cells: tailCells)
        return (head, tail)
    }

    /// The height of the head of a row when the cells are cut at a line.
    ///
    /// The head of a row is as tall as the tallest cell of the head, and
    /// the height of a cell is the height of the paragraphs that stay in
    /// it.
    private func heightOfHead(_ row: LaidOutTableRow, at cut: Int) -> Double {
        var height = 0.0
        for cell in row.cells {
            height = max(height, cutCell(cell, at: cut).head.height)
        }
        return height
    }

    /// The height the paragraphs of a cell take when they are drawn.
    ///
    /// The drawer stacks the paragraphs of a cell and adds the space above
    /// and below each of them, so the height of the content of a cell is
    /// the sum of the total heights of its paragraphs.
    ///
    /// - SeeAlso: `PageTableDrawer.draw(_:at:geometry:on:warnings:)`.
    private func heightOfContent(_ paragraphs: [LaidOutParagraph]) -> Double {
        paragraphs.reduce(0.0) { $0 + $1.totalHeight }
    }

    /// A cell cut between its lines.
    ///
    /// The paragraphs of the cell keep their own lines on both sides of the
    /// cut: the head holds the first lines of the cell and the tail holds
    /// the rest. No line is on both sides and no line is lost, because the
    /// tail of a cut that does not fit on the page after it is cut again.
    ///
    /// The space above a paragraph and the space below it belong to the
    /// paragraph. A paragraph that is cut gives the space above it to the
    /// head and the space below it to the tail, so the two sides of the cut
    /// take the room of the paragraph together and the head and the tail
    /// are as tall as the cell they came from.
    private func cutCell(
        _ cell: LaidOutTableCell,
        at cut: Int
    ) -> (head: LaidOutTableCell, tail: LaidOutTableCell) {
        var headParagraphs: [LaidOutParagraph] = []
        var tailParagraphs: [LaidOutParagraph] = []

        var taken = 0
        for paragraph in cell.paragraphs {
            let start = taken
            taken += paragraph.lines.count
            let headCount = max(0, min(paragraph.lines.count, cut - start))
            let tailCount = paragraph.lines.count - headCount

            var head = paragraph
            head.lines = Array(paragraph.lines.prefix(headCount))
            var tail = paragraph
            tail.lines = Array(paragraph.lines.suffix(tailCount))

            if headCount > 0, tailCount > 0 {
                // The paragraph is cut: the space above it goes with the
                // head and the space below it goes with the tail.
                head.spaceAfter = 0
                tail.spaceBefore = 0
            } else if headCount == 0 {
                // The paragraph is wholly in the tail: it takes its own
                // spaces with it and leaves nothing in the head.
                head.spaceBefore = 0
                head.spaceAfter = 0
            } else if tailCount == 0 {
                // The paragraph is wholly in the head: it takes its own
                // spaces with it and leaves nothing in the tail.
                tail.spaceBefore = 0
                tail.spaceAfter = 0
            }

            headParagraphs.append(head)
            tailParagraphs.append(tail)
        }

        var head = cell
        head.height = heightOfContent(headParagraphs)
        head.paragraphs = headParagraphs

        var tail = cell
        tail.height = heightOfContent(tailParagraphs)
        tail.paragraphs = tailParagraphs

        return (head, tail)
    }

    /// The groups of rows that a row span ties together.
    ///
    /// The rows of a group are not split between each other, unless the
    /// group is taller than a whole page.
    private func rowSpanGroups() -> [[LaidOutTableRow]] {
        var groups: [[LaidOutTableRow]] = []
        var index = 0
        while index < table.rows.count {
            let row = table.rows[index]
            let spans = row.cells.filter { $0.rowSpan > 1 }
            var group = [row]
            if let longest = spans.map({ $0.rowSpan }).max(), longest > 1 {
                let last = index + longest - 1
                if last < table.rows.count {
                    group = Array(table.rows[index...last])
                }
            }
            groups.append(group)
            index += group.count
        }
        return groups
    }

    /// A piece of the table, with the rows it repeats at the top.
    private func fragment(
        rows: [LaidOutTableRow],
        repeated: [LaidOutTableRow],
        isFirst: Bool,
        isLast: Bool
    ) -> TableFragment {
        var header = repeated
        if header.isEmpty, !isFirst, model.repeatHeader {
            header = headerRows()
        }
        return TableFragment(
            rows: rows,
            repeatedRows: header,
            isFirstPiece: isFirst,
            isLastPiece: isLast,
            table: model
        )
    }

    /// The leading rows of the table whose cells are marked as header cells.
    ///
    /// A table that repeats its header but names no header cell repeats
    /// nothing.
    func headerRows() -> [LaidOutTableRow] {
        var result: [LaidOutTableRow] = []
        for row in table.rows {
            let hasHeaderCell = row.cells.contains { cell in
                isHeaderCell(row: cell.row, column: cell.column)
            }
            guard hasHeaderCell else { break }
            result.append(row)
        }
        return result
    }

    /// Whether the cell at a place is marked as a header cell.
    private func isHeaderCell(row: Int, column: Int) -> Bool {
        model.cells.contains { cell in
            cell.row == row && cell.column == column && cell.isHeader
        }
    }
}
