// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// Pagination. Section 9, stages 4 and 6.
///
/// The paginator takes the blocks of a section and flows them downward into
/// the pages of the section. A paragraph may split between its lines, a table
/// splits by the break mode the document names, and the page number is drawn
/// where the page number control puts it.
///
/// The paginator knows nothing about drawing: it produces pages, and the PDF
/// renderer draws them.

/// Flows the blocks of a section into the pages of the section.
///
/// The paginator is the only place that decides where a page ends. It is
/// pure: the same blocks give the same pages, so a test can count the pages
/// and look at the text on them.
struct Paginator {
    /// The blocks that flow into the pages.
    var blocks: [LaidOutBlock]
    /// The geometry of the pages.
    var geometry: PageGeometry
    /// The page number control of the section.
    var pageNumber: PageNumberControl?
    /// The number the pages of the section start at.
    var startPageNumber: Int
    /// The number the page of the document the section starts on.
    var firstPageNumber: Int
    /// The header of the section, laid out.
    var header: [LaidOutParagraph]
    /// The footer of the section, laid out.
    var footer: [LaidOutParagraph]
    /// The warnings the pagination produced.
    var warnings: [String]

    init(
        blocks: [LaidOutBlock] = [],
        geometry: PageGeometry = PageGeometry(width: 0, height: 0),
        pageNumber: PageNumberControl? = nil,
        startPageNumber: Int = 1,
        firstPageNumber: Int = 1,
        header: [LaidOutParagraph] = [],
        footer: [LaidOutParagraph] = [],
        warnings: [String] = []
    ) {
        self.blocks = blocks
        self.geometry = geometry
        self.pageNumber = pageNumber
        self.startPageNumber = startPageNumber
        self.firstPageNumber = firstPageNumber
        self.header = header
        self.footer = footer
        self.warnings = warnings
    }

    /// The pages of the section.
    func paginate() -> PaginatedSection {
        var warnings: [String] = []
        var pages: [Page] = []
        var current = Page(geometry: geometry, content: [], number: firstPageNumber, sectionNumber: 1)
        var y = 0.0

        // The block before the one that is being placed, so a caption knows
        // the object it belongs to.
        var previous: LaidOutBlock?
        // The last piece of the last table, so a caption under the table
        // knows the last row it is bound to.
        var lastTablePiece: TableFragment?

        for (index, block) in blocks.enumerated() {
            switch block {
            case .caption(let caption, let side):
                // A caption stays on the same page as its object.
                //
                // The binding is the one the DOCX writer uses: a caption
                // under a table is bound to the table through the last row
                // of the table, and a caption over a table carries its own
                // binding.
                if side == .bottom, let piece = lastTablePiece,
                   !fits(caption, in: geometry.contentHeight - y),
                   current.content.last == .table(piece),
                   let lastRow = piece.rows.last {
                    // The caption does not fit under the last row of the
                    // table, so the last row of the table comes down with
                    // the caption: the binding of the DOCX writer, the last
                    // row carries it.
                    //
                    // The row leaves the page it is on and comes down with
                    // the caption. A page that held nothing else goes with
                    // it, so no blank page is left behind.
                    y -= lastRow.height
                    current.content.removeLast()
                    if !current.content.isEmpty {
                        pages.append(current)
                        current = newPage(after: current)
                    } else {
                        // The page held nothing else, so it goes with the
                        // last row: the page number is not skipped.
                        current = Page(
                            geometry: geometry,
                            content: [],
                            number: current.number,
                            sectionNumber: current.sectionNumber
                        )
                    }
                    y = 0.0
                    current.content.append(
                        .table(
                            TableFragment(
                                rows: [lastRow],
                                repeatedRows: [],
                                isFirstPiece: false,
                                isLastPiece: true,
                                table: piece.table
                            )
                        )
                    )
                    y += lastRow.height
                }
                if side == .top, !current.content.isEmpty, !fits(caption, in: geometry.contentHeight - y) {
                    // The caption does not fit here, so it moves to the
                    // next page with the object that follows it.
                    pages.append(current)
                    current = newPage(after: current)
                    y = 0.0
                }
                if side == .top, let next = tableAfterCaption(at: index),
                   !current.content.isEmpty,
                   !tableFits(next.table, model: next.model, caption: caption, in: geometry.contentHeight - y) {
                    // The caption carries its own binding, so it stays with
                    // the table. The caption and the table do not fit on
                    // this page, so the caption moves to the next page and
                    // the table follows it there.
                    pages.append(current)
                    current = newPage(after: current)
                    y = 0.0
                }
                if !fits(caption, in: geometry.contentHeight - y), !current.content.isEmpty {
                    // The caption does not fit in the room that is left over
                    // and fits on a page of its own, so it moves to the next
                    // page.
                    pages.append(current)
                    current = newPage(after: current)
                    y = 0.0
                }
                let pieces = splitParagraph(
                    caption,
                    room: geometry.contentHeight - y,
                    at: y,
                    warnings: &warnings
                )
                for (index, piece) in pieces.enumerated() {
                    if index > 0 {
                        pages.append(current)
                        current = newPage(after: current)
                        y = 0.0
                    }
                    current.content.append(.paragraph(piece))
                    y += piece.height
                }
                previous = block
            case .paragraph(let paragraph):
                // A forced page break starts a new page before the paragraph.
                if paragraph.properties.pageBreakBefore, !current.content.isEmpty {
                    pages.append(current)
                    current = newPage(after: current)
                    y = 0.0
                }
                // A paragraph that does not fit in the room that is left
                // over, but fits on a page of its own, moves to the next
                // page. A paragraph that keeps its lines together always
                // moves: it is never split.
                let room = geometry.contentHeight - y
                let fitsHere = fits(paragraph, in: room)
                let fitsOnAPage = fits(paragraph, in: geometry.contentHeight)
                if !fitsHere, fitsOnAPage || paragraph.properties.keepLines {
                    if !current.content.isEmpty {
                        pages.append(current)
                        current = newPage(after: current)
                        y = 0.0
                    }
                    if paragraph.properties.keepLines {
                        warnings.append("A paragraph that keeps its lines together did not fit on the page, so it moved to the next page.")
                    }
                }
                let pieces = splitParagraph(
                    paragraph,
                    room: geometry.contentHeight - y,
                    at: y,
                    warnings: &warnings
                )
                for (index, piece) in pieces.enumerated() {
                    if index > 0 {
                        pages.append(current)
                        current = newPage(after: current)
                        y = 0.0
                    }
                    current.content.append(.paragraph(piece))
                    y += piece.height
                }
            case .table(let table, let model):
                // A table that does not fit in the room that is left over
                // moves to the next page: the page is closed and the table
                // is split again with the whole room of a fresh page.
                var pieces = splitTable(table, model, room: geometry.contentHeight - y, used: y, warnings: &warnings)
                if pieces.isEmpty, !current.content.isEmpty {
                    pages.append(current)
                    current = newPage(after: current)
                    y = 0.0
                    pieces = splitTable(table, model, room: geometry.contentHeight, used: 0, warnings: &warnings)
                }
                for (index, piece) in pieces.enumerated() {
                    if index > 0 {
                        pages.append(current)
                        current = newPage(after: current)
                        y = 0.0
                    }
                    current.content.append(.table(piece))
                    y += piece.height
                    lastTablePiece = piece
                }
            case .separator:
                current.content.append(.separator)
            case .box(let box):
                // A box never breaks. A box that does not fit in the room
                // that is left over moves to the next page, whole.
                let fragment = BoxFragment(box: box)
                if fragment.height > geometry.contentHeight - y, !current.content.isEmpty {
                    pages.append(current)
                    current = newPage(after: current)
                    y = 0.0
                }
                current.content.append(.box(fragment))
                y += fragment.height
            }
            switch block {
            case .separator:
                break
            case .paragraph, .caption:
                previous = block
            case .table:
                previous = block
            case .box:
                previous = block
            }
        }

        if !current.content.isEmpty || pages.isEmpty {
            pages.append(current)
        }

        return PaginatedSection(
            pages: pages.map { page in
                Page(
                    geometry: page.geometry,
                    content: page.content,
                    number: page.number,
                    sectionNumber: page.sectionNumber,
                    numberText: pageNumber?.text(for: page.number) ?? String(page.number),
                    numberControl: pageNumber,
                    header: header,
                    footer: footer
                )
            },
            geometry: geometry,
            warnings: warnings
        )
    }

    /// The page that follows a page.
    private func newPage(after page: Page) -> Page {
        Page(
            geometry: geometry,
            content: [],
            number: page.number + 1,
            sectionNumber: page.sectionNumber + 1
        )
    }

    /// Splits a paragraph into the pieces that fit on the pages.
    ///
    /// A paragraph splits between its lines. The widow and the orphan rule
    /// keeps a single line of a paragraph alone at the bottom or at the top
    /// of a page, and the keep lines rule keeps the whole paragraph on one
    /// page.
    private func splitParagraph(
        _ paragraph: LaidOutParagraph,
        room: Double,
        at y: Double,
        warnings: inout [String]
    ) -> [ParagraphFragment] {
        let lines = paragraph.lines
        guard !lines.isEmpty else {
            return [fragment(of: paragraph, lines: [], first: 0, last: 0, total: 0)]
        }

        let spaceBefore = paragraph.spaceBefore
        let lineHeight = lines.reduce(0.0) { $0 + $1.height }
        let page = geometry.contentHeight

        // The whole paragraph fits in the room that is left over.
        if spaceBefore + lineHeight <= room {
            return [fragment(of: paragraph, lines: lines, first: 0, last: lines.count, total: lines.count)]
        }

        // The paragraph fits on a page of its own, so the caller moved it
        // there: it is whole.
        if spaceBefore + lineHeight <= page {
            return [fragment(of: paragraph, lines: lines, first: 0, last: lines.count, total: lines.count)]
        }

        // The paragraph keeps its lines together and does not fit on a page
        // of its own either: it is drawn over the bottom of the page, and
        // the report says so.
        if paragraph.properties.keepLines {
            if spaceBefore + lineHeight > page {
                warnings.append("A paragraph that keeps its lines together is taller than the page, so it was drawn over the bottom of the page.")
            }
            return [fragment(of: paragraph, lines: lines, first: 0, last: lines.count, total: lines.count)]
        }

        // The paragraph splits between its lines.
        var pieces: [ParagraphFragment] = []
        var start = 0
        var index = 0
        var available = room - spaceBefore
        while index < lines.count {
            let height = lines[index].height
            if available - height >= -0.0001 {
                available -= height
                index += 1
                continue
            }
            if index == start {
                // The line does not fit on an empty page either: it goes
                // anyway, so the text is never lost.
                index += 1
                available -= height
                continue
            }
            pieces.append(
                fragment(of: paragraph, lines: Array(lines[start..<index]), first: start, last: index, total: lines.count)
            )
            start = index
            available = geometry.contentHeight
        }
        if start < lines.count {
            pieces.append(
                fragment(of: paragraph, lines: Array(lines[start..<lines.count]), first: start, last: lines.count, total: lines.count)
            )
        }

        return enforceWidowAndOrphan(pieces, of: paragraph)
    }

    /// Keeps a paragraph from leaving one line alone at the bottom or at the
    /// top of a page.
    ///
    /// A widow is a line left alone at the bottom of a page, an orphan is a
    /// line left alone at the top of the next one. The widow control of the
    /// paragraph decides that neither happens: a piece needs two lines on
    /// both sides of the break.
    private func enforceWidowAndOrphan(
        _ pieces: [ParagraphFragment],
        of paragraph: LaidOutParagraph
    ) -> [ParagraphFragment] {
        guard paragraph.properties.widowControl else { return pieces }
        guard pieces.count >= 2 else { return pieces }

        let lastLine = paragraph.lines.count - 1
        var result = pieces

        // The last piece must hold more than one line, or the last line of
        // the paragraph is a widow at the top of the last page. The break
        // moves one line earlier: the last line of the piece before it comes
        // down with it, so the piece before it is one line shorter and still
        // fits on its page.
        if result[result.count - 1].lines.count == 1, result[result.count - 2].lines.count >= 2 {
            let moved = result[result.count - 2].lines.removeLast()
            result[result.count - 1].lines.insert(moved, at: 0)
        }

        // The first piece must hold more than one line, or the first line of
        // the paragraph is an orphan at the bottom of the first page.
        if result.count >= 2, result[0].lines.count == 1, result[1].lines.count >= 2 {
            let moved = result[0].lines[0]
            result[1].lines.insert(moved, at: 0)
            result[0].lines.removeLast()
            if result[0].lines.isEmpty {
                result.removeFirst()
            }
        }

        // The moves changed the lines the pieces hold, so the flags of the
        // pieces follow the lines again: a piece that holds the first line
        // of the paragraph starts the paragraph, and a piece that holds the
        // last line ends it.
        return result.map { piece in
            var piece = piece
            let holdsFirst = piece.lines.first?.lineIndex == 0
            let holdsLast = piece.lines.last?.lineIndex == lastLine
            piece.startsParagraph = holdsFirst
            piece.endsParagraph = holdsLast
            piece.spaceBefore = holdsFirst ? paragraph.spaceBefore : 0
            piece.spaceAfter = holdsLast ? paragraph.spaceAfter : 0
            return piece
        }
    }

    /// Splits a table into the pieces that fit on the pages.
    ///
    /// The splitter decides how the table splits. When it gives no piece,
    /// the table moves to the next page.
    private func splitTable(
        _ table: LaidOutTable,
        _ model: Table,
        room: Double,
        used: Double,
        warnings: inout [String]
    ) -> [TableFragment] {
        var splitter = TableSplitter(
            table: table,
            model: model,
            room: room,
            used: used
        )
        let pieces = splitter.split()
        warnings.append(contentsOf: splitter.warnings)
        return pieces
    }

    /// Whether a block before a caption is the table the caption belongs to.
    ///
    /// A caption under a table is bound to the table through the last row of
    /// the table, so the caption follows the table and nothing else.
    private func bindsToTable(before block: LaidOutBlock?) -> Bool {
        guard let block else { return false }
        if case .table = block { return true }
        return false
    }

    /// The table that follows a caption, when the caption is over a table.
    ///
    /// The caption over a table is the block before the table, so the table
    /// is the block that follows the caption.
    private func tableAfterCaption(at index: Int) -> (table: LaidOutTable, model: Table)? {
        let next = index + 1
        guard next < blocks.count else { return nil }
        if case .table(let table, let model) = blocks[next] { return (table, model) }
        return nil
    }

    /// Whether a caption and the table it is over fit in the room that is
    /// left over.
    ///
    /// The caption over a table carries its own binding, so the caption and
    /// the table stay together.
    ///
    /// A table that breaks across pages only needs its first row to fit
    /// under the caption: the rest of the table goes to the next page. A
    /// table that does not break moves to the next page whole, so the
    /// caption and the whole table have to fit together.
    private func tableFits(
        _ table: LaidOutTable,
        model: Table,
        caption: LaidOutParagraph,
        in room: Double
    ) -> Bool {
        let captionHeight = caption.lines.reduce(0.0) { $0 + $1.height } + caption.spaceBefore
        guard captionHeight <= room else { return false }
        let left = room - captionHeight
        switch model.pageBreak {
        case .none:
            let height = table.rows.reduce(0.0) { $0 + $1.height }
            return height <= left
        case .cell, .table:
            guard let firstRow = table.rows.first else { return true }
            return firstRow.height <= left
        }
    }

    /// Whether a paragraph fits in a room.
    ///
    /// The room is the height that is left on the page.
    private func fits(_ paragraph: LaidOutParagraph, in room: Double) -> Bool {
        let height = paragraph.lines.reduce(0.0) { $0 + $1.height }
        return paragraph.spaceBefore + height <= room
    }

    /// A fragment of a paragraph, with the flags that say where it starts and
    /// where it ends.
    private func fragment(
        of paragraph: LaidOutParagraph,
        lines: [LaidOutLine],
        first: Int,
        last: Int,
        total: Int
    ) -> ParagraphFragment {
        ParagraphFragment(
            lines: lines,
            spaceBefore: first == 0 ? paragraph.spaceBefore : 0,
            spaceAfter: last == total ? paragraph.spaceAfter : 0,
            properties: paragraph.properties,
            alignment: paragraph.alignment,
            indentLeft: paragraph.indentLeft,
            indentRight: paragraph.indentRight,
            indentFirstLine: paragraph.indentFirstLine,
            startsParagraph: first == 0,
            endsParagraph: last == total
        )
    }
}
