// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CoreGraphics
import CoreText
import Foundation
import HwpxKit
import ImageIO

/// The canvas over Core Graphics, for a PDF page. Section 4, platform seams,
/// and section 9.
///
/// The canvas and `CoreTextShaper` are a matched pair: the canvas draws the
/// Core Text line a shaped line carries, and draws it as text, never as
/// outlines, so the PDF stays searchable and selectable.
///
/// The canvas owns the PDF context, because the context is the piece of
/// Core Graphics the layer asks the Mac for. The renderer drives the canvas
/// and never touches the context itself.
struct CoreGraphicsPdfCanvas: Canvas, PdfDocument {
    /// The context the canvas draws into.
    private let context: CGContext

    init(context: CGContext) {
        self.context = context
    }

    /// A PDF canvas that writes to a place on disk.
    ///
    /// The info dictionary carries the title and the creator of the document.
    /// The context writes its own creation date and its own identifier, so
    /// two runs of the same document give two files whose bytes differ and
    /// whose pages do not.
    ///
    /// - Parameters:
    ///   - url: the file the PDF is written to.
    ///   - box: the media box of the pages.
    ///   - info: the info dictionary of the PDF.
    /// - Returns: the canvas, or nothing when the place cannot be opened.
    static func file(at url: URL, box: CGRect, info: [String: Any]) -> CoreGraphicsPdfCanvas? {
        var mediaBox = box
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, info as CFDictionary) else {
            return nil
        }
        return CoreGraphicsPdfCanvas(context: context)
    }

    /// A PDF canvas that writes to a buffer.
    ///
    /// - Parameters:
    ///   - data: the buffer the PDF is written to.
    ///   - box: the media box of the pages.
    ///   - info: the info dictionary of the PDF.
    /// - Returns: the canvas, or nothing when the buffer cannot take one.
    static func file(data: NSMutableData, box: CGRect, info: [String: Any]) -> CoreGraphicsPdfCanvas? {
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        var mediaBox = box
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info as CFDictionary) else {
            return nil
        }
        return CoreGraphicsPdfCanvas(context: context)
    }

    /// Closes the PDF.
    func close() {
        context.closePDF()
    }

    /// Starts a page of the given size.
    func beginPage(size: LayoutSize) {
        var box = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        context.beginPDFPage([kCGPDFContextMediaBox: box] as CFDictionary)
        box = CGRect(x: 0, y: 0, width: size.width, height: size.height)
    }

    /// Ends the page that is being drawn.
    func endPage() {
        context.endPDFPage()
    }

    /// Fills a rectangle with a colour.
    func fill(_ rect: LayoutRect, color: LayoutColor) {
        context.saveGState()
        context.setFillColor(cgColor(color))
        context.fill(CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
        context.restoreGState()
    }

    /// Draws a line from one point to another.
    func stroke(
        from: LayoutPoint,
        to: LayoutPoint,
        width: Double,
        style: LineStyle,
        color: LayoutColor
    ) {
        guard style != .none else { return }
        context.saveGState()
        context.setStrokeColor(cgColor(color))
        context.setLineWidth(CGFloat(width))
        switch style {
        case .none:
            break
        case .solid:
            context.setLineDash(phase: 0, lengths: [])
        case .dashed:
            context.setLineDash(phase: 0, lengths: [CGFloat(width * 3), CGFloat(width * 2)])
        case .dotted:
            context.setLineDash(phase: 0, lengths: [CGFloat(width), CGFloat(width * 2)])
        case .dashDot:
            context.setLineDash(phase: 0, lengths: [CGFloat(width * 3), CGFloat(width * 2), CGFloat(width), CGFloat(width * 2)])
        case .double:
            context.setLineDash(phase: 0, lengths: [])
        }
        context.move(to: CGPoint(x: from.x, y: from.y))
        context.addLine(to: CGPoint(x: to.x, y: to.y))
        context.strokePath()
        context.restoreGState()
    }

    /// Draws an image in a rectangle.
    ///
    /// The bytes are of an image the document carries. The canvas of the
    /// platform decodes them; the bytes never leave the Mac.
    func draw(image: ImageData, in rect: LayoutRect) {
        guard let cgImage = Self.image(of: image.bytes) else { return }
        context.saveGState()
        context.draw(
            cgImage,
            in: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
        )
        context.restoreGState()
    }

    /// Draws an image in a rectangle, with a crop.
    ///
    /// The crop names the part of the image the picture shows. The part is
    /// cut out of the image and the part is drawn in the rectangle, so the
    /// picture shows what the document asked for.
    func draw(image: ImageData, in rect: LayoutRect, crop: Crop) {
        guard let cgImage = Self.image(of: image.bytes) else { return }
        let pixels = CGRect(
            x: crop.x * CGFloat(cgImage.width),
            y: crop.y * CGFloat(cgImage.height),
            width: crop.width * CGFloat(cgImage.width),
            height: crop.height * CGFloat(cgImage.height)
        ).integral
        guard pixels.width > 0, pixels.height > 0,
              let part = cgImage.cropping(to: pixels) else { return }
        context.saveGState()
        context.draw(
            part,
            in: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
        )
        context.restoreGState()
    }

    /// The image of the bytes, or nothing when the bytes are not an image.
    ///
    /// The size of the image is read from its header before it is
    /// decoded, so an image over the limit is never decoded. Section 6.1:
    /// an image over the limit is a document that asks for too much.
    private static func image(of bytes: Data) -> CGImage? {
        guard ImageDimensionLimit.isWithinLimit(bytes) else { return nil }
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Draws a shaped line with its baseline at a point.
    ///
    /// The line is drawn part by part: every part is a run of the text with
    /// its own font, and the part is drawn at the place the part starts at.
    /// The part is drawn through a text matrix that scales it horizontally
    /// by the character width of its run, so a line of a condensed or
    /// widened character width looks the way the document asked for, and
    /// the advances the layout measured match what the page shows.
    ///
    /// - Parameters:
    ///   - line: the shaped line to draw.
    ///   - baselineOrigin: the point the baseline of the line starts at.
    func draw(line: ShapedLine, baselineOrigin: LayoutPoint) {
        guard let payload = line.platformPayload,
              let coreTextLine = payload.value(as: CoreTextLine.self) else { return }
        for part in coreTextLine.parts {
            context.saveGState()
            context.textMatrix = CGAffineTransform(
                scaleX: CGFloat(part.ratio),
                y: 1.0
            )
            context.textPosition = CGPoint(
                x: CGFloat(baselineOrigin.x + part.offset),
                y: CGFloat(baselineOrigin.y)
            )
            CTLineDraw(part.line, context)
            context.restoreGState()
        }
    }

    /// Draws what the body draws, clipped to a rectangle.
    func clip(to rect: LayoutRect, _ body: () -> Void) {
        context.saveGState()
        context.clip(to: CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
        body()
        context.restoreGState()
    }

    /// The colour of the canvas, in the form Core Graphics takes.
    private func cgColor(_ color: LayoutColor) -> CGColor {
        CGColor(
            colorSpace: CGColorSpaceCreateDeviceRGB(),
            components: [
                CGFloat(color.red),
                CGFloat(color.green),
                CGFloat(color.blue),
                CGFloat(color.alpha),
            ]
        ) ?? CGColor(gray: 0, alpha: CGFloat(color.alpha))
    }
}
