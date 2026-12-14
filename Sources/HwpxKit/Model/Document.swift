// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The document model root. Section 6.3.
///
/// The model is neutral: it holds what the document said, not what a writer
/// can express. A writer maps it onto its own format and reports what it had
/// to drop.
public struct Document: Equatable, Sendable {
    /// The metadata of the document.
    public var metadata: DocumentMetadata
    /// The fonts the document defines, by script and identifier.
    public var fonts: [Script: [Int: FontFace]]
    /// The border and fill definitions the document shares.
    public var borderFills: [Int: BorderFill]
    /// The character properties the document defines.
    public var charProps: [Int: CharProps]
    /// The paragraph properties the document defines.
    public var paraProps: [Int: ParaProps]
    /// The tab definitions the document defines.
    public var tabDefs: [Int: TabDef]
    /// The bullets the document defines.
    public var bullets: [Int: BulletDefinition]
    /// The numbering definitions the document has.
    public var numberings: [Int: Numbering]
    /// The styles the document defines.
    public var styles: [Int: Style]
    /// The sections of the document.
    public var sections: [Section]
    /// The binary items the package holds, by identifier.
    public var binaries: [String: BinaryItem]

    public init(
        metadata: DocumentMetadata = DocumentMetadata(),
        fonts: [Script: [Int: FontFace]] = [:],
        borderFills: [Int: BorderFill] = [:],
        charProps: [Int: CharProps] = [:],
        paraProps: [Int: ParaProps] = [:],
        tabDefs: [Int: TabDef] = [:],
        bullets: [Int: BulletDefinition] = [:],
        numberings: [Int: Numbering] = [:],
        styles: [Int: Style] = [:],
        sections: [Section] = [],
        binaries: [String: BinaryItem] = [:]
    ) {
        self.metadata = metadata
        self.fonts = fonts
        self.borderFills = borderFills
        self.charProps = charProps
        self.paraProps = paraProps
        self.tabDefs = tabDefs
        self.bullets = bullets
        self.numberings = numberings
        self.styles = styles
        self.sections = sections
        self.binaries = binaries
    }

    /// The name of the font a script names, when the document knows it.
    ///
    /// The character properties of a document name a font by its
    /// identifier, and the header part gives the identifier its name. A
    /// writer needs the name, because a format names a font by its name and
    /// not by a number of the source document.
    ///
    /// - Parameters:
    ///   - script: the script the font is for.
    ///   - identifier: the identifier of the font, as the document writes it.
    /// - Returns: the name of the font, or nil when the document has no
    ///   font with that identifier.
    public func fontName(forScript script: Script, identifier: String) -> String? {
        guard let id = Int(identifier) else { return nil }
        if let face = fonts[script]?[id] { return face.name }
        // A document may name a font of one script with the identifier of
        // another script, so the other scripts are searched as well.
        for faces in fonts.values {
            if let face = faces[id] { return face.name }
        }
        return nil
    }

    /// The counts the report carries. Section 6.4.
    ///
    /// One pass over the model, so a writer can fill the same counts from what
    /// it wrote and compare them with the reader's numbers.
    public var counts: ConversionReport.Counts {
        var counter = DocumentCounter()
        for section in sections {
            counter.visit(blocks: section.blocks)
            for header in section.headers {
                counter.visit(paragraphs: header.paragraphs)
            }
            for footer in section.footers {
                counter.visit(paragraphs: footer.paragraphs)
            }
        }
        return counter.counts
    }
}

/// Walks the model once and counts what the report needs.
struct DocumentCounter {
    private(set) var counts = ConversionReport.Counts()

    mutating func visit(blocks: [Block]) {
        for block in blocks {
            switch block {
            case .paragraph(let paragraph):
                visit(paragraph: paragraph)
            case .table(let table):
                counts.tables += 1
                counts.cells += table.cells.count
                for cell in table.cells {
                    if cell.rowSpan > 1 || cell.columnSpan > 1 {
                        counts.mergedCells += 1
                    }
                    visit(paragraphs: cell.paragraphs)
                }
                for paragraphs in table.captions.values {
                    visit(paragraphs: paragraphs)
                }
            case .picture:
                counts.pictures += 1
            case .separator:
                break
            }
        }
    }

    mutating func visit(paragraphs: [Paragraph]) {
        for paragraph in paragraphs {
            visit(paragraph: paragraph)
        }
    }

    mutating func visit(paragraph: Paragraph) {
        counts.paragraphs += 1
        for inline in paragraph.inlines {
            visit(inline: inline)
        }
    }

    private mutating func visit(inline: Inline) {
        switch inline {
        case .text(let run):
            counts.runs += 1
            counts.characters += run.text.unicodeScalars.count
            if run.charProps.shadeColor != nil {
                counts.highlights += 1
            }
        case .hyperlink(let link):
            counts.characters += link.text.unicodeScalars.count
        case .field(let field):
            counts.characters += field.text.unicodeScalars.count
        case .bullet(let bullet):
            counts.characters += bullet.text.unicodeScalars.count
        case .unsupported(let object):
            counts.characters += object.text.unicodeScalars.count
        case .footnote(let footnote):
            counts.characters += footnote.text.unicodeScalars.count
        case .endnote(let endnote):
            counts.characters += endnote.text.unicodeScalars.count
        case .memo(let memo):
            counts.memos += 1
            counts.characters += memo.text.unicodeScalars.count
        case .picture:
            counts.pictures += 1
        case .table(let table):
            counts.tables += 1
            counts.cells += table.cells.count
            for cell in table.cells {
                if cell.rowSpan > 1 || cell.columnSpan > 1 {
                    counts.mergedCells += 1
                }
                visit(paragraphs: cell.paragraphs)
            }
            for paragraphs in table.captions.values {
                visit(paragraphs: paragraphs)
            }
        case .tab, .lineBreak:
            break
        case .group(let items):
            for item in items {
                visit(inline: item)
            }
        }
    }
}

/// One section of the document.
public struct Section: Equatable, Sendable {
    /// The size and margins of the pages of the section.
    public var page: PageSetup
    /// The columns of the section.
    public var columns: ColumnSetup
    /// The headers of the section.
    public var headers: [HeaderFooter]
    /// The footers of the section.
    public var footers: [HeaderFooter]
    /// The blocks of the section.
    public var blocks: [Block]
    /// The start number of the pages of the section.
    public var startPageNumber: Int

    public init(
        page: PageSetup = PageSetup(),
        columns: ColumnSetup = ColumnSetup(),
        headers: [HeaderFooter] = [],
        footers: [HeaderFooter] = [],
        blocks: [Block] = [],
        startPageNumber: Int = 1
    ) {
        self.page = page
        self.columns = columns
        self.headers = headers
        self.footers = footers
        self.blocks = blocks
        self.startPageNumber = startPageNumber
    }
}

/// The page setup of a section.
public struct PageSetup: Equatable, Sendable {
    /// Where the editor draws the page number, such as BOTTOM_CENTER, when
    /// it draws one.
    public var pageNumberPosition: String?
    /// The character the editor draws on both sides of the page number.
    public var pageNumberSideCharacter: String = ""
    /// The effective width of the page.
    public var width: Unit
    /// The effective height of the page.
    public var height: Unit
    /// The left margin.
    public var marginLeft: Unit
    /// The right margin.
    public var marginRight: Unit
    /// The top margin.
    public var marginTop: Unit
    /// The bottom margin.
    public var marginBottom: Unit
    /// The header distance from the top edge.
    public var headerMargin: Unit
    /// The footer distance from the bottom edge.
    public var footerMargin: Unit
    /// The gutter added to the left margin.
    public var gutterMargin: Unit
    /// The orientation the page came from.
    public var orientation: PageOrientation
    /// The border fill of the page.
    public var borderFillID: Int?
    /// Whether the section starts on a new page.
    public var breakType: String

    public init(
        width: Unit = .hwp(0),
        height: Unit = .hwp(0),
        marginLeft: Unit = .hwp(0),
        marginRight: Unit = .hwp(0),
        marginTop: Unit = .hwp(0),
        marginBottom: Unit = .hwp(0),
        headerMargin: Unit = .hwp(0),
        footerMargin: Unit = .hwp(0),
        gutterMargin: Unit = .hwp(0),
        orientation: PageOrientation = .portrait,
        borderFillID: Int? = nil,
        breakType: String = "CONTINUOUS"
    ) {
        self.width = width
        self.height = height
        self.marginLeft = marginLeft
        self.marginRight = marginRight
        self.marginTop = marginTop
        self.marginBottom = marginBottom
        self.headerMargin = headerMargin
        self.footerMargin = footerMargin
        self.gutterMargin = gutterMargin
        self.orientation = orientation
        self.borderFillID = borderFillID
        self.breakType = breakType
    }
}

/// The columns of a section.
public struct ColumnSetup: Equatable, Sendable {
    /// The number of columns.
    public var count: Int
    /// The gap between the columns.
    public var gap: Unit
    /// Whether the columns have equal width.
    public var isEqualWidth: Bool

    public init(count: Int = 1, gap: Unit = .hwp(0), isEqualWidth: Bool = true) {
        self.count = count
        self.gap = gap
        self.isEqualWidth = isEqualWidth
    }
}

/// A header or a footer of a section.
public struct HeaderFooter: Equatable, Sendable {
    /// The paragraphs of the header or footer.
    public var paragraphs: [Paragraph]

    public init(paragraphs: [Paragraph] = []) {
        self.paragraphs = paragraphs
    }
}

/// The metadata of the document.
public struct DocumentMetadata: Equatable, Sendable {
    /// The title of the document.
    public var title: String
    /// The subject of the document.
    public var subject: String
    /// The author of the document.
    public var author: String
    /// The keywords of the document.
    public var keywords: String
    /// The summary of the document.
    public var summary: String
    /// The date the document was created.
    public var created: String
    /// The date the document was last changed.
    public var modified: String

    public init(
        title: String = "",
        subject: String = "",
        author: String = "",
        keywords: String = "",
        summary: String = "",
        created: String = "",
        modified: String = ""
    ) {
        self.title = title
        self.subject = subject
        self.author = author
        self.keywords = keywords
        self.summary = summary
        self.created = created
        self.modified = modified
    }
}

/// One cached line of the layout the document came with.
public struct LineSegment: Equatable, Sendable {
    /// The position of the text on the line, in UTF 16 code units.
    public var textPos: Int
    /// The vertical position of the line.
    public var vertPos: Int
    /// The vertical size of the line.
    public var vertSize: Int
    /// The height of the text on the line.
    public var textHeight: Int
    /// The baseline of the text.
    public var baseline: Int
    /// The spacing between the lines.
    public var spacing: Int
    /// The horizontal position of the line.
    public var horzPos: Int
    /// The horizontal size of the line.
    public var horzSize: Int
    /// The flags of the line.
    public var flags: Int

    public init(
        textPos: Int = 0,
        vertPos: Int = 0,
        vertSize: Int = 0,
        textHeight: Int = 0,
        baseline: Int = 0,
        spacing: Int = 0,
        horzPos: Int = 0,
        horzSize: Int = 0,
        flags: Int = 0
    ) {
        self.textPos = textPos
        self.vertPos = vertPos
        self.vertSize = vertSize
        self.textHeight = textHeight
        self.baseline = baseline
        self.spacing = spacing
        self.horzPos = horzPos
        self.horzSize = horzSize
        self.flags = flags
    }
}
