// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The document body writer of the DOCX writer. Section 7.
///
/// The writer turns the neutral model into the body of the document. HWPX
/// nests a table inside a paragraph, WordprocessingML does not, so a
/// paragraph that holds a table is split: the content before the table, the
/// table, then the content after it.
public struct DocxBodyWriter {
    private let document: Document
    private let context: DocxContext

    public init(document: Document, context: DocxContext) {
        self.document = document
        self.context = context
    }

    /// The body of the document, as XML.
    public func write() -> String {
        var writer = XmlWriter()
        writer.begin("w:body")
        for (index, section) in document.sections.enumerated() {
            writeSection(&writer, section, index: index)
        }
        writer.end()
        // The picture of a document uses the drawing namespaces, so the root
        // names all of them. A prefix the root does not name makes the part
        // not well formed.
        return writer.wrapRoot("w:document", [
            ("w", DocxNamespaces.word),
            ("r", DocxNamespaces.officeDocumentRelationships),
            ("wp", DocxNamespaces.drawing),
            ("a", DocxNamespaces.drawingMain),
            ("pic", DocxNamespaces.picture),
            ("wps", DocxNamespaces.wordprocessingShape),
        ])
    }

    /// One section of the document.
    ///
    /// A section that is not the last one ends with a section break, which
    /// Word writes as a `w:sectPr` inside the properties of the last
    /// paragraph of the section. The last section ends with a `w:sectPr`
    /// that is the last child of the body.
    private func writeSection(_ writer: inout XmlWriter, _ section: Section, index: Int) {
        let isLast = index == document.sections.count - 1
        // The last paragraph of the section carries the section break, so
        // the writer finds it before it writes the blocks.
        let lastParagraph = Self.lastParagraphIndex(of: section.blocks)
        var pending: [Inline] = []
        var blockIndex = 0
        context.layout.startSection(Self.geometry(of: section))
        var skip = 0
        for block in section.blocks {
            if skip > 0 {
                // A caption the paragraph before took into its text box.
                skip -= 1
                blockIndex += 1
                continue
            }
            switch block {
            case .paragraph(let paragraph):
                let isLastParagraph = blockIndex == lastParagraph
                if pending.isEmpty, Self.isLaidOut(paragraph) {
                    var following: [Paragraph] = []
                    var next = blockIndex + 1
                    while next < section.blocks.count, case .paragraph(let candidate) = section.blocks[next], candidate.isCaption {
                        following.append(candidate)
                        next += 1
                    }
                    skip = writeLaidOut(
                        &writer,
                        paragraph,
                        following: following,
                        isLastCaption: following.isEmpty,
                        sectionBreak: isLastParagraph && !isLast ? sectionProperties(section, index: index) : nil
                    )
                    blockIndex += 1
                    continue
                }
                pending.append(contentsOf: paragraph.inlines)
                writeParagraph(
                    &writer,
                    inlines: pending,
                    paragraphProperties: document.writtenParaProps(of: paragraph),
                    styleID: paragraph.properties.styleID,
                    sectionBreak: isLastParagraph && !isLast ? sectionProperties(section, index: index) : nil
                )
                pending = []
            case .table(let table):
                if !pending.isEmpty {
                    writeParagraph(&writer, inlines: pending, paragraphProperties: nil, styleID: nil)
                    pending = []
                }
                DocxTableWriter.write(&writer, table, document: document, context: context)
            case .picture(let picture):
                DocxPictureWriter.write(&writer, picture, document: document, context: context)
            case .separator:
                writeParagraph(&writer, inlines: [], paragraphProperties: nil, styleID: nil)
            }
            blockIndex += 1
        }
        if !pending.isEmpty {
            writeParagraph(&writer, inlines: pending, paragraphProperties: nil, styleID: nil)
        }
        if isLast {
            writeSectionProperties(&writer, section, index: index)
        } else if lastParagraph == nil {
            // The section has no paragraph of its own, so the break needs
            // one, because a section always ends with a paragraph.
            writeSectionBreak(&writer, section, index: index)
        }
    }

    /// The index of the last paragraph of the blocks of a section.
    private static func lastParagraphIndex(of blocks: [Block]) -> Int? {
        var index: Int?
        for (position, block) in blocks.enumerated() {
            if case .paragraph = block {
                index = position
            }
        }
        return index
    }

    /// The section break of a section that has no paragraph of its own.
    private func writeSectionBreak(_ writer: inout XmlWriter, _ section: Section, index: Int) {
        var paragraph = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
        paragraph.add("w:sectPr", sectionProperties(section, index: index))
        writer.begin("w:p")
        writer.writeRaw(paragraph.xml)
        writer.end()
    }

    /// The section properties of the last section.
    private func writeSectionProperties(_ writer: inout XmlWriter, _ section: Section, index: Int) {
        writer.writeRaw(sectionProperties(section, index: index))
    }

    /// The section properties of a section, as XML.
    private func sectionProperties(_ section: Section, index: Int) -> String {
        var properties = DocxProperties(name: "w:sectPr", order: DocxSchema.sectionProperties)
        let page = section.page
        let width = DocxUnits.twips(fromHwp: page.width.hwpUnits)
        let height = DocxUnits.twips(fromHwp: page.height.hwpUnits)
        let orient = page.orientation == .landscape ? " w:orient=\"landscape\"" : ""
        properties.add("w:pgSz", "<w:pgSz w:w=\"\(width)\" w:h=\"\(height)\"\(orient)/>")
        let margins = Self.margins(of: section, document: document)
        // The page number the editor draws in the bottom margin becomes a
        // footer of its own, at the height the editor draws the number.
        var footerDistance = margins.footer
        var pageNumberFooter: String?
        if section.footers.isEmpty,
           let position = page.pageNumberPosition, position.hasPrefix("BOTTOM") {
            let size = 1000
            let font = context.fontName("함초롬돋움", weight: .regular) ?? "Noto Sans KR"
            let box = DocxFontMetrics.boxRatio(font)
            let line = Int(box * Double(size))
            footerDistance = max(0, page.marginBottom.hwpUnits / 2 + size * 13 / 10 - line)
            pageNumberFooter = Self.pageNumberFooter(
                position: position, side: page.pageNumberSideCharacter, font: font, size: size, line: line
            )
        }
        properties.add(
            "w:pgMar",
            "<w:pgMar w:top=\"\(DocxUnits.twips(fromHwp: margins.top))\""
                + " w:right=\"\(DocxUnits.twips(fromHwp: page.marginRight.hwpUnits))\""
                + " w:bottom=\"\(DocxUnits.twips(fromHwp: margins.bottom))\""
                + " w:left=\"\(DocxUnits.twips(fromHwp: page.marginLeft.hwpUnits))\""
                + " w:header=\"\(DocxUnits.twips(fromHwp: margins.header))\""
                + " w:footer=\"\(DocxUnits.twips(fromHwp: footerDistance))\""
                + " w:gutter=\"\(DocxUnits.twips(fromHwp: page.gutterMargin.hwpUnits))\"/>"
        )
        if let pushed = margins.otherPagesTop, section.headers.isEmpty {
            // The first object of the section sits above the body on the
            // first page. That page gets the smaller top margin and an empty
            // header; every other page gets a header that pushes the body
            // down to where the editor starts it.
            let first = context.layoutHeader(key: "layout\(index)first", xml: Self.spacerHeader(height: 1))
            let other = context.layoutHeader(key: "layout\(index)other", xml: Self.spacerHeader(height: max(1, pushed - margins.header)))
            properties.add("w:headerReference", "<w:headerReference w:type=\"first\" r:id=\"\(first)\"/>")
            properties.add("w:headerReference", "<w:headerReference w:type=\"default\" r:id=\"\(other)\"/>")
            properties.add("w:titlePg", "<w:titlePg/>")
        }
        // The columns of the section. A section with one column says so
        // too, because Word needs to know the column is there.
        let gap = DocxUnits.twips(fromHwp: section.columns.gap.hwpUnits)
        let columns = section.columns
        if columns.count > 1, !columns.isEqualWidth {
            // The columns have their own widths, so the writer names each
            // one of them.
            var out = "<w:cols w:num=\"\(columns.count)\" w:space=\"\(gap)\" w:equalWidth=\"0\">"
            let width = DocxUnits.twips(fromHwp: section.page.width.hwpUnits)
            let share = width / max(1, columns.count)
            for _ in 0..<columns.count {
                out += "<w:col w:w=\"\(share)\" w:space=\"\(gap)\"/>"
            }
            out += "</w:cols>"
            properties.add("w:cols", out)
        } else {
            properties.add("w:cols", "<w:cols w:num=\"\(max(1, columns.count))\" w:space=\"\(gap)\"/>")
        }
        if let borderFillID = page.borderFillID,
           let fill = document.borderFills[borderFillID],
           DocxTableWriter.hasBorder(fill) {
            // The border of the page, only when a side of it is not NONE.
            properties.add(
                "w:pgBorders",
                DocxTableWriter.borderElement(name: "w:pgBorders", order: DocxSchema.tableBorders, fill: fill)
            )
        }
        if section.startPageNumber > 1 {
            // The page the section starts at.
            properties.add("w:pgNumType", "<w:pgNumType w:start=\"\(section.startPageNumber)\"/>")
        }
        for position in section.headers.indices {
            let number = context.headerNumber(for: "section\(index)header\(position)")
            properties.add(
                "w:headerReference",
                "<w:headerReference w:type=\"default\" r:id=\"\(context.headerRelationshipID(for: number))\"/>"
            )
        }
        if let pageNumberFooter {
            let id = context.layoutFooter(key: "layout\(index)pagenumber", xml: pageNumberFooter)
            properties.add("w:footerReference", "<w:footerReference w:type=\"default\" r:id=\"\(id)\"/>")
            if properties.contains("w:titlePg") {
                properties.add("w:footerReference", "<w:footerReference w:type=\"first\" r:id=\"\(id)\"/>")
            }
        }
        for position in section.footers.indices {
            let number = context.footerNumber(for: "section\(index)footer\(position)")
            properties.add(
                "w:footerReference",
                "<w:footerReference w:type=\"default\" r:id=\"\(context.footerRelationshipID(for: number))\"/>"
            )
        }
        return properties.xml
    }

    /// Writes a paragraph.
    ///
    /// - Parameters:
    ///   - writer: the writer of the body.
    ///   - inlines: the content of the paragraph.
    ///   - paragraphProperties: the paragraph properties, when the paragraph
    ///     has its own.
    ///   - styleID: the style the paragraph names.
    public func writeParagraph(
        _ writer: inout XmlWriter,
        inlines: [Inline],
        paragraphProperties: ParaProps?,
        styleID: Int?,
        sectionBreak: String? = nil
    ) {
        // HWPX nests a table inside a paragraph, WordprocessingML does not.
        // The paragraph is split: the content before the table, the table,
        // then the content after it.
        var before: [Inline] = []
        var tables: [Table] = []
        var after: [Inline] = []
        for inline in inlines {
            switch inline {
            case .table(let table):
                tables.append(table)
            default:
                if tables.isEmpty {
                    before.append(inline)
                } else {
                    after.append(inline)
                }
            }
        }
        if tables.isEmpty {
            writeParagraphBody(
                &writer,
                inlines: inlines,
                paragraphProperties: paragraphProperties,
                styleID: styleID,
                sectionBreak: sectionBreak
            )
            return
        }
        // The part before the table is a paragraph of the document, so it is
        // written even when it carries no text. In the format the table
        // is the whole line of that paragraph, so a paragraph with nothing
        // else is written with almost no height: an empty line of full
        // height above every table is not in the document.
        let beforeIsEmpty = before.isEmpty
        if beforeIsEmpty && sectionBreak == nil {
            writer.writeRaw(
                "<w:p><w:pPr><w:spacing w:before=\"0\" w:after=\"0\" w:line=\"20\" w:lineRule=\"exact\"/>"
                    + "<w:rPr><w:sz w:val=\"2\"/><w:szCs w:val=\"2\"/></w:rPr></w:pPr></w:p>"
            )
            context.paragraphs += 1
        } else {
            writeParagraphBody(
                &writer,
                inlines: before,
                paragraphProperties: paragraphProperties,
                styleID: styleID,
                sectionBreak: sectionBreak
            )
        }
        for table in tables {
            DocxTableWriter.write(
                &writer,
                table,
                document: document,
                context: context,
                hostAlignment: paragraphProperties?.alignment,
                hostIndent: paragraphProperties?.indentLeft ?? 0
            )
        }
        if !after.isEmpty {
            writeParagraphBody(&writer, inlines: after, paragraphProperties: nil, styleID: nil)
        }
    }

    /// One paragraph of the document.
    func writeParagraphBody(
        _ writer: inout XmlWriter,
        inlines: [Inline],
        paragraphProperties: ParaProps?,
        styleID: Int?,
        sectionBreak: String? = nil,
        keepsAlignment: Bool = false,
        extra: ((inout XmlWriter) -> Void)? = nil
    ) {
        var paragraphProperties = paragraphProperties
        if !keepsAlignment, let across = Self.floatingPictureAlignment(inlines) {
            // A floating picture alone in its paragraph is written in the
            // text, so the paragraph takes the place the picture asks for.
            paragraphProperties?.alignment = across
        }
        var properties = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
        if let styleID, let style = document.styles[styleID] {
            properties.add("w:pStyle", "<w:pStyle w:val=\"\(DocxStyleParts.styleIdentifier(of: style))\"/>")
        }
        if let paragraphProperties {
            DocxRunWriter.addParagraphProperties(&properties, paragraphProperties, document, inlines: inlines)
            if let numbering = DocxInlineWriter.numbering(for: paragraphProperties, document: document, context: context) {
                properties.add("w:numPr", numbering)
                // HWP draws a bullet at the start of the paragraph's own
                // first line, with no indent of the list. Without an indent
                // of its own the paragraph would take the list's.
                if let hang = Self.bulletHang(paragraphProperties, inlines: inlines, document: document) {
                    let left = DocxUnits.twips(fromHwp: paragraphProperties.clampedIndents.left + hang)
                    let hanging = DocxUnits.twips(fromHwp: hang)
                    let right = DocxUnits.twips(fromHwp: paragraphProperties.clampedIndents.right - paragraphProperties.slackRight)
                    let ind = "<w:ind w:left=\"\(left)\" w:right=\"\(right)\" w:hanging=\"\(hanging)\"/>"
                    if properties.contains("w:ind") {
                        properties.replace("w:ind", ind)
                    } else {
                        properties.add("w:ind", ind)
                    }
                } else if !properties.contains("w:ind") {
                    properties.add("w:ind", "<w:ind w:left=\"0\" w:firstLine=\"0\"/>")
                }
                // Word draws the bullet with the mark of the paragraph, so
                // the mark takes the size of the paragraph's text.
                // In the fixed layout the bullet takes the font and the raise
                // of the text, so it stands on the line of the text.
                if !properties.contains("w:rPr"), let mark = markProperties(inlines) {
                    properties.add("w:rPr", mark)
                }
            }
            // In the fixed layout the mark of the paragraph takes the font
            // and size of the text: a mark of the larger size of the style
            // would push the text of an exact line down.
            if context.layoutRun != nil, !properties.contains("w:rPr"), let mark = markProperties(inlines) {
                properties.add("w:rPr", mark)
            }
        }
        if let sectionBreak {
            // The section break goes into the properties of the paragraph,
            // because the schema puts the section properties after the
            // other properties of the paragraph.
            properties.add("w:sectPr", sectionBreak)
        }
        writer.begin("w:p")
        if !properties.isEmpty {
            writer.writeRaw(properties.xml)
        }
        for inline in inlines {
            DocxInlineWriter.write(&writer, inline, document: document, context: context)
        }
        extra?(&writer)
        writer.end()
        context.paragraphs += 1
    }

    /// How far the lines after the first of a bulleted paragraph start right
    /// of its bullet, in HWP units, when the bullet indents them: the width
    /// of the bullet and the distance to the text. A paragraph with a first
    /// line indent of its own keeps it.
    static func bulletHang(_ props: ParaProps, inlines: [Inline], document: Document) -> Int? {
        guard let id = props.bulletID, let bullet = document.bullets[id], bullet.autoIndent,
              props.indentFirstLine == 0 else { return nil }
        let size = firstTextSize(inlines, document: document) ?? 1000
        let narrow = (bullet.codePoint ?? Int(bullet.text.unicodeScalars.first?.value ?? 0x25A1)) < 0x2000
        let glyph = narrow ? size / 2 : size
        let offset = bullet.textOffsetIsPercent ? size * bullet.textOffset / 100 : bullet.textOffset
        return glyph + offset
    }

    /// The properties of the mark of a paragraph: the size of its first
    /// text and, in the fixed layout, the font and raise of that text.
    private func markProperties(_ inlines: [Inline]) -> String? {
        guard let size = Self.firstTextSize(inlines, document: document) else { return nil }
        let half = max(1, DocxUnits.halfPoints(fromHeight: size))
        var mark = "<w:rPr>"
        if let layout = context.layoutRun, let run = Self.firstTextRun(inlines) {
            let (font, raise) = DocxRunWriter.layoutMark(run, document: document, context: context, pitch: layout.linePitch)
            if let font {
                let name = XmlWriter.escapeAttribute(font)
                mark += "<w:rFonts w:ascii=\"\(name)\" w:hAnsi=\"\(name)\" w:eastAsia=\"\(name)\"/>"
            }
            if raise > 0 { mark += "<w:position w:val=\"\(raise)\"/>" }
        }
        mark += "<w:sz w:val=\"\(half)\"/><w:szCs w:val=\"\(half)\"/></w:rPr>"
        return mark
    }

    /// The first run of text.
    static func firstTextRun(_ inlines: [Inline]) -> Run? {
        for inline in inlines {
            if case .text(let run) = inline { return run }
        }
        return nil
    }

    /// The height of the first run of text, in 1/100 pt.
    static func firstTextSize(_ inlines: [Inline], document: Document) -> Int? {
        for inline in inlines {
            if case .text(let run) = inline {
                return (document.charProps[run.charProps.id] ?? run.charProps).height
            }
        }
        return nil
    }

    /// The alignment a floating picture asks for, when the paragraph holds
    /// a floating picture and no text.
    static func floatingPictureAlignment(_ inlines: [Inline]) -> TextAlignment? {
        var result: TextAlignment?
        for inline in inlines {
            switch inline {
            case .picture(let picture):
                guard picture.isAnchored else { return nil }
                switch picture.horizontalAlign {
                case "CENTER": result = .center
                case "RIGHT", "OUTSIDE": result = .right
                default: break
                }
            case .text(let run):
                if !run.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
            case .memo:
                break
            default:
                return nil
            }
        }
        return result
    }
}

// MARK: - Fixed layout

extension DocxBodyWriter {
    /// The page margins of a section in the fixed layout, in HWPUNIT.
    struct Margins {
        var top: Int
        var bottom: Int
        var header: Int
        var footer: Int
        /// The top of the body on every page but the first, when the first
        /// page starts higher.
        var otherPagesTop: Int?
    }

    /// Whether the writer lays a paragraph out where the editor put it.
    ///
    /// Text in cached lines of no width is not a layout the editor made: a
    /// file written by another tool, or by hand, may carry such lines, and
    /// the writer then lets Word lay the paragraph out. The line of an
    /// object or an empty line may have no width in a real file.
    static func isLaidOut(_ paragraph: Paragraph) -> Bool {
        guard !paragraph.lineSegments.isEmpty else { return false }
        let hasText = paragraph.inlines.contains { inline in
            if case .text(let run) = inline { return !run.text.isEmpty }
            return false
        }
        return !hasText || paragraph.lineSegments.contains { $0.horzSize > 0 }
    }

    /// Whether the section carries the layout of the editor.
    ///
    /// The section carries it when one of its lines, in the body or in a
    /// cell, has a width the editor measured.
    static func isLaidOut(_ section: Section) -> Bool {
        section.blocks.contains { block in
            if case .paragraph(let paragraph) = block { return hasMeasuredLine(paragraph) }
            return false
        }
    }

    /// Whether a line of the paragraph, or of a table in it, has a width.
    static func hasMeasuredLine(_ paragraph: Paragraph) -> Bool {
        if paragraph.lineSegments.contains(where: { $0.horzSize > 0 }) { return true }
        return paragraph.inlines.contains { inline in
            guard case .table(let table) = inline else { return false }
            return table.cells.contains { cell in cell.paragraphs.contains { hasMeasuredLine($0) } }
        }
    }

    /// The geometry of the page of a section.
    static func geometry(of section: Section) -> DocxLayout.Geometry {
        let page = section.page
        var geometry = DocxLayout.Geometry()
        geometry.pageWidth = page.width.hwpUnits
        geometry.bodyTop = page.marginTop.hwpUnits + page.headerMargin.hwpUnits
        geometry.bodyLeft = page.marginLeft.hwpUnits + page.gutterMargin.hwpUnits
        geometry.bodyWidth = page.width.hwpUnits - page.marginLeft.hwpUnits - page.marginRight.hwpUnits - page.gutterMargin.hwpUnits
        geometry.bodyBottom = page.height.hwpUnits - page.marginBottom.hwpUnits - page.footerMargin.hwpUnits
        return geometry
    }

    /// The page margins of a section.
    ///
    /// HWP starts the body below the top margin and the header, and ends it
    /// above the bottom margin and the footer; Word measures its top and
    /// bottom margins to the body, and its header and footer distances to
    /// the edge of the page.
    ///
    /// HWP fits a line on a page when its text, without the spacing below
    /// it, ends above the body; Word fits the whole line. The bottom margin
    /// is moved down by that spacing, so both break the page at the same
    /// line. In a table cell Word also counts the cell's bottom margin, which
    /// the writer makes smaller by the same spacing, so there the margin
    /// moves by what is left.
    static func margins(of section: Section, document: Document) -> Margins {
        let page = section.page
        let top = page.marginTop.hwpUnits
        let bottom = page.marginBottom.hwpUnits
        let bodyTop = top + page.headerMargin.hwpUnits
        let bodyBottom = bottom + page.footerMargin.hwpUnits
        guard isLaidOut(section) else {
            // HWP draws the header below the top margin and starts the body
            // below the header, so Word's body starts at both together and
            // its header at the top margin.
            return Margins(top: bodyTop, bottom: bodyBottom, header: top, footer: bottom)
        }
        var spacings: [Int: Int] = [:]
        countSpacings(in: section.blocks, into: &spacings)
        let spacing = spacings.max { $0.value < $1.value }?.key ?? 0
        // The lines of the body end most pages, when the body holds most of
        // the text; the lines of a table that runs from page to page end
        // them otherwise.
        var bodySpacings: [Int: Int] = [:]
        for block in section.blocks {
            guard case .paragraph(let paragraph) = block else { continue }
            for segment in paragraph.lineSegments { bodySpacings[segment.spacing, default: 0] += 1 }
        }
        let bodyLines = bodySpacings.values.reduce(0, +)
        let allLines = spacings.values.reduce(0, +)
        var allowance = spacing
        if bodyLines * 5 >= allLines, let body = bodySpacings.max(by: { $0.value < $1.value })?.key {
            allowance = body
        }
        var result = Margins(top: bodyTop, bottom: bodyBottom, header: top, footer: bottom)
        if case .paragraph(let first)? = section.blocks.first,
           let firstLine = first.lineSegments.first, firstLine.vertPos == 0 {
            for inline in first.inlines {
                guard case .table(let table) = inline, !table.placement.isInline else { continue }
                let place = table.placement
                // The cell that holds most of the text is the one that
                // runs from page to page.
                if table.pageBreak == .table, let cell = table.cells.max(by: { $0.paragraphs.count < $1.paragraphs.count }) {
                    let margin = (cell.margin ?? table.innerMargin).bottom.hwpUnits
                    allowance = spacing - min(margin, spacing)
                }
                if place.verticalReference == "PARA", place.verticalOffset < 0 {
                    // The empty paragraph before the table is two twips.
                    result.top = bodyTop + place.verticalOffset + place.outerMargin.top.hwpUnits - 10
                    result.otherPagesTop = bodyTop + place.outerMargin.top.hwpUnits
                }
                break
            }
        }
        result.bottom = max(0, bodyBottom - allowance)
        return result
    }

    private static func countSpacings(in blocks: [Block], into spacings: inout [Int: Int]) {
        for block in blocks {
            guard case .paragraph(let paragraph) = block else { continue }
            countSpacings(in: paragraph, into: &spacings)
        }
    }

    private static func countSpacings(in paragraph: Paragraph, into spacings: inout [Int: Int]) {
        for segment in paragraph.lineSegments {
            spacings[segment.spacing, default: 0] += 1
        }
        for inline in paragraph.inlines {
            guard case .table(let table) = inline else { continue }
            for cell in table.cells {
                for nested in cell.paragraphs {
                    countSpacings(in: nested, into: &spacings)
                }
            }
        }
    }

    /// A footer with the page number the editor draws, between its side
    /// characters, in a line as tall as the box of the font.
    static func pageNumberFooter(position: String, side: String, font: String, size: Int, line: Int) -> String {
        let alignment: String
        if position.hasSuffix("LEFT") {
            alignment = "left"
        } else if position.hasSuffix("RIGHT") {
            alignment = "right"
        } else {
            alignment = "center"
        }
        let name = XmlWriter.escapeAttribute(font)
        let half = size / 50
        let rPr = "<w:rPr><w:rFonts w:ascii=\"\(name)\" w:hAnsi=\"\(name)\" w:eastAsia=\"\(name)\"/>"
            + "<w:sz w:val=\"\(half)\"/><w:szCs w:val=\"\(half)\"/></w:rPr>"
        func text(_ value: String) -> String {
            // The side characters and the spaces take the width HWP gives
            // them: a space is half the size of the font.
            let source = DocxFontMetrics.Widths(hangul: 1.0, space: 0.5, latin: 0.55, punctuation: 0.47)
            var props = rPr
            if let written = DocxFontMetrics.substitute(font) {
                let natural = DocxFontMetrics.width(of: value, in: written)
                if natural > 0 {
                    let scale = Int((DocxFontMetrics.width(of: value, in: source) / natural * 100).rounded())
                    if abs(scale - 100) > 1 {
                        props = props.replacingOccurrences(of: "<w:sz ", with: "<w:w w:val=\"\(min(600, max(1, scale)))\"/><w:sz ")
                    }
                }
            }
            return "<w:r>\(props)<w:t xml:space=\"preserve\">\(XmlWriter.escapeText(value))</w:t></w:r>"
        }
        var body = side.isEmpty ? "" : text(side + " ")
        body += "<w:r>\(rPr)<w:fldChar w:fldCharType=\"begin\"/></w:r>"
            + "<w:r>\(rPr)<w:instrText xml:space=\"preserve\"> PAGE </w:instrText></w:r>"
            + "<w:r>\(rPr)<w:fldChar w:fldCharType=\"separate\"/></w:r>"
            + text("1")
            + "<w:r>\(rPr)<w:fldChar w:fldCharType=\"end\"/></w:r>"
        if !side.isEmpty { body += text(" " + side) }
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
            + "<w:ftr xmlns:w=\"\(DocxNamespaces.word)\" xmlns:r=\"\(DocxNamespaces.officeDocumentRelationships)\">"
            + "<w:p><w:pPr><w:spacing w:before=\"0\" w:after=\"0\" w:line=\"\(max(1, DocxUnits.twips(fromHwp: line)))\" w:lineRule=\"exact\"/>"
            + "<w:jc w:val=\"\(alignment)\"/>\(rPr)</w:pPr>\(body)</w:p></w:ftr>"
    }

    /// A header with one empty paragraph of a height, in HWPUNIT.
    static func spacerHeader(height: Int) -> String {
        let twips = max(1, DocxUnits.twips(fromHwp: height))
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
            + "<w:hdr xmlns:w=\"\(DocxNamespaces.word)\" xmlns:r=\"\(DocxNamespaces.officeDocumentRelationships)\">"
            + "<w:p><w:pPr><w:spacing w:before=\"0\" w:after=\"0\" w:line=\"\(twips)\" w:lineRule=\"exact\"/>"
            + "<w:rPr><w:sz w:val=\"2\"/><w:szCs w:val=\"2\"/></w:rPr></w:pPr></w:p></w:hdr>"
    }

    /// Writes paragraphs of a container, the paragraphs the editor laid out
    /// at their places and the others as before.
    func writeParagraphs(_ writer: inout XmlWriter, _ paragraphs: [Paragraph], keepsNext: Bool = false) {
        var index = 0
        while index < paragraphs.count {
            let paragraph = paragraphs[index]
            if Self.isLaidOut(paragraph) {
                var following: [Paragraph] = []
                var next = index + 1
                while next < paragraphs.count, paragraphs[next].isCaption {
                    following.append(paragraphs[next])
                    next += 1
                }
                let isLastCaption = index + 1 >= paragraphs.count || !paragraphs[index + 1].isCaption
                let taken = writeLaidOut(&writer, paragraph, following: following, isLastCaption: isLastCaption, keepsNext: keepsNext)
                index += 1 + taken
                continue
            }
            var props = document.writtenParaProps(of: paragraph) ?? ParaProps(id: 0)
            if keepsNext { props.keepWithNext = true }
            writeParagraph(
                &writer,
                inlines: paragraph.inlines,
                paragraphProperties: props,
                styleID: paragraph.properties.styleID
            )
            index += 1
        }
    }

    /// Writes one paragraph at the place the editor put it, and returns how
    /// many of the `following` caption paragraphs it wrote with it.
    @discardableResult
    func writeLaidOut(
        _ writer: inout XmlWriter,
        _ paragraph: Paragraph,
        following: [Paragraph] = [],
        isLastCaption: Bool = true,
        keepsNext: Bool = false,
        sectionBreak: String? = nil,
        properties: ParaProps? = nil
    ) -> Int {
        let layout = context.layout
        context.layout.keepsNext = keepsNext
        defer { context.layout.keepsNext = false }
        let segments = paragraph.lineSegments
        let first = segments[0]
        let last = segments[segments.count - 1]
        var base = properties ?? document.writtenParaProps(of: paragraph) ?? ParaProps(id: 0)

        // A paragraph the editor carried over to the next page: Word gets
        // two paragraphs, the second on a new page.
        if !paragraph.isCaption, following.isEmpty,
           let (head, tail, extraRuns) = Self.splitAtPage(paragraph, inCell: !layout.atBody) {
            context.runs -= extraRuns
            writeLaidOut(&writer, head, keepsNext: keepsNext, properties: base)
            context.paragraphs -= 1
            var continued = base
            continued.pageBreakBefore = false
            let indents = base.clampedIndents
            if let hang = Self.bulletHang(base, inlines: paragraph.inlines, document: document) {
                continued.indentLeft = indents.left + hang
                continued.bulletID = nil
                continued.heading = .none
            } else {
                continued.indentLeft = indents.left
            }
            continued.indentFirstLine = 0
            return writeLaidOut(&writer, tail, keepsNext: keepsNext, sectionBreak: sectionBreak, properties: continued)
        }

        // The caption of an object written line by line under it.
        if paragraph.isCaption, var caption = layout.state.caption {
            let pitch = first.vertSize + first.spacing
            let before = caption.isFirst && !caption.isTop ? caption.gap : 0
            var props = laidOutProps(base, before: before, pitch: pitch)
            if let indents = caption.indents {
                props.indentLeft = max(0, props.indentLeft) + indents.left
                props.indentRight = max(0, props.indentRight) + indents.right
            }
            if isLastCaption, segments.count == 1 {
                props.lineSpacingValue = max(1, first.vertSize)
            }
            if caption.isTop, isLastCaption {
                // The object comes after the caption and the gap.
                props.spaceAfter = caption.gap + (segments.count == 1 ? 0 : -last.spacing)
                props.spaceAfter = max(0, props.spaceAfter)
            }
            writeText(&writer, paragraph, props: props, pitch: pitch, sectionBreak: sectionBreak)
            // How tall Word makes the caption: lines of one pitch, the last
            // line of a last caption of one line without its spacing.
            let height = props.lineSpacingValue * segments.count
            var state = layout.state
            if !caption.isTop { state.cursor += before + height }
            caption.isFirst = false
            state.caption = isLastCaption ? nil : caption
            layout.state = state
            return 0
        }

        var gap = layout.gap(toTop: first.vertPos)
        // Where the editor started a new page, so does Word: a paragraph
        // that would still fit on the page before goes to the next one.
        if layout.atBody, layout.startsNewPage(first.vertPos) {
            base.pageBreakBefore = true
        }
        let tables = paragraph.inlines.compactMap { inline -> Table? in
            if case .table(let table) = inline { return table }
            return nil
        }
        if !tables.isEmpty {
            writeTableParagraph(&writer, paragraph, tables: tables, gap: gap, props: base, sectionBreak: sectionBreak)
            return 0
        }
        // A page break drops the space before the paragraph at the top of
        // the new page in some readers, so an empty line of that height
        // carries the break and the space.
        if base.pageBreakBefore, gap > 0 {
            writer.writeRaw(Self.pageBreakSpacer(height: gap))
            base.pageBreakBefore = false
            gap = 0
        }

        let pictures = paragraph.inlines.compactMap { inline -> Picture? in
            if case .picture(let picture) = inline, !picture.placement.isInline { return picture }
            return nil
        }
        let inlinePictures = paragraph.inlines.compactMap { inline -> Picture? in
            if case .picture(let picture) = inline, picture.placement.isInline { return picture }
            return nil
        }
        // A picture in the line of its paragraph, alone: the line is as tall
        // as the picture, and the caption under it and the space after the
        // line follow as the editor put them.
        // An object the writer does not draw, such as an equation, alone in
        // its line: its placeholder takes the room of the object, and its
        // caption follows as the editor put it.
        let objects = paragraph.inlines.compactMap { inline -> UnsupportedObject? in
            if case .unsupported(let object) = inline, object.height.hwpUnits > 0 { return object }
            return nil
        }
        if pictures.isEmpty, inlinePictures.isEmpty, objects.count == 1, !following.isEmpty,
           Paragraph.visibleLength(of: paragraph.inlines) == 0 {
            let object = objects[0]
            let height = object.height.hwpUnits
            let props = laidOutProps(base, before: gap, pitch: height)
            writeParagraphBody(
                &writer,
                inlines: paragraph.inlines,
                paragraphProperties: props,
                styleID: paragraph.properties.styleID,
                sectionBreak: sectionBreak,
                keepsAlignment: true
            )
            layout.wrote(lastTop: last.vertPos, cursor: first.vertPos + height, firstTop: first.vertPos)
            var state = layout.state
            var caption = DocxLayout.CaptionState(gap: object.captionGap)
            let indents = base.clampedIndents
            let room = max(0, state.width - indents.left - indents.right - object.width.hwpUnits)
            var left = indents.left
            switch base.alignment {
            case .center: left += room / 2
            case .right: left += room
            default: break
            }
            if state.width > 0 {
                caption.indents = (left, max(0, state.width - left - object.width.hwpUnits))
            }
            state.caption = caption
            layout.state = state
            return 0
        }
        if pictures.isEmpty, inlinePictures.count == 1, Paragraph.visibleLength(of: paragraph.inlines) == 0 {
            let picture = inlinePictures[0]
            let place = picture.placement
            let height = picture.height.hwpUnits + place.outerMargin.top.hwpUnits + place.outerMargin.bottom.hwpUnits
            var props = laidOutProps(base, before: gap, pitch: height)
            props.lineSpacingType = .betweenFontLinesAtLeast
            writeParagraphBody(
                &writer,
                inlines: paragraph.inlines,
                paragraphProperties: props,
                styleID: paragraph.properties.styleID,
                sectionBreak: sectionBreak,
                keepsAlignment: true
            )
            layout.wrote(lastTop: last.vertPos, cursor: first.vertPos + height, firstTop: first.vertPos)
            if !following.isEmpty {
                var state = layout.state
                var caption = DocxLayout.CaptionState(gap: place.captionGap)
                // The caption takes the width of the picture, under it.
                let indents = base.clampedIndents
                let room = max(0, state.width - indents.left - indents.right - picture.width.hwpUnits)
                let left: Int
                switch base.alignment {
                case .center: left = indents.left + room / 2
                case .right: left = indents.left + room
                default: left = indents.left
                }
                if state.width > 0 {
                    caption.indents = (left, max(0, state.width - left - picture.width.hwpUnits))
                }
                state.caption = caption
                layout.state = state
            }
            return 0
        }
        if let picture = pictures.first, pictures.count == 1, Paragraph.visibleLength(of: paragraph.inlines) == 0 {
            let place = picture.placement
            if place.verticalReference == "PAPER" || place.verticalReference == "PAGE" {
                return writePlacedPicture(&writer, paragraph, picture: picture, following: following, gap: gap, props: base, sectionBreak: sectionBreak)
            }
            // A picture placed from its paragraph stands in the text where
            // the editor drew it, in the place of the empty line it is
            // anchored to.
            let offset = place.verticalOffset + place.outerMargin.top.hwpUnits
            var props = laidOutProps(base, before: gap + max(0, offset), pitch: picture.height.hwpUnits)
            props.lineSpacingType = .betweenFontLinesAtLeast
            props.indentLeft = 0
            props.indentRight = 0
            props.indentFirstLine = 0
            props.alignment = Self.alignment(of: place.horizontalAlign)
            writeParagraphBody(
                &writer,
                inlines: paragraph.inlines,
                paragraphProperties: props,
                styleID: paragraph.properties.styleID,
                sectionBreak: sectionBreak,
                keepsAlignment: true
            )
            layout.wrote(lastTop: last.vertPos, cursor: first.vertPos + max(0, offset) + picture.height.hwpUnits, firstTop: first.vertPos)
            if !following.isEmpty {
                var state = layout.state
                state.caption = DocxLayout.CaptionState(gap: place.captionGap)
                layout.state = state
            }
            return 0
        }

        let pitch = first.vertSize + first.spacing
        let props = laidOutProps(base, before: gap, pitch: pitch)
        writeText(&writer, paragraph, props: props, pitch: pitch, sectionBreak: sectionBreak)
        layout.wrote(lastTop: last.vertPos, cursor: last.vertPos + last.vertSize + last.spacing, firstTop: first.vertPos)
        return 0
    }

    /// The two parts of a paragraph of text the editor carried over to a
    /// new page, and the runs the split adds, or nil.
    ///
    /// A paragraph whose lines do not share one pitch splits too, where the
    /// pitch changes: Word gives every line of a paragraph the same height.
    static func splitAtPage(_ paragraph: Paragraph, inCell: Bool = false) -> (Paragraph, Paragraph, Int)? {
        let segments = paragraph.lineSegments
        guard segments.count > 1, paragraph.lineStarts.count == segments.count else { return nil }
        let pitch = segments[0].vertSize + segments[0].spacing
        var found: Int?
        for k in 1..<segments.count {
            let step = segments[k].vertPos - segments[k - 1].vertPos
            if step < 0 {
                if inCell { return nil }
                found = k
                break
            }
            if step != pitch || (k == segments.count - 1 && segments[k].vertSize + segments[k].spacing != pitch) {
                found = k
                break
            }
        }
        guard let k = found else { return nil }
        let holdsObject = paragraph.inlines.contains { inline in
            switch inline {
            case .table, .picture: return true
            default: return false
            }
        }
        guard !holdsObject else { return nil }
        let start = paragraph.lineStarts[k]
        let broken = DocxLineBreaker.breaking(paragraph.inlines, at: [0, start])
        var position = 0
        var split: Int?
        for (index, inline) in broken.inlines.enumerated() {
            if case .lineBreak = inline, position == start || position + 1 == start {
                split = index
                break
            }
            position += Paragraph.visibleLength(of: [inline])
        }
        guard let split else { return nil }
        var head = paragraph
        head.inlines = Array(broken.inlines[..<split])
        head.lineSegments = Array(segments[..<k])
        head.lineStarts = Array(paragraph.lineStarts[..<k])
        var tail = paragraph
        tail.inlines = Array(broken.inlines[(split + 1)...])
        tail.lineSegments = Array(segments[k...])
        tail.lineStarts = paragraph.lineStarts[k...].map { $0 - start }
        return (head, tail, broken.extraRuns)
    }

    /// An empty line that starts a new page and is `height` HWP units tall.
    static func pageBreakSpacer(height: Int) -> String {
        let twips = max(1, DocxUnits.twips(fromHwp: height))
        return "<w:p><w:pPr><w:pageBreakBefore/><w:widowControl w:val=\"0\"/>"
            + "<w:spacing w:before=\"0\" w:after=\"0\" w:line=\"\(twips)\" w:lineRule=\"exact\"/>"
            + "<w:rPr><w:sz w:val=\"2\"/><w:szCs w:val=\"2\"/></w:rPr></w:pPr></w:p>"
    }

    /// The paragraph properties of a laid out paragraph: the space before
    /// and the exact line height of the editor's layout, and nothing that
    /// would let Word move a line to another page on its own.
    static func fixedProps(_ base: ParaProps, before: Int, pitch: Int) -> ParaProps {
        var props = base
        props.spaceBefore = max(0, before)
        props.spaceAfter = 0
        props.lineSpacingType = .fixed
        props.lineSpacingValue = max(1, pitch)
        props.widowControl = false
        props.keepWithNext = false
        props.keepLines = false
        return props
    }

    /// The paragraph properties of a laid out paragraph of this writer: a
    /// table that does not break keeps its paragraphs together.
    func laidOutProps(_ base: ParaProps, before: Int, pitch: Int) -> ParaProps {
        var props = Self.fixedProps(base, before: before, pitch: pitch)
        if context.layout.keepsNext { props.keepWithNext = true }
        return props
    }

    static func alignment(of value: String) -> TextAlignment {
        switch value {
        case "CENTER": return .center
        case "RIGHT", "OUTSIDE": return .right
        default: return .left
        }
    }

    /// Writes the text of a laid out paragraph: a line break where the editor
    /// broke a line, the spaces the paragraph starts with as an indent, and
    /// every run raised to the top of its line and fitted to its width.
    private func writeText(
        _ writer: inout XmlWriter,
        _ paragraph: Paragraph,
        props: ParaProps,
        pitch: Int,
        sectionBreak: String?
    ) {
        var props = props
        var inlines = paragraph.inlines
        var extraRuns = 0
        if paragraph.lineStarts.count == paragraph.lineSegments.count, paragraph.lineStarts.count > 1 {
            let broken = DocxLineBreaker.breaking(inlines, at: paragraph.lineStarts)
            inlines = broken.inlines
            extraRuns = broken.extraRuns
        }
        let leading = DocxLineBreaker.takingLeadingSpaces(inlines)
        if leading.count > 0 {
            // HWP draws a space at half the size of the font, and does not
            // stretch the spaces a line starts with.
            inlines = leading.inlines
            let charProps = document.charProps[leading.charPropsID] ?? CharProps(id: leading.charPropsID)
            let room = Int(Double(leading.count * charProps.height / 2) * DocxRunWriter.spacingFactor(charProps))
            if props.indentFirstLine < 0 {
                // A hanging paragraph keeps the place of its other lines.
                props.indentLeft += min(room, -props.indentFirstLine)
            }
            props.indentFirstLine += room
            context.characters += leading.count
        }
        let holdsObject = inlines.contains { inline in
            if case .picture = inline { return true }
            return false
        }
        if holdsObject {
            props.lineSpacingType = .betweenFontLinesAtLeast
            writeParagraphBody(&writer, inlines: inlines, paragraphProperties: props, styleID: paragraph.properties.styleID, sectionBreak: sectionBreak)
            context.runs -= extraRuns
            return
        }
        // The fit: a line the editor fitted in its width must fit in Word,
        // or Word breaks it in two.
        var fit = 1.0
        var lineIndex = 0
        var width = 0.0
        // The editor's line holds the bullet too; the text starts after it.
        let hang = Double(Self.bulletHang(props, inlines: paragraph.inlines, document: document) ?? 0)
        func closeLine() {
            if lineIndex < paragraph.lineSegments.count {
                let available = (Double(paragraph.lineSegments[lineIndex].horzSize) - hang) * 0.995
                if width > 0, available > 0, width > available { fit = min(fit, available / width) }
            }
            lineIndex += 1
            width = 0
        }
        for inline in inlines {
            switch inline {
            case .text(let run): width += DocxRunWriter.layoutWidth(run, document: document, context: context)
            case .lineBreak: closeLine()
            default: break
            }
        }
        closeLine()
        context.layoutRun = DocxRunLayout(linePitch: props.lineSpacingValue, fit: fit)
        // The editor broke every line, so Word must break none: the lines
        // get room past their edge on the side the text does not start
        // from, and a justified line, already as wide as the editor drew
        // it, is not stretched.
        let widest = paragraph.lineSegments.map(\.horzSize).max() ?? 0
        let slack = widest / 25
        switch props.alignment {
        case .center:
            props.slackLeft = slack
            props.slackRight = slack
        case .right:
            props.slackLeft = slack
        case .justify, .distribute:
            props.alignment = .left
            props.slackRight = slack
        default:
            props.slackRight = slack
        }
        writeParagraphBody(&writer, inlines: inlines, paragraphProperties: props, styleID: paragraph.properties.styleID, sectionBreak: sectionBreak)
        context.layoutRun = nil
        context.runs -= extraRuns
    }

    /// Writes a paragraph that holds a table: an empty paragraph as tall as
    /// the room above the table, then the table.
    private func writeTableParagraph(
        _ writer: inout XmlWriter,
        _ paragraph: Paragraph,
        tables: [Table],
        gap: Int,
        props base: ParaProps,
        sectionBreak: String?
    ) {
        let layout = context.layout
        let first = paragraph.lineSegments[0]
        let last = paragraph.lineSegments[paragraph.lineSegments.count - 1]
        var before: [Inline] = []
        var after: [Inline] = []
        var seenTable = false
        for inline in paragraph.inlines {
            if case .table = inline { seenTable = true; continue }
            if seenTable { after.append(inline) } else { before.append(inline) }
        }
        var top = first.vertPos
        if Paragraph.visibleLength(of: before) > 0 {
            // Text before the table: its line comes first.
            let pitch = first.vertSize + first.spacing
            writeText(&writer, Paragraph(properties: paragraph.properties, inlines: before), props: Self.fixedProps(base, before: gap, pitch: pitch), pitch: pitch, sectionBreak: nil)
            layout.wrote(lastTop: first.vertPos, cursor: first.vertPos + pitch, firstTop: first.vertPos)
            top = first.vertPos
        }
        let table = tables[0]
        let place = table.placement
        let hasTopCaption = !(table.captions[.top] ?? []).isEmpty
        var offset = place.isInline ? 0 : max(0, place.verticalOffset) + place.outerMargin.top.hwpUnits
        if place.isInline, hasTopCaption { offset = place.outerMargin.top.hwpUnits }
        let room = place.isInline || place.verticalOffset >= 0
            ? layout.gap(toTop: top) + offset
            : 0
        let breaks = base.pageBreakBefore && Paragraph.visibleLength(of: before) == 0
        writer.writeRaw(
            "<w:p><w:pPr>" + (breaks ? "<w:pageBreakBefore/>" : "")
                + "<w:spacing w:before=\"0\" w:after=\"0\" w:line=\"\(max(2, DocxUnits.twips(fromHwp: room)))\" w:lineRule=\"exact\"/>"
                + "<w:rPr><w:sz w:val=\"2\"/><w:szCs w:val=\"2\"/></w:rPr></w:pPr></w:p>"
        )
        context.paragraphs += 1
        // The table starts where the editor put it; on the page, when the
        // writer can tell, so the cells know where they are.
        let tableTop = first.vertPos + (place.isInline ? 0 : place.verticalOffset + place.outerMargin.top.hwpUnits)
        layout.pendingTableTop = layout.pageY(ofTop: first.vertPos).map { $0 + (place.isInline ? 0 : place.verticalOffset + place.outerMargin.top.hwpUnits) }
        if layout.current == 0, place.verticalOffset < 0 {
            layout.pendingTableTop = layout.geometry.bodyTop + place.verticalOffset + place.outerMargin.top.hwpUnits
        }
        let height = table.height.hwpUnits > 0 ? table.height.hwpUnits : DocxTableWriter.layoutHeight(of: table)
        if hasTopCaption, place.isInline {
            layout.wrote(lastTop: last.vertPos, cursor: first.vertPos + first.vertSize, firstTop: first.vertPos)
        } else {
            layout.wrote(lastTop: last.vertPos, cursor: max(0, tableTop) + height, firstTop: first.vertPos)
        }
        var state = layout.state
        var caption = DocxLayout.CaptionState(gap: place.captionGap)
        caption.isTop = hasTopCaption
        // The caption takes the width of the table, over or under it.
        if place.isInline, state.width > 0 {
            let width = table.width.hwpUnits > 0 ? table.width.hwpUnits : TableGrid.solve(for: table).widths.reduce(0, +)
            let indents = base.clampedIndents
            let outer = place.outerMargin.left.hwpUnits + place.outerMargin.right.hwpUnits
            let room = max(0, state.width - indents.left - indents.right - width - outer)
            var left = indents.left + place.outerMargin.left.hwpUnits
            switch base.alignment {
            case .center: left += room / 2
            case .right: left += room
            default: break
            }
            caption.indents = (left, max(0, state.width - left - width))
        }
        state.caption = caption
        layout.state = state
        for table in tables {
            DocxTableWriter.write(&writer, table, document: document, context: context, hostAlignment: base.alignment, hostIndent: base.indentLeft)
        }
        var cleared = layout.state
        cleared.caption = nil
        layout.state = cleared
        if Paragraph.visibleLength(of: after) > 0 {
            writeParagraphBody(&writer, inlines: after, paragraphProperties: nil, styleID: nil)
        }
        if let sectionBreak {
            writeParagraphBody(&writer, inlines: [], paragraphProperties: nil, styleID: nil, sectionBreak: sectionBreak)
        }
    }

    /// Writes a paragraph that holds a picture placed on the page or the
    /// paper: the paragraph keeps its own empty line, the picture is drawn at
    /// its place, and its caption is a text box under it.
    private func writePlacedPicture(
        _ writer: inout XmlWriter,
        _ paragraph: Paragraph,
        picture: Picture,
        following: [Paragraph],
        gap: Int,
        props base: ParaProps,
        sectionBreak: String?
    ) -> Int {
        let layout = context.layout
        let geometry = layout.geometry
        let first = paragraph.lineSegments[0]
        let last = paragraph.lineSegments[paragraph.lineSegments.count - 1]
        let place = picture.placement
        let width = picture.width.hwpUnits
        let height = picture.height.hwpUnits

        // Where the picture sits on the page.
        let referenceLeft: Int
        let referenceWidth: Int
        switch place.horizontalReference {
        case "PAPER": referenceLeft = 0; referenceWidth = geometry.pageWidth
        case "PAGE": referenceLeft = geometry.bodyLeft; referenceWidth = geometry.bodyWidth
        default: referenceLeft = layout.state.pageLeft; referenceWidth = layout.state.width
        }
        let pageX: Int
        switch place.horizontalAlign {
        case "CENTER": pageX = referenceLeft + (referenceWidth - width) / 2
        case "RIGHT", "OUTSIDE": pageX = referenceLeft + referenceWidth - width
        default: pageX = referenceLeft + place.horizontalOffset
        }
        let pageY = (place.verticalReference == "PAPER" ? 0 : geometry.bodyTop) + place.verticalOffset

        // Word places a picture in a table cell from the cell, so the
        // picture is placed from its paragraph and its column there; in
        // the body it is placed from the page.
        let inCell = layout.current != 0
        let lineTop = layout.pageY(ofTop: first.vertPos) ?? (geometry.bodyTop + first.vertPos)
        let x = inCell ? pageX - layout.state.pageLeft : pageX
        let y = inCell ? pageY - lineTop : pageY
        let horizontal = inCell ? "column" : "page"
        let vertical = inCell ? "paragraph" : "page"

        let pitch = first.vertSize + first.spacing
        let props = Self.fixedProps(base, before: gap, pitch: pitch)
        let captionWidth = place.captionWidth > 0 ? place.captionWidth : width
        let captionX = x - place.outerMargin.left.hwpUnits
        let captionY = y + height + place.captionGap
        let context = self.context
        let document = self.document
        writeParagraphBody(
            &writer,
            inlines: paragraph.inlines.filter { if case .picture = $0 { return false } else { return true } },
            paragraphProperties: props,
            styleID: paragraph.properties.styleID,
            sectionBreak: sectionBreak,
            keepsAlignment: true
        ) { writer in
            DocxPictureWriter.writePlaced(
                &writer, picture, document: document, context: context,
                x: x, y: y, horizontal: horizontal, vertical: vertical
            )
            if !following.isEmpty {
                DocxPictureWriter.writeCaptionBox(
                    &writer, following, document: document, context: context,
                    x: captionX, y: captionY, width: captionWidth,
                    horizontal: horizontal, vertical: vertical
                )
            }
        }
        layout.wrote(lastTop: last.vertPos, cursor: last.vertPos + last.vertSize + last.spacing, firstTop: first.vertPos)
        return following.count
    }
}
