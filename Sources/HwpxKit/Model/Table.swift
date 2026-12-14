// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// A table of the document. Section 6.3.
public struct Table: Equatable, Sendable {
    /// The number of rows the table has.
    public var rowCount: Int
    /// The number of columns the table has.
    public var columnCount: Int
    /// The width of the table.
    public var width: Unit
    /// The height of the table.
    public var height: Unit
    /// How the table is anchored in the text.
    public var anchor: Anchor
    /// The margin outside the table.
    public var outerMargin: Insets
    /// The margin inside the cells.
    public var innerMargin: Insets
    /// The border fill the table refers to.
    public var borderFillID: Int?
    /// Whether the header row repeats on every page.
    public var repeatHeader: Bool
    /// How the table breaks across pages.
    public var pageBreak: TableBreak
    /// The cells of the table, only the real ones, each with its address.
    public var cells: [TableCell]
    /// The caption of the table, the one a writer should use.
    public var caption: Caption?
    /// Every caption of the table, by side. A table can carry one above and
    /// one below.
    public var captions: [CaptionPosition: [Paragraph]]
    /// The columns of the table, when the document gives their widths.
    public var columnWidths: [Unit]
    /// Where the document placed the table, when it is not a character of
    /// the text.
    public var placement = Placement()

    public init(
        rowCount: Int = 0,
        columnCount: Int = 0,
        width: Unit = .hwp(0),
        height: Unit = .hwp(0),
        anchor: Anchor = Anchor(),
        outerMargin: Insets = Insets(),
        innerMargin: Insets = Insets(),
        borderFillID: Int? = nil,
        repeatHeader: Bool = false,
        pageBreak: TableBreak = .none,
        cells: [TableCell] = [],
        caption: Caption? = nil,
        captions: [CaptionPosition: [Paragraph]] = [:],
        columnWidths: [Unit] = []
    ) {
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.width = width
        self.height = height
        self.anchor = anchor
        self.outerMargin = outerMargin
        self.innerMargin = innerMargin
        self.borderFillID = borderFillID
        self.repeatHeader = repeatHeader
        self.pageBreak = pageBreak
        self.cells = cells
        self.caption = caption
        self.captions = captions
        self.columnWidths = columnWidths
    }

    /// The cells that sit in the given row.
    public func cells(inRow row: Int) -> [TableCell] {
        cells.filter { $0.row == row }
    }

    /// The cells that sit in the given column.
    public func cells(inColumn column: Int) -> [TableCell] {
        cells.filter { $0.column == column }
    }
}

/// How a table is anchored in the text. Section 6.3.
public struct Anchor: Equatable, Sendable {
    /// Whether the table sits in the text flow or floats.
    public var isInline: Bool
    /// The wrap mode of a floating table.
    public var wrapMode: String
    /// The offsets of a floating table.
    public var offsets: Insets
    /// The position of a floating table.
    public var position: String
    /// The horizontal reference of a floating table.
    public var horizontalReference: String
    /// The vertical reference of a floating table.
    public var verticalReference: String
    /// Where a floating table sits across the page: LEFT, CENTER or RIGHT.
    public var horizontalAlign: String = "LEFT"

    public init(
        isInline: Bool = true,
        wrapMode: String = "SQUARE",
        offsets: Insets = Insets(),
        position: String = "RELATIVE",
        horizontalReference: String = "COLUMN",
        verticalReference: String = "PARAGRAPH"
    ) {
        self.isInline = isInline
        self.wrapMode = wrapMode
        self.offsets = offsets
        self.position = position
        self.horizontalReference = horizontalReference
        self.verticalReference = verticalReference
    }
}

/// How a table breaks across pages. Section 6.3.
public enum TableBreak: String, Equatable, Sendable, CaseIterable {
    case none
    case table
    case cell
}

/// One cell of a table.
public struct TableCell: Equatable, Sendable {
    /// The row the cell sits in.
    public var row: Int
    /// The column the cell sits in.
    public var column: Int
    /// The number of rows the cell spans.
    public var rowSpan: Int
    /// The number of columns the cell spans.
    public var columnSpan: Int
    /// The width of the cell.
    public var width: Unit
    /// The height of the cell.
    public var height: Unit
    /// The margin inside the cell, when the cell has its own.
    public var margin: Insets?
    /// The border fill the cell refers to.
    public var borderFillID: Int?
    /// Whether the cell is a header cell.
    public var isHeader: Bool
    /// The vertical alignment of the text in the cell.
    public var verticalAlign: VerticalAlignment
    /// The paragraphs inside the cell.
    public var paragraphs: [Paragraph]

    public init(
        row: Int = 0,
        column: Int = 0,
        rowSpan: Int = 1,
        columnSpan: Int = 1,
        width: Unit = .hwp(0),
        height: Unit = .hwp(0),
        margin: Insets? = nil,
        borderFillID: Int? = nil,
        isHeader: Bool = false,
        verticalAlign: VerticalAlignment = .top,
        paragraphs: [Paragraph] = []
    ) {
        self.row = row
        self.column = column
        self.rowSpan = rowSpan
        self.columnSpan = columnSpan
        self.width = width
        self.height = height
        self.margin = margin
        self.borderFillID = borderFillID
        self.isHeader = isHeader
        self.verticalAlign = verticalAlign
        self.paragraphs = paragraphs
    }

    /// The blocks inside the cell.
    public var blocks: [Block] {
        paragraphs.map { Block.paragraph($0) }
    }
}

/// The vertical alignment of the text in a cell.
public enum VerticalAlignment: String, Equatable, Sendable {
    case top
    case center
    case bottom
}

/// A caption of a table or a picture. Section 5, captions.
public struct Caption: Equatable, Sendable {
    /// The text of the caption.
    public var text: String
    /// Where the caption sits relative to the object.
    public var position: CaptionPosition
    /// The number the caption carries.
    public var number: Int?
    /// The paragraphs of the caption.
    public var paragraphs: [Paragraph]

    public init(
        text: String = "",
        position: CaptionPosition = .bottom,
        number: Int? = nil,
        paragraphs: [Paragraph] = []
    ) {
        self.text = text
        self.position = position
        self.number = number
        self.paragraphs = paragraphs
    }
}

/// Where a caption sits relative to its object.
public enum CaptionPosition: String, Equatable, Sendable {
    case top
    case bottom
}
