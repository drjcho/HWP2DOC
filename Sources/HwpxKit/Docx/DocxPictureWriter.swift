// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The picture writer of the DOCX writer. Section 7.
///
/// A picture becomes a `w:drawing` with an inline `wp:inline` and a
/// `pic:pic`. A floating picture is written inline as well, because Word
/// needs an anchor the format does not give, and the loss entry of the
/// report says so.
public enum DocxPictureWriter {
    /// Writes a picture.
    ///
    /// - Parameters:
    ///   - writer: the writer of the body.
    ///   - picture: the picture to write.
    ///   - document: the document the picture belongs to.
    ///   - context: the state of the writer, where the losses of the
    ///     conversion are recorded.
    public static func write(
        _ writer: inout XmlWriter,
        _ picture: Picture,
        document: Document,
        context: DocxContext
    ) {
        // The float of the picture is a property of the picture itself, so
        // the warning is written before anything else. The specification asks for
        // a warning: the picture keeps its place in the text, so nothing is
        // lost, but the float is gone.
        if picture.frame != nil {
            context.warnings.append("picture \(picture.binaryID) floats on the page and is written inline")
        }
        guard let item = document.binaries[picture.binaryID] else {
            // The document names a picture the package does not hold. The
            // picture becomes a placeholder, so the reader and the writer
            // count the same number of pictures.
            context.losses.append("picture \(picture.binaryID) has no bytes in the package")
            writePlaceholder(&writer, picture, document: document, context: context)
            return
        }
        let transcoder = ImageIOTranscoder()
        guard let image = transcoder.transcode(item.data) else {
            context.losses.append("picture \(picture.binaryID) cannot be decoded and becomes a placeholder")
            writePlaceholder(&writer, picture, document: document, context: context)
            return
        }
        // The relationship of the image is registered with the image, so
        // the identifier of the relationship is known here.
        let image2 = context.addImage(data: image.data, extension: image.pathExtension)
        let relationshipID = image2.relationshipID
        let width = DocxUnits.emu(fromHwp: picture.width.hwpUnits)
        let height = DocxUnits.emu(fromHwp: picture.height.hwpUnits)
        let name = "Picture \(context.pictures + 1)"
        context.pictures += 1
        writer.begin("w:r")
        writer.begin("w:drawing")
        writer.begin("wp:inline", [("distT", "0"), ("distB", "0"), ("distL", "0"), ("distR", "0")])
        writer.begin("wp:extent", [("cx", String(width)), ("cy", String(height))])
        writer.end()
        writer.element("wp:effectExtent", "", [("l", "0"), ("t", "0"), ("r", "0"), ("b", "0")])
        writer.element("wp:docPr", "", [("id", String(context.pictures)), ("name", name)])
        writer.begin("wp:cNvGraphicFramePr")
        writer.begin("a:graphicFrameLocks", [("noChangeAspect", "1")])
        writer.end()
        writer.end()
        writer.begin("a:graphic")
        writer.begin("a:graphicData", [("uri", DocxNamespaces.picture)])
        writer.begin("pic:pic")
        writer.begin("pic:nvPicPr")
        writer.element("pic:cNvPr", "", [("id", "0"), ("name", name)])
        writer.begin("pic:cNvPicPr")
        writer.element("a:picLocks", "", [("noChangeAspect", "1"), ("noChangeArrowheads", "1")])
        writer.end()
        writer.end()
        writer.begin("pic:blipFill")
        writer.element("a:blip", "", [("r:embed", relationshipID)])
        if let rect = sourceRect(picture) {
            writer.writeRaw(rect)
        }
        writer.begin("a:stretch")
        writer.element("a:fillRect", "")
        writer.end()
        writer.end()
        writer.begin("pic:spPr")
        writer.begin("a:xfrm")
        writer.element("a:off", "", [("x", "0"), ("y", "0")])
        writer.element("a:ext", "", [("cx", String(width)), ("cy", String(height))])
        writer.end()
        writer.begin("a:prstGeom", [("prst", "rect")])
        writer.element("a:avLst", "")
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
    }

    /// The part of the image a cropped picture shows, as the source
    /// rectangle of DrawingML: the share cut from each edge, in
    /// thousandths of a percent.
    static func sourceRect(_ picture: Picture) -> String? {
        guard let crop = picture.crop else { return nil }
        let width = Double(picture.width.hwpUnits)
        let height = Double(picture.height.hwpUnits)
        guard width > 0, height > 0 else { return nil }
        func share(_ cut: Unit, _ size: Double) -> Int { Int((Double(cut.hwpUnits) / size * 100_000).rounded()) }
        let l = share(crop.left, width), t = share(crop.top, height)
        let r = share(crop.right, width), b = share(crop.bottom, height)
        guard l != 0 || t != 0 || r != 0 || b != 0 else { return nil }
        return "<a:srcRect l=\"\(l)\" t=\"\(t)\" r=\"\(r)\" b=\"\(b)\"/>"
    }

    /// Writes the placeholder of a picture that cannot be decoded.
    ///
    /// The placeholder is a run with the text of the picture, so the reader
    /// and the writer count the same number of pictures. The loss entry of
    /// the context says the image itself is gone.
    private static func writePlaceholder(
        _ writer: inout XmlWriter,
        _ picture: Picture,
        document: Document,
        context: DocxContext
    ) {
        context.pictures += 1
        writer.begin("w:r")
        writer.element("w:t", "[picture]")
        writer.end()
    }

    // MARK: - Fixed layout

    /// Writes a picture placed at a point, outside the flow of the text.
    ///
    /// The point is in HWPUNIT from the left of `horizontal` and the top of
    /// `vertical`, which are `page`, `column` or `paragraph`. The picture
    /// does not move the text, because the editor's layout already left the
    /// room for it.
    public static func writePlaced(
        _ writer: inout XmlWriter,
        _ picture: Picture,
        document: Document,
        context: DocxContext,
        x: Int,
        y: Int,
        horizontal: String,
        vertical: String
    ) {
        guard let item = document.binaries[picture.binaryID],
              let image = ImageIOTranscoder().transcode(item.data) else {
            context.losses.append("picture \(picture.binaryID) cannot be decoded and becomes a placeholder")
            writePlaceholder(&writer, picture, document: document, context: context)
            return
        }
        let relationshipID = context.addImage(data: image.data, extension: image.pathExtension).relationshipID
        let width = DocxUnits.emu(fromHwp: picture.width.hwpUnits)
        let height = DocxUnits.emu(fromHwp: picture.height.hwpUnits)
        context.pictures += 1
        let name = "Picture \(context.pictures)"
        writer.begin("w:r")
        writer.begin("w:drawing")
        writeAnchorStart(&writer, x: x, y: y, horizontal: horizontal, vertical: vertical, width: width, height: height, id: context.pictures, name: name)
        writer.begin("a:graphic")
        writer.begin("a:graphicData", [("uri", DocxNamespaces.picture)])
        writer.begin("pic:pic")
        writer.begin("pic:nvPicPr")
        writer.element("pic:cNvPr", "", [("id", "0"), ("name", name)])
        writer.begin("pic:cNvPicPr")
        writer.element("a:picLocks", "", [("noChangeAspect", "1"), ("noChangeArrowheads", "1")])
        writer.end()
        writer.end()
        writer.begin("pic:blipFill")
        writer.element("a:blip", "", [("r:embed", relationshipID)])
        if let rect = sourceRect(picture) {
            writer.writeRaw(rect)
        }
        writer.begin("a:stretch")
        writer.element("a:fillRect", "")
        writer.end()
        writer.end()
        writer.begin("pic:spPr")
        writer.begin("a:xfrm")
        writer.element("a:off", "", [("x", "0"), ("y", "0")])
        writer.element("a:ext", "", [("cx", String(width)), ("cy", String(height))])
        writer.end()
        writer.begin("a:prstGeom", [("prst", "rect")])
        writer.element("a:avLst", "")
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
    }

    /// Writes the caption of a placed picture as a text box under it, so
    /// the caption stays with the picture and does not move the text.
    public static func writeCaptionBox(
        _ writer: inout XmlWriter,
        _ paragraphs: [Paragraph],
        document: Document,
        context: DocxContext,
        x: Int,
        y: Int,
        width: Int,
        horizontal: String,
        vertical: String
    ) {
        let heightHwp = paragraphs.reduce(0) { total, paragraph in
            total + paragraph.lineSegments.reduce(0) { $0 + $1.vertSize + $1.spacing }
        }
        let widthEmu = DocxUnits.emu(fromHwp: width)
        let heightEmu = DocxUnits.emu(fromHwp: max(100, heightHwp))
        let id = 5000 + context.pictures + context.paragraphs
        writer.begin("w:r")
        writer.begin("w:drawing")
        writeAnchorStart(&writer, x: x, y: y, horizontal: horizontal, vertical: vertical, width: widthEmu, height: heightEmu, id: id, name: "Caption \(id)")
        writer.begin("a:graphic")
        writer.begin("a:graphicData", [("uri", DocxNamespaces.wordprocessingShape)])
        writer.begin("wps:wsp")
        writer.element("wps:cNvSpPr", "", [("txBox", "1")])
        writer.begin("wps:spPr")
        writer.begin("a:xfrm")
        writer.element("a:off", "", [("x", "0"), ("y", "0")])
        writer.element("a:ext", "", [("cx", String(widthEmu)), ("cy", String(heightEmu))])
        writer.end()
        writer.begin("a:prstGeom", [("prst", "rect")])
        writer.element("a:avLst", "")
        writer.end()
        writer.element("a:noFill", "")
        writer.begin("a:ln")
        writer.element("a:noFill", "")
        writer.end()
        writer.end()
        writer.begin("wps:txbx")
        writer.begin("w:txbxContent")
        let layout = context.layout
        layout.enter(pageTop: nil, pageLeft: 0, width: width)
        DocxBodyWriter(document: document, context: context).writeParagraphs(&writer, paragraphs.map { paragraph in
            var copy = paragraph
            copy.isCaption = false
            return copy
        })
        layout.leave()
        writer.end()
        writer.end()
        writer.element("wps:bodyPr", "", [("wrap", "square"), ("lIns", "0"), ("tIns", "0"), ("rIns", "0"), ("bIns", "0"), ("anchor", "t")])
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
        writer.end()
    }

    /// The start of an anchored drawing, up to its graphic.
    private static func writeAnchorStart(
        _ writer: inout XmlWriter,
        x: Int,
        y: Int,
        horizontal: String,
        vertical: String,
        width: Int,
        height: Int,
        id: Int,
        name: String
    ) {
        writer.begin("wp:anchor", [
            ("distT", "0"), ("distB", "0"), ("distL", "0"), ("distR", "0"),
            ("simplePos", "0"), ("relativeHeight", String(251_658_240 + id)), ("behindDoc", "0"),
            ("locked", "0"), ("layoutInCell", "1"), ("allowOverlap", "1"),
        ])
        writer.element("wp:simplePos", "", [("x", "0"), ("y", "0")])
        writer.begin("wp:positionH", [("relativeFrom", horizontal)])
        writer.element("wp:posOffset", String(DocxUnits.emu(fromHwp: x)))
        writer.end()
        writer.begin("wp:positionV", [("relativeFrom", vertical)])
        writer.element("wp:posOffset", String(DocxUnits.emu(fromHwp: y)))
        writer.end()
        writer.element("wp:extent", "", [("cx", String(width)), ("cy", String(height))])
        writer.element("wp:effectExtent", "", [("l", "0"), ("t", "0"), ("r", "0"), ("b", "0")])
        writer.element("wp:wrapNone", "")
        writer.element("wp:docPr", "", [("id", String(id)), ("name", name)])
        writer.element("wp:cNvGraphicFramePr", "")
    }
}
