// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// What sits on a page. Section 9, pagination.
///
/// A paragraph that splits between its lines leaves a fragment on each page,
/// and a table that splits leaves a piece on each page. The paginator
/// produces these; the PDF renderer draws them.

/// One piece of a paragraph that sits on a page.
struct ParagraphFragment: Equatable, Sendable {
    /// The lines of the paragraph that sit on the page.
    var lines: [LaidOutLine]
    /// The space above the paragraph, when the fragment starts the paragraph.
    var spaceBefore: Double
    /// The space below the paragraph, when the fragment ends the paragraph.
    var spaceAfter: Double
    /// The properties of the paragraph.
    var properties: ParaProps
    /// The alignment of the paragraph.
    var alignment: TextAlignment
    /// The indent on the left.
    var indentLeft: Double
    /// The indent on the right.
    var indentRight: Double
    /// The indent of the first line.
    var indentFirstLine: Double
    /// Whether the fragment starts the paragraph.
    var startsParagraph: Bool
    /// Whether the fragment ends the paragraph.
    var endsParagraph: Bool

    init(
        lines: [LaidOutLine],
        spaceBefore: Double = 0,
        spaceAfter: Double = 0,
        properties: ParaProps = ParaProps(id: 0),
        alignment: TextAlignment = .left,
        indentLeft: Double = 0,
        indentRight: Double = 0,
        indentFirstLine: Double = 0,
        startsParagraph: Bool = true,
        endsParagraph: Bool = true
    ) {
        self.lines = lines
        self.spaceBefore = spaceBefore
        self.spaceAfter = spaceAfter
        self.properties = properties
        self.alignment = alignment
        self.indentLeft = indentLeft
        self.indentRight = indentRight
        self.indentFirstLine = indentFirstLine
        self.startsParagraph = startsParagraph
        self.endsParagraph = endsParagraph
    }

    /// The height the fragment takes, in points.
    var height: Double {
        let above = startsParagraph ? spaceBefore : 0
        let below = endsParagraph ? spaceAfter : 0
        let lines = self.lines.reduce(0.0) { $0 + $1.height }
        return above + below + lines
    }

    /// The text of the fragment.
    ///
    /// The runs of a line are split by their script class, so the text of
    /// the fragment is the text of its lines joined.
    var text: String {
        lines.flatMap { $0.runs }.map { $0.run.text }.joined()
    }
}

/// One piece of a table that sits on a page.
struct TableFragment: Equatable, Sendable {
    /// The rows of the table that sit on the page.
    var rows: [LaidOutTableRow]
    /// The rows the table repeats at the top of the page.
    ///
    /// These rows are the leading rows of the table whose cells are marked
    /// as header cells. They are empty when the table repeats no header, and
    /// also when the fragment is the first piece of the table.
    var repeatedRows: [LaidOutTableRow]
    /// Whether the fragment is the first piece of the table.
    var isFirstPiece: Bool
    /// Whether the fragment is the last piece of the table.
    var isLastPiece: Bool
    /// The properties of the table.
    var table: Table

    init(
        rows: [LaidOutTableRow] = [],
        repeatedRows: [LaidOutTableRow] = [],
        isFirstPiece: Bool = true,
        isLastPiece: Bool = true,
        table: Table = Table()
    ) {
        self.rows = rows
        self.repeatedRows = repeatedRows
        self.isFirstPiece = isFirstPiece
        self.isLastPiece = isLastPiece
        self.table = table
    }

    /// The height the fragment takes, in points.
    ///
    /// The repeated rows count: they are drawn at the top of the page.
    var height: Double {
        let repeated = repeatedRows.reduce(0.0) { $0 + $1.height }
        let body = rows.reduce(0.0) { $0 + $1.height }
        return repeated + body
    }
}

/// One piece of a block that sits on a page.
enum PageContent: Equatable, Sendable {
    /// A piece of a paragraph.
    case paragraph(ParagraphFragment)
    /// A piece of a table.
    case table(TableFragment)
    /// A box that holds something that is not text.
    case box(BoxFragment)
    /// A separator.
    case separator
}

/// One box that sits on a page.
///
/// A box holds a picture, or an object the engine cannot draw. The box
/// stands on its own in the flow of the body, so it never breaks.
struct BoxFragment: Equatable, Sendable {
    /// The box.
    var box: InlineBox
    /// The space above the box.
    var spaceBefore: Double
    /// The space below the box.
    var spaceAfter: Double

    init(box: InlineBox, spaceBefore: Double = 0, spaceAfter: Double = 0) {
        self.box = box
        self.spaceBefore = spaceBefore
        self.spaceAfter = spaceAfter
    }

    /// The height the box takes, in points.
    var height: Double {
        spaceBefore + box.size.height + spaceAfter
    }
}

/// One page of the flow of a section.
struct Page: Equatable, Sendable {
    /// The geometry of the page.
    var geometry: PageGeometry
    /// What sits on the page, in order.
    var content: [PageContent]
    /// The number of the page, counted from the start of the document.
    var number: Int
    /// The number of the page, counted from the start of its section.
    var sectionNumber: Int
    /// The text of the page number, in the form the control names.
    var numberText: String
    /// The page number control of the section the page belongs to.
    var numberControl: PageNumberControl?
    /// The header of the section, laid out.
    var header: [LaidOutParagraph]
    /// The footer of the section, laid out.
    var footer: [LaidOutParagraph]

    init(
        geometry: PageGeometry,
        content: [PageContent] = [],
        number: Int = 1,
        sectionNumber: Int = 1,
        numberText: String = "",
        numberControl: PageNumberControl? = nil,
        header: [LaidOutParagraph] = [],
        footer: [LaidOutParagraph] = []
    ) {
        self.geometry = geometry
        self.content = content
        self.number = number
        self.sectionNumber = sectionNumber
        self.numberText = numberText
        self.numberControl = numberControl
        self.header = header
        self.footer = footer
    }

    /// The height the content of the page takes, in points.
    var usedHeight: Double {
        content.reduce(0.0) { total, item in
            switch item {
            case .paragraph(let fragment):
                return total + fragment.height
            case .table(let fragment):
                return total + fragment.height
            case .box(let fragment):
                return total + fragment.height
            case .separator:
                return total
            }
        }
    }
}

/// A block that has been laid out and waits to be flowed into the pages.
enum LaidOutBlock: Equatable, Sendable {
    /// A paragraph.
    case paragraph(LaidOutParagraph)
    /// A table, with the model table beside it.
    ///
    /// The model table carries the break mode, the repeat header flag and
    /// the header cells, and the laid out table carries the places the rows
    /// and the cells sit at.
    case table(LaidOutTable, Table)
    /// A caption of a table, and the side the caption sits on.
    ///
    /// A caption at the bottom of a table is bound to the table through the
    /// last row of the table, and a caption at the top of a table carries
    /// its own binding. The binding is the same one the DOCX writer uses,
    /// so the DOCX and the PDF are one rule.
    case caption(LaidOutParagraph, CaptionPosition)
    /// A box that holds something that is not text.
    ///
    /// A picture that stands in the flow of the body, and an object the
    /// engine cannot draw, are both boxes. The box stands on its own and
    /// never breaks, so it moves to the next page when it does not fit.
    case box(InlineBox)
    /// A paragraph that only separates two blocks.
    case separator
}

/// The result of paginating a section.
struct PaginatedSection: Equatable, Sendable {
    /// The pages of the section, in order.
    var pages: [Page]
    /// The geometry of the pages.
    var geometry: PageGeometry
    /// The warnings the pagination produced.
    var warnings: [String]

    init(
        pages: [Page] = [],
        geometry: PageGeometry = PageGeometry(width: 0, height: 0),
        warnings: [String] = []
    ) {
        self.pages = pages
        self.geometry = geometry
        self.warnings = warnings
    }
}
