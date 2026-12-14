// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The drawing seam. Section 4, platform seams, and section 9.
///
/// The canvas draws text, rectangles and lines. It knows nothing about
/// paragraphs, pages or documents: the layout engine decides what is drawn
/// where, and the canvas draws it.
///
/// A canvas draws the payload of a shaped line that it understands. The
/// payload is opaque outside the pair of the shaper and the canvas that
/// matches it, so a canvas given a payload of another pair draws nothing
/// rather than guessing at it.
protocol Canvas {
    /// Starts a page of the given size.
    func beginPage(size: LayoutSize)

    /// Ends the page that is being drawn.
    func endPage()

    /// Fills a rectangle with a colour.
    func fill(_ rect: LayoutRect, color: LayoutColor)

    /// Draws a line from one point to another.
    func stroke(
        from: LayoutPoint,
        to: LayoutPoint,
        width: Double,
        style: LineStyle,
        color: LayoutColor
    )

    /// Draws an image in a rectangle.
    func draw(image: ImageData, in rect: LayoutRect)

    /// Draws an image in a rectangle, with a crop.
    ///
    /// The crop is the part of the image the picture shows, as a fraction of
    /// the size of the image. A picture without a crop is drawn whole.
    func draw(image: ImageData, in rect: LayoutRect, crop: Crop)

    /// Draws a shaped line with its baseline at a point.
    ///
    /// The glyphs are drawn as text and never as outlines, so the PDF stays
    /// searchable and selectable.
    func draw(line: ShapedLine, baselineOrigin: LayoutPoint)

    /// Draws what the body draws, clipped to a rectangle.
    func clip(to rect: LayoutRect, _ body: () -> Void)
}

/// The PDF seam. Section 4, platform seams, and section 9.
///
/// The PDF file is a document of pages, and the context that holds it is
/// the piece of Core Graphics the layer asks the Mac for. The renderer
/// drives the seam and never touches the context itself.
protocol PdfDocument {
    /// Starts a page of the given size.
    func beginPage(size: LayoutSize)

    /// Ends the page that is being drawn.
    func endPage()

    /// Closes the PDF.
    func close()
}

/// The style of a line.
enum LineStyle: Equatable, Sendable {
    /// A line of no line at all, only the fill.
    case none
    /// A solid line.
    case solid
    /// A dashed line.
    case dashed
    /// A dotted line.
    case dotted
    /// A line of dashes and dots.
    case dashDot
    /// A double line.
    case double
}

/// A colour of the document, as 0xRRGGBB with an alpha.
struct LayoutColor: Equatable, Sendable {
    /// The red part.
    public var red: Double
    /// The green part.
    public var green: Double
    /// The blue part.
    public var blue: Double
    /// The opacity, from zero to one.
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// The colour of a value of the model, as 0xRRGGBB.
    public init(rgb: Int) {
        self.red = Double((rgb >> 16) & 0xFF) / 255.0
        self.green = Double((rgb >> 8) & 0xFF) / 255.0
        self.blue = Double(rgb & 0xFF) / 255.0
        self.alpha = 1
    }

    /// The colour of a value of the model, with an alpha.
    public init(rgb: Int, alpha: Double) {
        self.init(rgb: rgb)
        self.alpha = alpha
    }

    /// Black, the colour of the text when the document names none.
    public static let black = LayoutColor(rgb: 0x000000)
}

/// A point in the coordinate space of a canvas.
struct LayoutPoint: Equatable, Sendable {
    /// The horizontal position.
    public var x: Double
    /// The vertical position.
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// A rectangle in the coordinate space of a canvas.
struct LayoutRect: Equatable, Sendable {
    /// The left edge.
    public var x: Double
    /// The bottom edge.
    public var y: Double
    /// The width.
    public var width: Double
    /// The height.
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The right edge.
    public var maxX: Double { x + width }

    /// The top edge.
    public var maxY: Double { y + height }
}

/// A size in the coordinate space of a canvas.
struct LayoutSize: Equatable, Sendable {
    /// The width.
    public var width: Double
    /// The height.
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

/// The bytes of an image that a canvas draws.
///
/// The canvas does not read the bytes: the type carries them, and the
/// canvas of the platform decodes them. The bytes of a document never leave
/// the Mac.
struct ImageData: Equatable, Sendable {
    /// The bytes of the image.
    public var bytes: Data
    /// The width of the image, in points.
    public var width: Double
    /// The height of the image, in points.
    public var height: Double

    public init(bytes: Data, width: Double, height: Double) {
        self.bytes = bytes
        self.width = width
        self.height = height
    }
}
