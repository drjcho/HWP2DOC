// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The inline writer of the DOCX writer. Section 7.
public enum DocxInlineWriter {
    /// Writes one inline item.
    ///
    /// - Parameters:
    ///   - writer: the writer of the body.
    ///   - inline: the item to write.
    ///   - document: the document the item belongs to.
    ///   - context: the state of the writer.
    public static func write(
        _ writer: inout XmlWriter,
        _ inline: Inline,
        document: Document,
        context: DocxContext
    ) {
        switch inline {
        case .text(let run):
            writeRun(&writer, run, document: document, context: context)
        case .tab:
            writer.begin("w:r")
            writer.element("w:tab", "")
            writer.end()
        case .lineBreak:
            writer.begin("w:r")
            writer.element("w:br", "")
            writer.end()
        case .hyperlink(let link):
            writeHyperlink(&writer, link, document: document, context: context)
        case .memo(let memo):
            writeMemo(&writer, memo, document: document, context: context)
        case .picture(let picture):
            DocxPictureWriter.write(&writer, picture, document: document, context: context)
        case .field(let field):
            writeField(&writer, field, document: document, context: context)
        case .footnote(let note):
            writeNote(&writer, note.text, document: document, context: context, isEndnote: false)
        case .endnote(let note):
            writeNote(&writer, note.text, document: document, context: context, isEndnote: true)
        case .unsupported(let object):
            // An object the reader does not model becomes a run with the
            // name of the element in gray, so the reader knows something
            // was there.
            var props = CharProps(id: 0)
            props.textColor = 0x808080
            var run = Run(text: "[unsupported: \(object.elementName)]", charProps: props)
            run.text += object.text
            writeRun(&writer, run, document: document, context: context)
            // The placeholder is not text of the document, so the counts
            // the loss check compares with the reader leave it out.
            context.runs -= 1
            context.characters -= run.text.unicodeScalars.count
            context.losses.append("the element \(object.elementName) is not modelled and becomes a placeholder")
        case .group(let items):
            for item in items {
                write(&writer, item, document: document, context: context)
            }
        case .table:
            // A table inside a paragraph is written by the body writer, which
            // splits the paragraph around it.
            break
        case .bullet:
            // The bullet of a paragraph is a list, so it belongs to the
            // paragraph properties and not to the text of the paragraph.
            break
        }
    }

    /// Writes a run of text.
    public static func writeRun(
        _ writer: inout XmlWriter,
        _ run: Run,
        document: Document,
        context: DocxContext
    ) {
        // In the fixed layout the spaces and the words of a run are written
        // apart, so each takes its own width: HWP draws a space at half the
        // size of the font, wider than the space of the written font.
        if context.layoutRun != nil {
            let segments = spaceSegments(run.text)
            if segments.count > 1 {
                let highlights = context.highlights
                for (index, segment) in segments.enumerated() {
                    var part = run
                    part.text = segment
                    if segment.first == " " {
                        let before = index > 0 ? segments[index - 1].unicodeScalars.last : nil
                        let after = index + 1 < segments.count ? segments[index + 1].unicodeScalars.first : nil
                        context.spacesAmongHangul = [before, after].contains { scalar in
                            guard let scalar else { return false }
                            return scalar.value >= 0x1100
                        }
                    }
                    writeRun(&writer, part, document: document, context: context)
                    context.spacesAmongHangul = false
                }
                context.runs -= segments.count - 1
                if context.highlights > highlights { context.highlights = highlights + 1 }
                return
            }
        }
        var props = document.charProps[run.charProps.id] ?? run.charProps
        if let shade = run.charProps.shadeColor, props.shadeColor == nil {
            // The highlight of a real file is on the run, not on the
            // character properties it shares with other runs.
            props.shadeColor = shade
        }
        if props.shadeColor != nil { context.highlights += 1 }
        var properties = DocxProperties(name: "w:rPr", order: DocxSchema.runProperties)
        if let warning = DocxRunWriter.addRunProperties(&properties, props, document, context, text: run.text) {
            context.warnings.append(warning)
        }
        writer.begin("w:r")
        if !properties.isEmpty {
            writer.writeRaw(properties.xml)
        }
        writer.textElement(run.text)
        writer.end()
        context.runs += 1
        context.characters += run.text.unicodeScalars.count
    }

    /// A text cut into runs of spaces and runs of other characters.
    static func spaceSegments(_ text: String) -> [String] {
        var segments: [String] = []
        var current = ""
        var currentIsSpace: Bool?
        for character in text {
            let isSpace = character == " "
            if let state = currentIsSpace, state != isSpace {
                segments.append(current)
                current = ""
            }
            current.append(character)
            currentIsSpace = isSpace
        }
        if !current.isEmpty { segments.append(current) }
        return segments
    }

    /// Writes a hyperlink.
    ///
    /// The relationship is added to the document part, so the target of the
    /// link exists in the package.
    private static func writeHyperlink(
        _ writer: inout XmlWriter,
        _ link: Hyperlink,
        document: Document,
        context: DocxContext
    ) {
        let id = context.addRelationship(
            type: DocxRelationshipTypes.hyperlink,
            target: link.url,
            isExternal: true
        )
        writer.begin("w:hyperlink", [("r:id", id)])
        writeRun(
            &writer,
            Run(text: link.text, charProps: CharProps(id: 0)),
            document: document,
            context: context
        )
        writer.end()
    }

    /// Writes a memo field.
    ///
    /// The memo becomes a comment, so the text of the memo survives the
    /// conversion.
    private static func writeMemo(
        _ writer: inout XmlWriter,
        _ memo: Memo,
        document: Document,
        context: DocxContext
    ) {
        let number = context.memoTexts.count
        context.memoTexts.append(memo)
        context.memos += 1
        context.characters += memo.text.unicodeScalars.count
        // The mapping table of the specification asks for the range of the
        // comment and the reference to it, so Word shows the memo at the
        // place it belongs.
        writer.element("w:commentRangeStart", "", [("w:id", String(number))])
        writer.begin("w:r")
        writer.element("w:commentReference", "", [("w:id", String(number))])
        writer.end()
        writer.element("w:commentRangeEnd", "", [("w:id", String(number))])
    }

    /// Writes a field with a value the document supplies.
    ///
    /// A page number field becomes the Word field for a page number, so the
    /// number is right in every page.
    private static func writeField(
        _ writer: inout XmlWriter,
        _ field: Field,
        document: Document,
        context: DocxContext
    ) {
        let isPageNumber = field.kind.contains("PAGE") || field.kind.contains("page")
        guard isPageNumber else {
            writeRun(
                &writer,
                Run(text: field.text, charProps: CharProps(id: 0)),
                document: document,
                context: context
            )
            return
        }
        writer.begin("w:r")
        writer.element("w:fldChar", "", [("w:fldCharType", "begin")])
        writer.end()
        writer.begin("w:r")
        writer.element("w:instrText", " PAGE ", [("xml:space", "preserve")])
        writer.end()
        writer.begin("w:r")
        writer.element("w:fldChar", "", [("w:fldCharType", "end")])
        writer.end()
    }

    /// Writes a footnote or an endnote.
    ///
    /// The text of the note becomes a plain run, because the note parts of
    /// the package are not part of the section 7 part list.
    private static func writeNote(
        _ writer: inout XmlWriter,
        _ text: String,
        document: Document,
        context: DocxContext,
        isEndnote: Bool
    ) {
        writeRun(
            &writer,
            Run(text: text, charProps: CharProps(id: 0)),
            document: document,
            context: context
        )
    }

    /// The bullet of a paragraph, as the numbering the paragraph uses.
    ///
    /// The bullet of a paragraph is a list, so it belongs to the paragraph
    /// properties and not to the text of the paragraph.
    public static func numbering(for props: ParaProps, document: Document, context: DocxContext) -> String? {
        guard let bulletID = props.bulletID, document.bullets[bulletID] != nil else { return nil }
        let number = context.numberingID(for: bulletID)
        return "<w:numPr><w:ilvl w:val=\"\(props.bulletLevel)\"/><w:numId w:val=\"\(number)\"/></w:numPr>"
    }
}
