// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The comments part of the DOCX writer. Section 7.
///
/// A memo field of the format becomes a Word comment, so the text of the
/// memo survives the conversion and Word shows it in the review pane.
public enum DocxComments {
    /// The comments part.
    public static func comments(_ memos: [Memo]) -> String {
        var writer = XmlWriter()
        writer.begin("w:comments", [("xmlns:w", DocxNamespaces.word)])
        for (index, memo) in memos.enumerated() {
            writer.begin("w:comment", [("w:id", String(index)), ("w:author", memo.author), ("w:initials", initials(of: memo.author))])
            writer.begin("w:p")
            writer.begin("w:r")
            writer.begin("w:annotationRef")
            writer.end()
            writer.end()
            writeMemoText(&writer, memo)
            writer.end()
            writer.end()
        }
        writer.end()
        return writer.wrapRoot("w:comments", [])
    }

    /// The text of the memo, one paragraph per line of the memo.
    private static func writeMemoText(_ writer: inout XmlWriter, _ memo: Memo) {
        let lines = memo.text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for line in lines {
            writer.begin("w:r")
            writer.textElement(line)
            writer.end()
        }
    }

    /// The initials of the author of a memo.
    private static func initials(of author: String) -> String {
        let parts = author.split(separator: " ").compactMap { $0.first }
        return String(parts.prefix(2)).uppercased()
    }
}

/// The header and footer parts of the DOCX writer. Section 7.
public enum DocxHeaderFooter {
    /// The header part.
    public static func header(
        _ header: HeaderFooter,
        document: Document,
        context: DocxContext
    ) -> String {
        write(root: "w:hdr", paragraphs: header.paragraphs, document: document, context: context)
    }

    /// The footer part.
    public static func footer(
        _ footer: HeaderFooter,
        document: Document,
        context: DocxContext
    ) -> String {
        write(root: "w:ftr", paragraphs: footer.paragraphs, document: document, context: context)
    }

    /// The part of a header or a footer.
    private static func write(
        root: String,
        paragraphs: [Paragraph],
        document: Document,
        context: DocxContext
    ) -> String {
        var writer = XmlWriter()
        writer.begin(root, [("xmlns:w", DocxNamespaces.word),
                            ("xmlns:r", DocxNamespaces.officeDocumentRelationships)])
        if paragraphs.isEmpty {
            writer.begin("w:p")
            writer.end()
        }
        for paragraph in paragraphs {
            var properties = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
            if let styleID = paragraph.properties.styleID, let style = document.styles[styleID] {
                properties.add("w:pStyle", "<w:pStyle w:val=\"\(DocxStyleParts.styleIdentifier(of: style))\"/>")
            }
            if let props = document.paraProps[paragraph.properties.paraProps.id] {
                DocxRunWriter.addParagraphProperties(&properties, props, document)
            }
            writer.begin("w:p")
            if !properties.isEmpty {
                writer.writeRaw(properties.xml)
            }
            for inline in paragraph.inlines {
                DocxInlineWriter.write(&writer, inline, document: document, context: context)
            }
            writer.end()
        }
        writer.end()
        return writer.wrapRoot(root, [])
    }
}
