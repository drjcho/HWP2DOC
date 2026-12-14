// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The self contained HTML writer. Section 8.
///
/// One HTML file per document: the CSS sits in a `style` element, the images
/// travel as base64 data URIs, and there is no script and no external
/// reference anywhere in the file. The input document is untrusted, so the
/// writer never emits a script, an event attribute or a URL that points
/// outside the file.
public struct HtmlWriter {
    /// The resolver that turns the images of the document into data URIs.
    public var resolver: HtmlImageResolver?

    /// The section whose page setup the writer uses.
    ///
    /// A table cannot be wider than the page it stands on, so the writer
    /// needs the page size and the margins of the section it writes.
    var firstSection: Section?

    public init(resolver: HtmlImageResolver? = nil) {
        self.resolver = resolver
    }

    /// Writes a document to one self contained HTML file.
    ///
    /// - Parameters:
    ///   - document: the document to write.
    ///   - report: the report the writer fills in with what it wrote.
    /// - Returns: the HTML text and the counts of what was written.
    @discardableResult
    public mutating func write(_ document: Document, report: inout ConversionReport) -> HtmlOutput {
        firstSection = document.sections.first
        resolver = HtmlImageResolver(binaries: document.binaries)
        var counter = HtmlCounter()
        var body = ""
        var sectionIndex = 0
        for section in document.sections {
            if sectionIndex > 0 {
                body += "<hr class=\"section-break\" />\n"
            }
            body += "<section class=\"section\">\n"
            for header in section.headers {
                body += "<header class=\"page-header\">\n"
                body += self.paragraphs(header.paragraphs, counter: &counter)
                body += "</header>\n"
            }
            body += self.blocks(section.blocks, counter: &counter)
            for footer in section.footers {
                body += "<footer class=\"page-footer\">\n"
                body += self.paragraphs(footer.paragraphs, counter: &counter)
                body += "</footer>\n"
            }
            body += "</section>\n"
            sectionIndex += 1
        }

        let styleSheet = HtmlStyleSheet(document: document)
        let html = """
        <!DOCTYPE html>
        <html lang="ko">
        <head>
        <meta charset="utf-8" />
        <title>\(HtmlEscaper.escape(document.metadata.title))</title>
        <style>
        \(styleSheet.css)
        </style>
        </head>
        <body>
        \(body)</body>
        </html>

        """

        report.writtenCounts = counter.counts
        report.checkCounts()
        return HtmlOutput(html: html, counts: counter.counts)
    }
}

/// Counts what the writer writes, in the same shape the reader counts.
struct HtmlCounter {
    var counts = ConversionReport.Counts()

    /// Counts a table and the paragraphs of its cells.
    ///
    /// The cells are counted here and their paragraphs are counted when the
    /// writer walks the rows, so each cell is visited once.
    mutating func countTable(_ table: Table) {
        counts.tables += 1
        counts.cells += table.cells.count
        for cell in table.cells {
            if cell.rowSpan > 1 || cell.columnSpan > 1 {
                counts.mergedCells += 1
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
    }

    /// Counts the items of a paragraph.
    ///
    /// The writer calls this once for the items of a paragraph. The items
    /// themselves are counted where they are written, so each one is counted
    /// once.
    mutating func visit(inlines: [Inline]) {
        for inline in inlines {
            visit(inline: inline)
        }
    }

    mutating func visit(inline: Inline) {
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
        case .table:
            break
        case .tab, .lineBreak:
            break
        case .group(let items):
            visit(inlines: items)
        }
    }
}
