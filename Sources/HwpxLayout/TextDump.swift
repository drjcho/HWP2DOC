// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The text the engine drew. Section 15, the PDF text check.
///
/// The check of the specification compares the text the engine drew with the
/// text of the document. The dump of the drawn text is what the engine
/// knows: the text of every page, in the order the pages are in, without
/// the page numbers and without the header rows that a table repeats on
/// every continuation page.
///
/// The page numbers and the repeated header rows are left out, because the
/// text of the document does not hold them: a number is written by the
/// engine and a repeated header row is a row of the document that the
/// engine draws twice.
enum TextDump {
    /// The text of every page, in the order of the pages.
    ///
    /// - Parameters:
    ///   - pages: the pages the engine laid out.
    /// - Returns: the text of every page.
    static func pages(_ pages: [Page]) -> [String] {
        pages.map { page in
            text(of: page)
        }
    }

    /// The text of one page.
    ///
    /// The text of the body of the page is the text of its paragraphs and
    /// of its tables. The number of the page, the header and the footer of
    /// the section are not part of the text of the document.
    static func text(of page: Page) -> String {
        var parts: [String] = []
        for item in page.content {
            switch item {
            case .paragraph(let fragment):
                parts.append(drawnText(of: fragment))
            case .table(let fragment):
                parts.append(drawnTableText(fragment))
            case .box:
                // A box holds no text of the document: a picture holds an
                // image and the box that stands in for an object the engine
                // cannot draw holds the name of the element, and neither is
                // text of the document.
                break
            case .separator:
                break
            }
        }
        return parts.joined()
    }

    /// The text of a piece of a paragraph.
    private static func drawnText(of fragment: ParagraphFragment) -> String {
        fragment.lines
            .flatMap { $0.runs }
            .map { $0.run.text }
            .joined()
    }

    /// The text of a piece of a table.
    ///
    /// The rows that the table repeats at the top of a continuation page
    /// are left out: the text of the document holds the row once, and the
    /// engine draws the row again on every continuation page. The fragment
    /// keeps the repeated rows apart from the rows of the piece, so the
    /// dump walks the rows of the piece only.
    private static func drawnTableText(_ fragment: TableFragment) -> String {
        var parts: [String] = []
        for row in fragment.rows {
            for cell in row.cells {
                for paragraph in cell.paragraphs {
                    parts.append(drawnText(of: paragraph))
                }
            }
        }
        return parts.joined()
    }

    /// The text of a piece of a paragraph that is in a cell.
    private static func drawnText(of paragraph: LaidOutParagraph) -> String {
        paragraph.lines
            .flatMap { $0.runs }
            .map { $0.run.text }
            .joined()
    }

    /// The text of the source document, without the text of the memos.
    ///
    /// The memos are notes for the author of the document, and they are
    /// not part of the document itself, so the text of the document leaves
    /// them out. Every other text of the document is in the dump, in the
    /// order the engine draws it: the flow of the body of a section first,
    /// then the notes of the section at the end of it.
    ///
    /// - Parameters:
    ///   - document: the document that was written.
    /// - Returns: the text of the document.
    static func sourceText(of document: Document) -> String {
        var parts: [String] = []
        for section in document.sections {
            for block in section.blocks {
                switch block {
                case .paragraph(let paragraph):
                    parts.append(sourceText(of: paragraph))
                case .table(let table):
                    parts.append(sourceText(of: table))
                case .picture:
                    // A picture holds no text.
                    break
                case .separator:
                    break
                }
            }
            // The notes of a section are printed as a numbered list at the
            // end of the section, in the order they come.
            for note in notes(of: section) {
                parts.append("\(note.number). \(note.text)")
            }
        }
        return parts.joined()
    }

    /// The footnotes and the endnotes of a section, in the order they come.
    ///
    /// The two kinds of notes are in one list. The number of a note is the
    /// number the document gives it. The engine gathers the notes the same
    /// way and prints each of them as a numbered list at the end of the
    /// section.
    private static func notes(of section: Section) -> [(number: Int, text: String)] {
        var result: [(number: Int, text: String)] = []
        for block in section.blocks {
            guard case .paragraph(let paragraph) = block else { continue }
            for inline in paragraph.inlines {
                switch inline {
                case .footnote(let note):
                    result.append((note.number, note.text))
                case .endnote(let note):
                    result.append((note.number, note.text))
                default:
                    break
                }
            }
        }
        return result
    }

    /// The text of a paragraph of the source document.
    ///
    /// The text of an inline that is not text is left out: a memo is a
    /// note for the author of the document, and an object the engine
    /// cannot draw is not text either. The text of a hyperlink and the text
    /// of a field are text of the document, and the engine draws both.
    private static func sourceText(of paragraph: Paragraph) -> String {
        var parts: [String] = []
        for inline in paragraph.inlines {
            switch inline {
            case .text(let run):
                parts.append(run.text)
            case .hyperlink(let link):
                parts.append(link.text)
            case .field(let field):
                parts.append(field.text)
            case .group(let group):
                let inner = Paragraph(properties: paragraph.properties, inlines: group)
                parts.append(sourceText(of: inner))
            default:
                break
            }
        }
        return parts.joined()
    }

    /// The text of a table of the source document.
    ///
    /// The caption of the table is part of the text of the document, so it
    /// is in the dump. The header rows of the table are part of the text of
    /// the document too, so they are in the dump once.
    private static func sourceText(of table: Table) -> String {
        var parts: [String] = []
        for caption in table.captions[.top] ?? [] {
            parts.append(sourceText(of: caption))
        }
        for cell in table.cells {
            for paragraph in cell.paragraphs {
                parts.append(sourceText(of: paragraph))
            }
        }
        for caption in table.captions[.bottom] ?? [] {
            parts.append(sourceText(of: caption))
        }
        return parts.joined()
    }
}
