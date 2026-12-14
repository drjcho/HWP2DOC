// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Writes the body of the document. Section 8.
///
/// Every piece of document text goes through the escaper, so the output can
/// never carry markup the document brought in.
extension HtmlWriter {
    /// Writes the blocks of a section.
    func blocks(_ blocks: [Block], counter: inout HtmlCounter) -> String {
        var out = ""
        for block in blocks {
            switch block {
            case .paragraph(let paragraph):
                out += self.paragraph(paragraph, counter: &counter)
            case .table(let table):
                out += self.table(table, counter: &counter)
            case .picture(let picture):
                out += self.picture(picture)
                counter.counts.pictures += 1
            case .separator:
                out += "<hr class=\"separator\" />\n"
            }
        }
        return out
    }

    /// Writes a list of paragraphs.
    func paragraphs(_ paragraphs: [Paragraph], counter: inout HtmlCounter) -> String {
        var out = ""
        for paragraph in paragraphs {
            out += self.paragraph(paragraph, counter: &counter)
        }
        return out
    }

    /// Writes one paragraph.
    ///
    /// A table cannot sit inside a paragraph in HTML, so a paragraph that
    /// holds one is split: the text before the table goes in a paragraph,
    /// the table stands on its own, and the text after it goes in another
    /// paragraph that carries the same properties.
    func paragraph(_ paragraph: Paragraph, counter: inout HtmlCounter) -> String {
        counter.visit(paragraph: paragraph)
        let properties = paragraph.properties
        var attributes = "class=\"p\(properties.paraProps.id)\""
        if properties.paraProps.pageBreakBefore {
            attributes += " style=\"break-before: page\""
        }
        if let styleID = properties.styleID, styleID != 0 {
            attributes += " data-style=\"\(styleID)\""
        }

        var out = ""
        var run: [Inline] = []
        for inline in paragraph.inlines {
            if HtmlWriter.isBlockLevel(inline) {
                if !run.isEmpty {
                    out += "<p \(attributes)>\(self.inlines(run, counter: &counter))</p>\n"
                    run = []
                }
                out += self.inline(inline, counter: &counter)
                continue
            }
            run.append(inline)
        }
        if !run.isEmpty {
            out += "<p \(attributes)>\(self.inlines(run, counter: &counter))</p>\n"
        }
        return out
    }

    /// Whether an item stands on its own line.
    ///
    /// A table and a memo are blocks in HTML, and a paragraph cannot hold
    /// one, so they are written outside the paragraph.
    static func isBlockLevel(_ inline: Inline) -> Bool {
        switch inline {
        case .table, .memo:
            return true
        default:
            return false
        }
    }

    /// Writes the items inside a paragraph.
    func inlines(_ inlines: [Inline], counter: inout HtmlCounter) -> String {
        var out = ""
        for inline in inlines {
            out += self.inline(inline, counter: &counter)
        }
        return out
    }

    /// Writes one item inside a paragraph.
    func inline(_ inline: Inline, counter: inout HtmlCounter) -> String {
        switch inline {
        case .text(let run):
            counter.visit(inline: inline)
            return self.run(run)
        case .tab:
            return "<span class=\"tab\">\t</span>"
        case .lineBreak:
            return "<br />\n"
        case .footnote(let footnote):
            counter.visit(inline: inline)
            return "<span class=\"footnote\" data-number=\"\(footnote.number)\">\(HtmlEscaper.escape(footnote.text))</span>"
        case .endnote(let endnote):
            counter.visit(inline: inline)
            return "<span class=\"endnote\" data-number=\"\(endnote.number)\">\(HtmlEscaper.escape(endnote.text))</span>"
        case .memo(let memo):
            counter.visit(inline: inline)
            return self.memo(memo)
        case .hyperlink(let link):
            counter.visit(inline: inline)
            return self.hyperlink(link)
        case .picture(let picture):
            counter.visit(inline: inline)
            return self.picture(picture)
        case .table(let table):
            counter.visit(inline: inline)
            return self.table(table, counter: &counter)
        case .bullet(let bullet):
            counter.visit(inline: inline)
            var text = HtmlEscaper.escape(bullet.text)
            if let codePoint = bullet.codePoint,
               let scalar = UnicodeScalar(codePoint) {
                text = "\(String(Character(scalar))) \(text)"
            }
            return "<span class=\"bullet\">\(text)</span>"
        case .field(let field):
            counter.visit(inline: inline)
            return "<span class=\"field\" data-kind=\"\(HtmlEscaper.attribute(field.kind))\">\(HtmlEscaper.escape(field.text))</span>"
        case .unsupported(let object):
            counter.visit(inline: inline)
            return "<span class=\"unsupported\" data-element=\"\(HtmlEscaper.attribute(object.elementName))\">\(HtmlEscaper.escape(object.text))</span>"
        case .group(let items):
            return self.inlines(items, counter: &counter)
        }
    }

    /// Writes a run of text.
    ///
    /// A highlight becomes a background colour on a span. A character width
    /// other than 100 percent becomes a horizontal scale, and a letter spacing
    /// other than zero becomes a letter spacing.
    ///
    /// The character width and the letter spacing live on the character
    /// properties of the run, because that is where the reader puts them.
    /// The hangul value wins when the scripts differ, because the text of a
    /// Korean document is hangul.
    func run(_ run: Run) -> String {
        let text = HtmlEscaper.escape(run.text)
        guard !text.isEmpty else { return "" }

        var attributes = "class=\"c\(run.charProps.id)\""
        var inlineStyles: [String] = []

        if let shade = run.charProps.shadeColor {
            let color = "#\(String(format: "%06X", shade & 0xFFFFFF))"
            inlineStyles.append("background-color: \(color)")
        }

        let ratio = Self.characterWidth(run.charProps.ratios)
        if ratio != 100 {
            inlineStyles.append("display: inline-block")
            inlineStyles.append("transform: scaleX(\(String(format: "%.4g", Double(ratio) / 100.0)))")
        }
        let spacing = Self.letterSpacing(run.charProps.spacings)
        if spacing != 0 {
            inlineStyles.append("letter-spacing: \(String(format: "%.4g", Double(spacing) / 100.0))em")
        }
        if !inlineStyles.isEmpty {
            attributes += " style=\"\(inlineStyles.joined(separator: "; "))\""
        }

        return "<span \(attributes)>\(text)</span>"
    }

    /// The character width of a run, in percent.
    ///
    /// The value of the hangul script wins when the scripts differ, because
    /// the text of a Korean document is hangul. A run without a width has
    /// the width of 100 percent.
    static func characterWidth(_ ratios: [Script: Int]) -> Int {
        ratios[.hangul] ?? ratios[.latin] ?? ratios.values.first ?? 100
    }

    /// The letter spacing of a run, in percent of the font size.
    ///
    /// The value of the hangul script wins when the scripts differ. A run
    /// without a spacing has no spacing.
    static func letterSpacing(_ spacings: [Script: Int]) -> Int {
        spacings[.hangul] ?? spacings[.latin] ?? spacings.values.first ?? 0
    }

    /// Writes a memo. Section 8, memos become an aside after the paragraph.
    func memo(_ memo: Memo) -> String {
        var out = "<aside class=\"memo\">"
        out += "<span class=\"memo-author\">\(HtmlEscaper.escape(memo.author))</span>"
        if !memo.date.isEmpty {
            out += " <span class=\"memo-date\">\(HtmlEscaper.escape(memo.date))</span>"
        }
        if !memo.time.isEmpty {
            out += " <span class=\"memo-time\">\(HtmlEscaper.escape(memo.time))</span>"
        }
        out += "<mark class=\"memo-text\">\(HtmlEscaper.escape(memo.text))</mark>"
        out += "</aside>"
        return out
    }

    /// Writes a hyperlink.
    ///
    /// The target is untrusted, so it is written as text, never as a link the
    /// reader can follow, and never as a URL that points outside the file.
    func hyperlink(_ link: Hyperlink) -> String {
        return "<span class=\"hyperlink\">\(HtmlEscaper.escape(link.text))</span>"
    }

    /// Writes a picture as an image with a data URI.
    ///
    /// The bytes of the image travel inside the file, so the output stays
    /// self contained. A picture whose bytes are missing becomes a box that
    /// keeps its place on the page, so the reader sees that an image was
    /// there and not a blank space.
    func picture(_ picture: Picture) -> String {
        let width = picture.width.points
        let height = picture.height.points
        guard let uri = resolver?.dataURI(for: picture) else {
            var attributes = "class=\"picture-missing\""
            attributes += " data-binary=\"\(HtmlEscaper.attribute(picture.binaryID))\""
            if width > 0, height > 0 {
                attributes += " style=\"width: \(Int(width.rounded()))pt; height: \(Int(height.rounded()))pt\""
            }
            return "<span \(attributes)></span>"
        }
        var attributes = "src=\"\(uri)\""
        attributes += " alt=\"\""
        if width > 0, height > 0 {
            attributes += " width=\"\(Int(width.rounded()))\" height=\"\(Int(height.rounded()))\""
        }
        return "<img class=\"picture\" \(attributes) />"
    }
}
