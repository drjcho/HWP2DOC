// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// A script a font or a character property can name. Section 5, quirk 4.
public enum Script: String, CaseIterable, Equatable, Sendable {
    case hangul
    case latin
    case hanja
    case japanese
    case other
    case symbol
    case user
}

/// A font face the document defines.
public struct FontFace: Equatable, Sendable {
    /// The name of the font.
    public var name: String
    /// The kind of the font, such as "TTF" or "ODTT".
    public var kind: String
    /// Whether the font is embedded in the package.
    public var isEmbedded: Bool

    public init(name: String, kind: String = "", isEmbedded: Bool = false) {
        self.name = name
        self.kind = kind
        self.isEmbedded = isEmbedded
    }
}

/// A fill and border definition the document shares.
public struct BorderFill: Equatable, Sendable {
    /// The identifier of the definition.
    public var id: Int
    /// The borders the definition carries.
    public var borders: [BorderStyle]
    /// The fill colour of the definition, as 0xRRGGBB, when it has one.
    public var fillColor: Int?
    /// The name of the fill, when the document names it.
    public var fillName: String
    /// The diagonal from the top left to the bottom right, when the
    /// definition has one.
    public var diagonalDown: BorderStyle?
    /// The diagonal from the top right to the bottom left, when the
    /// definition has one.
    public var diagonalUp: BorderStyle?

    public init(
        id: Int,
        borders: [BorderStyle] = [],
        fillColor: Int? = nil,
        fillName: String = "",
        diagonalDown: BorderStyle? = nil,
        diagonalUp: BorderStyle? = nil
    ) {
        self.id = id
        self.borders = borders
        self.fillColor = fillColor
        self.fillName = fillName
        self.diagonalDown = diagonalDown
        self.diagonalUp = diagonalUp
    }

    /// The edge of a cell a border belongs to.
    public enum Edge: String, Equatable, Sendable, CaseIterable {
        /// The left edge of the cell.
        case left
        /// The right edge of the cell.
        case right
        /// The top edge of the cell.
        case top
        /// The bottom edge of the cell.
        case bottom
        /// The edge between two rows.
        case horizontal
        /// The edge between two columns.
        case vertical
    }

    /// The border of an edge.
    ///
    /// The borders of a definition are stored in the order the document
    /// writes them: the left, the right, the top, the bottom, the
    /// horizontal and the vertical border.
    public func border(_ edge: Edge) -> BorderStyle? {
        let index: Int
        switch edge {
        case .left: index = 0
        case .right: index = 1
        case .top: index = 2
        case .bottom: index = 3
        case .horizontal: index = 4
        case .vertical: index = 5
        }
        guard index < borders.count else { return nil }
        return borders[index]
    }

    /// The border of an edge that is drawn, or nothing when the edge has no
    /// border.
    public func visibleBorder(_ edge: Edge) -> BorderStyle? {
        guard let border = border(edge), border.kind != .none else { return nil }
        return border
    }
}

/// The character level properties the document defines.
public struct CharProps: Equatable, Sendable {
    /// The identifier of the properties.
    public var id: Int
    /// The height of the text, in 1/100 pt.
    public var height: Int
    /// The colour of the text, as 0xRRGGBB.
    public var textColor: Int
    /// The shade colour behind the text, as 0xRRGGBB.
    public var shadeColor: Int?
    /// The font name for each script.
    public var fonts: [Script: String]
    /// The character width for each script, in percent.
    public var ratios: [Script: Int]
    /// The letter spacing for each script, in percent of the font size.
    public var spacings: [Script: Int]
    /// The relative size for each script, in percent.
    public var relativeSizes: [Script: Int]
    /// The offset for each script, in 1/100 pt.
    public var offsets: [Script: Int]
    /// Whether the text is bold.
    public var bold: Bool
    /// Whether the text is italic.
    public var italic: Bool
    /// The underline type of the text.
    public var underlineType: String
    /// The underline shape of the text.
    public var underlineShape: String
    /// The underline colour, as 0xRRGGBB.
    public var underlineColor: Int
    /// Whether the text is struck out.
    public var strikeout: Bool
    /// Whether the text has an outline.
    public var outline: Bool
    /// Whether the text has a shadow.
    public var shadow: Bool
    /// The vertical position of the text: 0 normal, 1 superscript, 2 subscript.
    public var verticalAlign: Int
    /// The border fill the properties refer to.
    public var borderFillID: Int?

    public init(
        id: Int,
        height: Int = 1000,
        textColor: Int = 0x000000,
        shadeColor: Int? = nil,
        fonts: [Script: String] = [:],
        ratios: [Script: Int] = [:],
        spacings: [Script: Int] = [:],
        relativeSizes: [Script: Int] = [:],
        offsets: [Script: Int] = [:],
        bold: Bool = false,
        italic: Bool = false,
        underlineType: String = "NONE",
        underlineShape: String = "",
        underlineColor: Int = 0x000000,
        strikeout: Bool = false,
        outline: Bool = false,
        shadow: Bool = false,
        verticalAlign: Int = 0,
        borderFillID: Int? = nil
    ) {
        self.id = id
        self.height = height
        self.textColor = textColor
        self.shadeColor = shadeColor
        self.fonts = fonts
        self.ratios = ratios
        self.spacings = spacings
        self.relativeSizes = relativeSizes
        self.offsets = offsets
        self.bold = bold
        self.italic = italic
        self.underlineType = underlineType
        self.underlineShape = underlineShape
        self.underlineColor = underlineColor
        self.strikeout = strikeout
        self.outline = outline
        self.shadow = shadow
        self.verticalAlign = verticalAlign
        self.borderFillID = borderFillID
    }
}

/// The line spacing rules of a paragraph. Section 5.
public enum LineSpacingType: String, Equatable, Sendable {
    case percent = "PERCENT"
    case fixed = "FIXED"
    case betweenFontLines = "BETWEEN_FONT_LINES"
    case betweenFontLinesAtLeast = "BETWEEN_FONT_LINES_AT_LEAST"
    case betweenFontLinesWithExtra = "BETWEEN_FONT_LINES_WITH_EXTRA"
    case inheritFromLinkedStyle = "INHERIT_FROM_LINKED_STYLE"
    case onlyInFixed = "ONLY_IN_FIXED"
}

/// The heading kind of a paragraph.
public enum HeadingKind: String, Equatable, Sendable {
    case none
    case outline
    case number
    case bullet
}

/// The paragraph level properties the document defines.
public struct ParaProps: Equatable, Sendable {
    /// The identifier of the properties.
    public var id: Int
    /// The alignment of the text.
    public var alignment: TextAlignment
    /// The heading kind of the paragraph.
    public var heading: HeadingKind
    /// The identifier of the bullet, when the heading is a bullet.
    public var bulletID: Int?
    /// The level of the bullet.
    public var bulletLevel: Int
    /// Whether the paragraph starts on a new page.
    public var pageBreakBefore: Bool
    /// Whether the paragraph starts in a new column.
    public var columnBreakBefore: Bool
    /// The break setting of the paragraph, for example BREAK_WORD.
    public var breakSetting: String
    /// Whether the lines of the paragraph stay together.
    public var keepLines: Bool
    /// Whether the lines of the paragraph are not left alone at the top or
    /// the bottom of a page.
    public var widowControl: Bool
    /// The indent of the first line.
    public var indentFirstLine: Int
    /// The indent on the left.
    public var indentLeft: Int
    /// The indent on the right.
    public var indentRight: Int
    /// The space above the paragraph.
    public var spaceBefore: Int
    /// The space below the paragraph.
    public var spaceAfter: Int
    /// The line spacing rule.
    public var lineSpacingType: LineSpacingType
    /// The value of the line spacing rule.
    public var lineSpacingValue: Int
    /// The tab definition the paragraph uses.
    public var tabDefID: Int?
    /// The border fill the paragraph refers to.
    public var borderFillID: Int?
    /// Whether the paragraph stays with the one that follows it.
    public var keepWithNext: Bool
    /// Whether the text is condensed to fit the line.
    public var condense: Bool
    /// Whether the text snaps to the document grid.
    public var snapToGrid: Bool
    /// Room a writer may give the lines past the left indent, in HWPUNIT.
    public var slackLeft = 0
    /// Room a writer may give the lines past the right indent, in HWPUNIT.
    public var slackRight = 0
    /// Whether the editor adds space between Korean and Latin text.
    public var autoSpaceLatin: Bool = false
    /// Whether the editor adds space between Korean text and digits.
    public var autoSpaceDigits: Bool = false

    public init(
        id: Int,
        alignment: TextAlignment = .justify,
        heading: HeadingKind = .none,
        bulletID: Int? = nil,
        bulletLevel: Int = 0,
        pageBreakBefore: Bool = false,
        columnBreakBefore: Bool = false,
        breakSetting: String = "",
        keepLines: Bool = false,
        widowControl: Bool = true,
        indentFirstLine: Int = 0,
        indentLeft: Int = 0,
        indentRight: Int = 0,
        spaceBefore: Int = 0,
        spaceAfter: Int = 0,
        lineSpacingType: LineSpacingType = .percent,
        lineSpacingValue: Int = 100,
        tabDefID: Int? = nil,
        borderFillID: Int? = nil,
        keepWithNext: Bool = false,
        condense: Bool = false,
        snapToGrid: Bool = true
    ) {
        self.id = id
        self.alignment = alignment
        self.heading = heading
        self.bulletID = bulletID
        self.bulletLevel = bulletLevel
        self.pageBreakBefore = pageBreakBefore
        self.columnBreakBefore = columnBreakBefore
        self.breakSetting = breakSetting
        self.keepLines = keepLines
        self.widowControl = widowControl
        self.indentFirstLine = indentFirstLine
        self.indentLeft = indentLeft
        self.indentRight = indentRight
        self.spaceBefore = spaceBefore
        self.spaceAfter = spaceAfter
        self.lineSpacingType = lineSpacingType
        self.lineSpacingValue = lineSpacingValue
        self.tabDefID = tabDefID
        self.borderFillID = borderFillID
        self.keepWithNext = keepWithNext
        self.condense = condense
        self.snapToGrid = snapToGrid
    }

    /// The indents of the paragraph that are not off the page, in HWPUNIT.
    ///
    /// A negative first line indent of HWP hangs the lines after the first:
    /// the first line starts at the left indent and the others start that
    /// much further right. Word and the layout start the first line at the
    /// left indent plus the first line indent, so a hanging paragraph moves
    /// its left indent right by the amount it hangs.
    ///
    /// The layout and the DOCX writer both read these values, so the PDF and
    /// the DOCX of a paragraph agree about where its lines start.
    public var clampedIndents: (left: Int, right: Int, first: Int) {
        let left = max(0, indentLeft)
        let right = max(0, indentRight)
        if indentFirstLine < 0 {
            return (left - indentFirstLine, right, indentFirstLine)
        }
        return (left, right, indentFirstLine)
    }
}

/// A tab stop definition.
public struct TabDef: Equatable, Sendable {
    /// The identifier of the definition.
    public var id: Int
    /// The tab positions, in HWPUNIT.
    public var positions: [Int]

    public init(id: Int, positions: [Int] = []) {
        self.id = id
        self.positions = positions
    }
}

/// A bullet the document defines.
public struct BulletDefinition: Equatable, Sendable {
    /// The identifier of the bullet.
    public var id: Int
    /// The text of the bullet.
    public var text: String
    /// The code point the bullet uses, when it has one.
    public var codePoint: Int?
    /// The font of the bullet.
    public var fontName: String
    /// Whether the lines after the first start where the text after the
    /// bullet starts.
    public var autoIndent: Bool = false
    /// The distance from the bullet to the text: a percentage of the size
    /// of the text, or HWP units.
    public var textOffset: Int = 50
    /// Whether the distance is a percentage of the size of the text.
    public var textOffsetIsPercent: Bool = true

    public init(id: Int, text: String = "", codePoint: Int? = nil, fontName: String = "") {
        self.id = id
        self.text = text
        self.codePoint = codePoint
        self.fontName = fontName
    }
}

/// A numbering definition the document has.
public struct Numbering: Equatable, Sendable {
    /// The identifier of the numbering.
    public var id: Int
    /// The levels of the numbering.
    public var levels: [NumberingLevel]

    public init(id: Int, levels: [NumberingLevel] = []) {
        self.id = id
        self.levels = levels
    }
}

/// One level of a numbering definition.
public struct NumberingLevel: Equatable, Sendable {
    /// The text of the level, with its placeholders.
    public var text: String
    /// The indent of the level.
    public var indent: Int
    /// The space between the number and the text.
    public var margin: Int

    public init(text: String = "", indent: Int = 0, margin: Int = 0) {
        self.text = text
        self.indent = indent
        self.margin = margin
    }
}

/// A style the document defines.
public struct Style: Equatable, Sendable {
    /// The identifier of the style.
    public var id: Int
    /// The name of the style.
    public var name: String
    /// The kind of the style.
    public var kind: String
    /// The character properties the style refers to.
    public var charPropsID: Int?
    /// The paragraph properties the style refers to.
    public var paraPropsID: Int?
    /// The style this one is based on.
    public var basedOn: Int?
    /// The style this one is linked with.
    public var linkedWith: Int?

    public init(
        id: Int,
        name: String,
        kind: String = "PARAGRAPH",
        charPropsID: Int? = nil,
        paraPropsID: Int? = nil,
        basedOn: Int? = nil,
        linkedWith: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.charPropsID = charPropsID
        self.paraPropsID = paraPropsID
        self.basedOn = basedOn
        self.linkedWith = linkedWith
    }
}

/// A binary item the package holds, such as an image.
public struct BinaryItem: Equatable, Sendable {
    /// The identifier of the item.
    public var id: String
    /// The path of the part inside the package.
    public var path: String
    /// The media type of the item.
    public var mediaType: String
    /// The bytes of the item.
    public var data: Data

    public init(id: String, path: String, mediaType: String = "", data: Data = Data()) {
        self.id = id
        self.path = path
        self.mediaType = mediaType
        self.data = data
    }
}
