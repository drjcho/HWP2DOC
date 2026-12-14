// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The parts of a section that are not the flow of its body. Section 9.
///
/// A header and a footer are laid out in the margin bands of every page of
/// their section, the notes of the section are printed at the end of it, and
/// a section with several columns is laid out as one column.

/// The header and the footer of a section, laid out.
struct SectionFurniture {
    /// The paragraphs of the header, laid out.
    var header: [LaidOutParagraph]
    /// The paragraphs of the footer, laid out.
    var footer: [LaidOutParagraph]
    /// The notes of the section, as a numbered list.
    var notes: [LaidOutParagraph]

    init(
        header: [LaidOutParagraph] = [],
        footer: [LaidOutParagraph] = [],
        notes: [LaidOutParagraph] = []
    ) {
        self.header = header
        self.footer = footer
        self.notes = notes
    }
}

/// Gathers the parts of a section that are not its body.
struct SectionFurnitureBuilder {
    /// The shaper the text is shaped with.
    var shaper: TextShaper
    /// The document the section belongs to.
    var document: Document
    /// The width the furniture may take.
    var width: Double

    init(shaper: TextShaper, document: Document, width: Double) {
        self.shaper = shaper
        self.document = document
        self.width = width
    }

    /// The header, the footer and the notes of a section.
    ///
    /// - Parameters:
    ///   - section: the section the furniture belongs to.
    ///   - warnings: the warnings the gathering produced.
    /// - Returns: the furniture of the section.
    func build(for section: Section, warnings: inout [String]) -> SectionFurniture {
        let layout = ParagraphLayout(shaper: shaper)

        var header: [LaidOutParagraph] = []
        for part in section.headers {
            for paragraph in part.paragraphs {
                header.append(layout.layout(paragraph: paragraph, width: width))
            }
        }

        var footer: [LaidOutParagraph] = []
        for part in section.footers {
            for paragraph in part.paragraphs {
                footer.append(layout.layout(paragraph: paragraph, width: width))
            }
        }

        var notes: [LaidOutParagraph] = []
        let collected = collectNotes(of: section)
        if !collected.isEmpty {
            warnings.append("The footnotes and the endnotes of the section are printed as a numbered list at the end of the section.")
            for note in collected {
                notes.append(
                    layout.layout(
                        paragraph: paragraph("\(note.number). \(note.text)"),
                        width: width
                    )
                )
            }
        }

        if section.columns.count > 1 {
            warnings.append("The section has \(section.columns.count) columns, so it is laid out as one column.")
        }

        return SectionFurniture(header: header, footer: footer, notes: notes)
    }

    /// The footnotes and the endnotes of a section, in the order they come.
    ///
    /// The two kinds of notes are in one list, so the numbers of the list
    /// run on.
    private func collectNotes(of section: Section) -> [(number: Int, text: String)] {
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

    /// A paragraph with one run of text, for the list of the notes.
    private func paragraph(_ text: String) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: "", .latin: ""]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 200
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }
}
