// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One item in the flow of a section. Section 6.3.
public enum Block: Equatable, Sendable {
    /// A paragraph of text.
    case paragraph(Paragraph)
    /// A table.
    case table(Table)
    /// A picture that floats on the page.
    case picture(Picture)
    /// A paragraph that only separates two blocks.
    case separator
}

/// A paragraph of text and the items inside it.
public struct Paragraph: Equatable, Sendable {
    /// The paragraph level formatting.
    public var properties: ParagraphProperties
    /// The items inside the paragraph.
    public var inlines: [Inline]
    /// The cached lines the document came with.
    public var lineSegments: [LineSegment]
    /// Where each line of the cached layout starts in the visible text of
    /// the paragraph, in UTF 16 code units, one entry per line segment.
    ///
    /// The visible text is what the writer writes: the text of the runs,
    /// the links and the fields, one unit for a tab and one for a line
    /// break. An empty list means the reader could not tell.
    public var lineStarts: [Int] = []
    /// Whether the paragraph is the caption of a picture or a table that
    /// the reader placed next to the paragraph of the object.
    public var isCaption = false

    public init(
        properties: ParagraphProperties = ParagraphProperties(),
        inlines: [Inline] = [],
        lineSegments: [LineSegment] = []
    ) {
        self.properties = properties
        self.inlines = inlines
        self.lineSegments = lineSegments
    }

    /// The plain text of the paragraph, with the control characters removed.
    public var plainText: String {
        inlines.compactMap { inline in
            switch inline {
            case .text(let run):
                return run.text
            case .tab:
                return "\t"
            case .lineBreak:
                return "\n"
            case .hyperlink(let link):
                return link.text
            case .field(let field):
                return field.text
            case .bullet(let bullet):
                return bullet.text
            case .unsupported(let object):
                return object.text
            case .footnote, .endnote, .memo, .picture, .table, .group:
                return nil
            }
        }.joined()
    }
}

/// Where a floating object sits, as the document placed it.
///
/// HWP places a table or a picture that is not a character of the text by
/// a reference (the paper, the page, the column or the paragraph), an
/// alignment and an offset from the reference. The fixed layout writer of
/// the DOCX puts the object at the same place.
public struct Placement: Equatable, Sendable {
    /// Whether the object is a character of the text.
    public var isInline: Bool = true
    /// What the vertical offset counts from: PAPER, PAGE or PARA.
    public var verticalReference: String = "PARA"
    /// What the horizontal offset counts from: PAPER, PAGE, COLUMN or PARA.
    public var horizontalReference: String = "COLUMN"
    /// The vertical alignment: TOP, CENTER, BOTTOM, INSIDE or OUTSIDE.
    public var verticalAlign: String = "TOP"
    /// The horizontal alignment: LEFT, CENTER, RIGHT, INSIDE or OUTSIDE.
    public var horizontalAlign: String = "LEFT"
    /// The vertical offset, in HWPUNIT.
    public var verticalOffset: Int = 0
    /// The horizontal offset, in HWPUNIT.
    public var horizontalOffset: Int = 0
    /// How the text flows around the object: SQUARE, TOP_AND_BOTTOM,
    /// BEHIND_TEXT or IN_FRONT_OF_TEXT.
    public var wrap: String = "TOP_AND_BOTTOM"
    /// The room around the object, in HWPUNIT.
    public var outerMargin = Insets()
    /// The gap between the object and its caption, in HWPUNIT.
    public var captionGap: Int = 0
    /// The width of the box of the caption, in HWPUNIT. Zero is the width
    /// of the object.
    public var captionWidth: Int = 0
    /// Whether the caption sits above the object.
    public var captionAbove: Bool = false

    public init() {}
}

/// A picture in the document.
public struct Picture: Equatable, Sendable {
    /// The identifier of the binary item that holds the image bytes.
    public var binaryID: String
    /// The width of the picture.
    public var width: Unit
    /// The height of the picture.
    public var height: Unit
    /// The part of the image the picture shows.
    ///
    /// The crop is the `imgClip` of the picture. A picture with no crop
    /// shows the whole image.
    public var crop: PictureCrop?
    /// The frame the picture sits in, when it floats.
    public var frame: Frame?
    /// Whether the picture is anchored to a paragraph rather than a character.
    public var isAnchored: Bool
    /// The wrap mode of a floating picture.
    public var wrapMode: String
    /// The offsets of a floating picture.
    public var offsets: Insets
    /// Where a floating picture sits across the page: LEFT, CENTER or RIGHT.
    public var horizontalAlign: String = "LEFT"
    /// Where the document placed the picture, when it is not a character
    /// of the text.
    public var placement = Placement()

    public init(
        binaryID: String,
        width: Unit,
        height: Unit,
        crop: PictureCrop? = nil,
        frame: Frame? = nil,
        isAnchored: Bool = false,
        wrapMode: String = "SQUARE",
        offsets: Insets = Insets()
    ) {
        self.binaryID = binaryID
        self.width = width
        self.height = height
        self.crop = crop
        self.frame = frame
        self.isAnchored = isAnchored
        self.wrapMode = wrapMode
        self.offsets = offsets
    }
}

/// The part of an image a picture shows.
///
/// The four edges are the distances from the edge of the image to the edge
/// of the part, in HWP units. A crop that covers the whole image is no crop
/// at all.
public struct PictureCrop: Equatable, Sendable {
    /// The distance from the left edge of the image.
    public var left: Unit
    /// The distance from the top edge of the image.
    public var top: Unit
    /// The distance from the right edge of the image.
    public var right: Unit
    /// The distance from the bottom edge of the image.
    public var bottom: Unit

    public init(left: Unit, top: Unit, right: Unit, bottom: Unit) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    /// Whether the crop covers the whole image.
    ///
    /// A crop with an edge of zero on every side shows the whole image, so
    /// it is the same as no crop.
    public var isEmpty: Bool {
        left.hwpUnits == 0
            && top.hwpUnits == 0
            && right.hwpUnits == 0
            && bottom.hwpUnits == 0
    }
}

/// The four margins of a box.
public struct Insets: Equatable, Sendable {
    /// The left inset.
    public var left: Unit
    /// The right inset.
    public var right: Unit
    /// The top inset.
    public var top: Unit
    /// The bottom inset.
    public var bottom: Unit

    public init(left: Unit = .hwp(0), right: Unit = .hwp(0), top: Unit = .hwp(0), bottom: Unit = .hwp(0)) {
        self.left = left
        self.right = right
        self.top = top
        self.bottom = bottom
    }

    /// Sets one side of the inset.
    ///
    /// The side is named the way the file names it: `left`, `right`, `top`
    /// or `bottom`. A name the reader does not know leaves the inset as it
    /// was.
    public mutating func set(side: String, value: Unit) {
        switch side {
        case "left", "lef": self.left = value
        case "right": self.right = value
        case "top": self.top = value
        case "bottom": self.bottom = value
        default: break
        }
    }
}

extension Paragraph {
    /// The length of the visible text of inlines, in UTF 16 code units.
    ///
    /// The visible text is the text of the runs, the links and the fields,
    /// with one unit for a tab and one for a line break. The readers count
    /// the line starts of the cached layout in this text, and the writer
    /// finds them in it again.
    public static func visibleLength(of inlines: [Inline]) -> Int {
        var length = 0
        for inline in inlines {
            length += visibleLength(of: inline)
        }
        return length
    }

    /// The length of the visible text of one inline.
    public static func visibleLength(of inline: Inline) -> Int {
        switch inline {
        case .text(let run): return run.text.utf16.count
        case .tab, .lineBreak: return 1
        case .hyperlink(let link): return link.text.utf16.count
        case .field(let field): return field.text.utf16.count
        case .group(let items): return visibleLength(of: items)
        default: return 0
        }
    }
}
