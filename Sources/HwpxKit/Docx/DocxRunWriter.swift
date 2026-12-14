// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The run and paragraph mapping of the DOCX writer. Section 7.
public enum DocxRunWriter {
    /// The colour of the text, as the six digits Word writes.
    public static func color(_ value: Int) -> String {
        String(format: "%06X", value & 0xFFFFFF)
    }

    /// The fill of a shade or a highlight, as the six digits Word writes.
    public static func fill(_ value: Int) -> String {
        String(format: "%06X", value & 0xFFFFFF)
    }

    /// Adds the character properties to a run properties element.
    ///
    /// Section 7: the size is `height / 50` half points, the width is the
    /// ratio clamped to 1 through 600, the letter spacing is
    /// `height * pct / 500` twips, the shade is `w:shd w:fill` and never
    /// `w:highlight`.
    public static func addRunProperties(
        _ properties: inout DocxProperties,
        _ props: CharProps,
        _ document: Document,
        _ context: DocxContext,
        text: String? = nil
    ) -> String? {
        // The fonts of the scripts become the fonts of Word: the latin face
        // is the ascii and the hAnsi font, the east asian face is the east
        // Asia font. One attribute each, because Word rejects a repeat.
        //
        // The document names a font by its identifier, and Word names a
        // font by its name, so the name is taken from the header part of the
        // document first.
        var latin: String?
        var eastAsia: String?
        var sourceLatin: String?
        var sourceEastAsia: String?
        let weight: FontMap.Weight = props.bold ? .bold : .regular
        for script in Script.allCases {
            guard let identifier = props.fonts[script], !identifier.isEmpty else { continue }
            guard let name = document.fontName(forScript: script, identifier: identifier) else { continue }
            switch script {
            case .latin, .other, .symbol:
                if latin == nil {
                    latin = context.fontName(name, weight: weight)
                    sourceLatin = name
                }
            case .hangul, .hanja, .japanese:
                if eastAsia == nil {
                    eastAsia = context.fontName(name, weight: weight)
                    sourceEastAsia = name
                }
            case .user:
                break
            }
        }
        // The schema of `w:rFonts` carries the four names of the faces as
        // attributes of the element. A `w:rFonts` with children is not the
        // element of the schema, so Word reads no font name from it.
        var fonts = DocxProperties(name: "w:rFonts", order: ["w:ascii", "w:hAnsi", "w:eastAsia", "w:cs"])
        if let latin {
            fonts.attribute("w:ascii", XmlWriter.escapeAttribute(latin))
            fonts.attribute("w:hAnsi", XmlWriter.escapeAttribute(latin))
        }
        if let eastAsia {
            fonts.attribute("w:eastAsia", XmlWriter.escapeAttribute(eastAsia))
        }
        if !fonts.isEmpty {
            properties.add("w:rFonts", fonts.xml)
        }
        // A run says it is not bold or italic too: the properties of an HWP
        // run are complete, and the paragraph style must not show through.
        properties.add("w:b", props.bold ? "<w:b/>" : "<w:b w:val=\"0\"/>")
        properties.add("w:i", props.italic ? "<w:i/>" : "<w:i w:val=\"0\"/>")
        if props.strikeout {
            properties.add("w:strike", "<w:strike/>")
        }
        if props.outline {
            properties.add("w:outline", "<w:outline/>")
        }
        if props.shadow {
            properties.add("w:shadow", "<w:shadow/>")
        }
        properties.add("w:color", "<w:color w:val=\"\(color(props.textColor))\"/>")
        var warning: String?
        // HWP spaces letters by a share of each letter's width; Word adds
        // the same amount to every letter. The fixed layout folds the
        // spacing into the width of the letters instead.
        if context.layoutRun == nil || text == nil, let spacing = letterSpacing(props, warning: &warning) {
            properties.add("w:spacing", "<w:spacing w:val=\"\(spacing)\"/>")
        }
        var width = characterWidth(props, warning: &warning)
        if let layout = context.layoutRun, let text {
            // The fixed layout: the run takes the width the document's font
            // gives it, and sits at the top of its line as the editor drew it.
            let asciiOnly = text.unicodeScalars.allSatisfy { $0.value < 0x80 }
            let source = asciiOnly ? (sourceLatin ?? sourceEastAsia) : (sourceEastAsia ?? sourceLatin)
            let written = asciiOnly ? (latin ?? eastAsia) : (eastAsia ?? latin)
            var factor = compensation(text: text, source: source, written: written) * layout.fit * spacingFactor(props)
            if context.spacesAmongHangul, text.allSatisfy({ $0 == " " }),
               (written ?? "").lowercased().replacingOccurrences(of: " ", with: "") == "notosanskr" {
                // Measured: LibreOffice draws such a space at 0.275 of the
                // size where the font gives 0.224.
                factor *= 0.224 / 0.275
            }
            if abs(factor - 1) > 0.01 {
                let scaled = Int((Double(width ?? 100) * factor).rounded())
                width = min(600, max(1, scaled))
            }
            let size = Double(props.height) / 100
            let raise = DocxFontMetrics.raise(pitch: Double(layout.linePitch) / 100, size: size)
            // Word draws a lowered first run of a document wrongly, so text
            // is only ever raised.
            if raise > 0 {
                properties.add("w:position", "<w:position w:val=\"\(raise)\"/>")
            }
        }
        if let width, width != 100 {
            properties.add("w:w", "<w:w w:val=\"\(width)\"/>")
        }
        let size = DocxUnits.halfPoints(fromHeight: props.height)
        properties.add("w:sz", "<w:sz w:val=\"\(max(1, size))\"/>")
        properties.add("w:szCs", "<w:szCs w:val=\"\(max(1, size))\"/>")
        if let shade = props.shadeColor {
            // Section 7: the shade is a fill, never a highlight. A highlight
            // in Word paints the page, a fill paints the text background.
            properties.add("w:shd", "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(fill(shade))\"/>")
        }
        if props.underlineType != "NONE", !props.underlineType.isEmpty {
            let kind = underlineKind(props.underlineType)
            var underline = "<w:u"
            if kind != "none" {
                underline += " w:val=\"\(kind)\""
            }
            if props.underlineColor != 0 {
                underline += " w:color=\"\(color(props.underlineColor))\""
            }
            underline += "/>"
            properties.add("w:u", underline)
        }
        if props.verticalAlign == 1 {
            properties.add("w:vertAlign", "<w:vertAlign w:val=\"superscript\"/>")
        } else if props.verticalAlign == 2 {
            properties.add("w:vertAlign", "<w:vertAlign w:val=\"subscript\"/>")
        }
        return warning
    }

    /// The letter spacing of the run, in twips.
    ///
    /// The value of the hangul script wins when the scripts differ, because
    /// the text of a Korean document is hangul.
    /// The share of its width a letter keeps with the letter spacing of
    /// HWP.
    static func spacingFactor(_ props: CharProps) -> Double {
        let percent = props.spacings[.hangul] ?? props.spacings[.latin] ?? props.spacings.values.first ?? 0
        return max(0.1, 1 + Double(percent) / 100)
    }

    private static func letterSpacing(_ props: CharProps, warning: inout String?) -> Int? {
        let percent = props.spacings[.hangul] ?? props.spacings[.latin] ?? props.spacings.values.first
        guard let percent, percent != 0 else { return nil }
        if props.spacings[.hangul] != nil, props.spacings[.latin] != nil,
           props.spacings[.hangul] != props.spacings[.latin] {
            warning = "the letter spacing of the scripts differs and the hangul value is used"
        }
        return DocxUnits.letterSpacingTwips(height: props.height, percent: percent)
    }

    /// The character width of the run, in percent.
    ///
    /// The value of the hangul script wins when the scripts differ.
    /// The ratio of the width the document's font gives a text to the width
    /// the written font gives it, when the writer knows both fonts.
    static func compensation(text: String, source: String?, written: String?) -> Double {
        guard let source, let written,
              let from = DocxFontMetrics.source(source),
              let to = DocxFontMetrics.substitute(written) else { return 1.0 }
        let target = DocxFontMetrics.width(of: text, in: from)
        let natural = DocxFontMetrics.width(of: text, in: to)
        guard natural > 0 else { return 1.0 }
        return target / natural
    }

    /// The font Word draws a run with, and how far the fixed layout raises
    /// the run in a line of `pitch` HWP units, in half points.
    static func layoutMark(_ run: Run, document: Document, context: DocxContext, pitch: Int) -> (font: String?, raise: Int) {
        let props = document.charProps[run.charProps.id] ?? run.charProps
        let weight: FontMap.Weight = props.bold ? .bold : .regular
        var source: String?
        for script in [Script.hangul, .latin] {
            if let identifier = props.fonts[script], let name = document.fontName(forScript: script, identifier: identifier) {
                source = name
                break
            }
        }
        let written = source.flatMap { context.fontName($0, weight: weight) }
        let size = Double(props.height) / 100
        return (written, DocxFontMetrics.raise(pitch: Double(pitch) / 100, size: size))
    }

    /// The width of a run as Word draws it in the fixed layout, before the
    /// fit of the line, in HWPUNIT.
    static func layoutWidth(_ run: Run, document: Document, context: DocxContext) -> Double {
        let props = document.charProps[run.charProps.id] ?? run.charProps
        let weight: FontMap.Weight = props.bold ? .bold : .regular
        let asciiOnly = run.text.unicodeScalars.allSatisfy { $0.value < 0x80 }
        let scripts: [Script] = asciiOnly ? [.latin, .hangul] : [.hangul, .latin]
        var source: String?
        for script in scripts {
            if let identifier = props.fonts[script], let name = document.fontName(forScript: script, identifier: identifier) {
                source = name
                break
            }
        }
        let written = source.flatMap { context.fontName($0, weight: weight) }
        let ratio = Double(props.ratios[.hangul] ?? props.ratios[.latin] ?? 100) / 100
        let factor = compensation(text: run.text, source: source, written: written) * spacingFactor(props)
        let widths = written.flatMap { DocxFontMetrics.substitute($0) }
            ?? DocxFontMetrics.Widths(hangul: 1.0, space: 0.3, latin: 0.55, punctuation: 0.3)
        return DocxFontMetrics.width(of: run.text, in: widths) * Double(props.height) * ratio * factor
    }

    private static func characterWidth(_ props: CharProps, warning: inout String?) -> Int? {
        let ratio = props.ratios[.hangul] ?? props.ratios[.latin] ?? props.ratios.values.first
        guard let ratio, ratio != 100 else { return nil }
        if props.ratios[.hangul] != nil, props.ratios[.latin] != nil,
           props.ratios[.hangul] != props.ratios[.latin] {
            warning = "the character width of the scripts differs and the hangul value is used"
        }
        return DocxUnits.widthPercent(fromRatio: ratio)
    }

    /// The underline kind Word writes for the underline type of the format.
    private static func underlineKind(_ type: String) -> String {
        switch type {
        case "UNDERLINE": return "single"
        case "BOLD": return "bold"
        case "DASH": return "dash"
        case "DOTTED": return "dotted"
        case "WAVE": return "wave"
        case "NONE": return "none"
        default: return "single"
        }
    }

    /// Adds the paragraph properties to a paragraph properties element.
    ///
    /// Section 7: the line spacing is `maxHeightInParagraph * pct / 500`
    /// twips, the spacing before and after is `height * pct / 500` twips and
    /// the alignment comes from the paragraph properties.
    public static func addParagraphProperties(
        _ properties: inout DocxProperties,
        _ props: ParaProps,
        _ document: Document,
        inlines: [Inline] = []
    ) {
        if let base = document.firstParaProps {
            if props.autoSpaceLatin != base.autoSpaceLatin {
                properties.add("w:autoSpaceDE", "<w:autoSpaceDE w:val=\"\(props.autoSpaceLatin ? 1 : 0)\"/>")
            }
            if props.autoSpaceDigits != base.autoSpaceDigits {
                properties.add("w:autoSpaceDN", "<w:autoSpaceDN w:val=\"\(props.autoSpaceDigits ? 1 : 0)\"/>")
            }
        }
        if let alignment = alignment(props.alignment) {
            properties.add("w:jc", "<w:jc w:val=\"\(alignment)\"/>")
        }
        // The line spacing and the space around the paragraph live in the
        // same element, because the schema allows one element of that name.
        properties.add("w:spacing", spacing(props, document, inlines: inlines))
        if let indent = indent(props) {
            properties.add("w:ind", indent)
        }
        if let tabs = tabStops(props, document) {
            properties.add("w:tabs", tabs)
        }
        if props.pageBreakBefore {
            properties.add("w:pageBreakBefore", "<w:pageBreakBefore/>")
        }
        if props.keepWithNext {
            properties.add("w:keepNext", "<w:keepNext/>")
        }
        if props.keepLines {
            properties.add("w:keepLines", "<w:keepLines/>")
        }
        if !props.widowControl {
            properties.add("w:widowControl", "<w:widowControl w:val=\"0\"/>")
        }
        if props.breakSetting.contains("BREAK_WORD") {
            // The break setting of the format asks for a word to stay
            // whole, and Word does that when the word wrap is off.
            properties.add("w:wordWrap", "<w:wordWrap w:val=\"0\"/>")
        }
    }

    /// The alignment Word writes for the alignment of the format.
    private static func alignment(_ value: TextAlignment) -> String? {
        switch value {
        case .justify: return "both"
        case .left: return "left"
        case .right: return "right"
        case .center: return "center"
        case .distribute: return "distribute"
        }
    }

    /// The attributes of the line spacing of the paragraph.
    ///
    /// A percent spacing is a percent of the tallest character of the
    /// paragraph, so it is `maxHeightInParagraph * pct / 500` twips. The
    /// other rules carry a length, which is `hwp / 5` twips.
    private static func lineSpacingAttributes(_ props: ParaProps, _ document: Document, inlines: [Inline]) -> String? {
        let value = props.lineSpacingValue
        switch props.lineSpacingType {
        case .percent:
            // The percent spacing is a percent of the tallest character of
            // the paragraph. A paragraph that holds a picture or a table
            // gets the `atLeast` rule, because the exact rule clips the
            // object to the height of the line.
            guard value != 0 else { return nil }
            let height = maxHeight(of: props, document, inlines: inlines)
            let twips = DocxUnits.lineSpacingTwips(maxHeight: height, percent: value)
            let rule = holdsObject(inlines) ? "atLeast" : "exact"
            return "w:line=\"\(max(1, twips))\" w:lineRule=\"\(rule)\""
        case .fixed:
            return "w:line=\"\(max(1, DocxUnits.twips(fromHwp: value)))\" w:lineRule=\"exact\""
        case .onlyInFixed:
            return "w:line=\"\(max(1, DocxUnits.twips(fromHwp: value)))\" w:lineRule=\"exact\""
        case .betweenFontLines, .betweenFontLinesAtLeast:
            return "w:line=\"\(max(1, DocxUnits.twips(fromHwp: value)))\" w:lineRule=\"atLeast\""
        case .betweenFontLinesWithExtra:
            // The spacing between the lines is the size of the font plus
            // the value, and the rule is exact. The height of the tallest
            // character is in 1/100 pt and the value is in HWP units, and
            // one hundred HWP units are one point, so both become twips with
            // the `hwp / 5` rule of section 7.
            let height = maxHeight(of: props, document, inlines: inlines)
            let twips = DocxUnits.twips(fromHwp: value) + DocxUnits.twips(fromHwp: height)
            return "w:line=\"\(max(1, twips))\" w:lineRule=\"exact\""
        case .inheritFromLinkedStyle:
            return nil
        }
    }

    /// Whether the paragraph holds a picture or a table.
    ///
    /// Section 7 asks for the `atLeast` rule for a percent line spacing of
    /// such a paragraph, because the exact rule clips the object.
    private static func holdsObject(_ inlines: [Inline]) -> Bool {
        for inline in inlines {
            switch inline {
            case .picture, .table:
                return true
            case .group(let items):
                if holdsObject(items) { return true }
            default:
                break
            }
        }
        return false
    }

    /// The tallest character of the paragraph, in 1/100 pt.
    ///
    /// The line spacing of a percent spacing is a percent of the tallest
    /// character of the paragraph, so the writer looks at the runs of the
    /// paragraph and not at the whole document. A paragraph with no run of
    /// its own keeps the height of the document.
    private static func maxHeight(of props: ParaProps, _ document: Document, inlines: [Inline]) -> Int {
        var height = 0
        for inline in inlines {
            switch inline {
            case .text(let run):
                let charProps = document.charProps[run.charProps.id] ?? run.charProps
                height = max(height, charProps.height)
            case .group(let items):
                height = max(height, maxHeight(of: props, document, inlines: items))
            default:
                break
            }
        }
        // A paragraph without text takes the base size of ten points. The
        // tallest character of the whole document is not a fair guess: one
        // title would stretch every empty line.
        if height == 0 { height = 1000 }
        return height
    }

    /// The spacing of the paragraph.
    ///
    /// The line spacing and the space around the paragraph live in one
    /// element. The space of the format is in HWP units and the space of
    /// WordprocessingML is in twips, so the value is the space of the
    /// format with the `hwp / 5` rule of section 7.
    private static func spacing(_ props: ParaProps, _ document: Document, inlines: [Inline]) -> String {
        let line = lineSpacingAttributes(props, document, inlines: inlines)
        let before = DocxUnits.twips(fromHwp: props.spaceBefore)
        let after = DocxUnits.twips(fromHwp: props.spaceAfter)
        // The space around the paragraph is always written, zero included:
        // the properties of an HWP paragraph are complete, and a missing
        // value would let the space of the paragraph style through.
        var out = "<w:spacing"
        if let line {
            out += " " + line
        }
        out += " w:before=\"\(before)\" w:after=\"\(after)\""
        out += "/>"
        return out
    }

    /// The tab stops of the paragraph.
    ///
    /// The positions of the format are in HWP units, so they become twips.
    private static func tabStops(_ props: ParaProps, _ document: Document) -> String? {
        guard let id = props.tabDefID, let definition = document.tabDefs[id], !definition.positions.isEmpty else {
            return nil
        }
        // Word refuses a document with a tab stop past 22 inches, which is
        // 31680 twips, so a stop past that is left out. No page is that wide.
        // A stop at zero does nothing, a repeated stop is an error to Word,
        // and Word takes 64 stops at most.
        let stops = Array(Set(
            definition.positions
                .map { DocxUnits.twips(fromHwp: $0) }
                .filter { $0 > 0 && $0 <= 31680 }
        )).sorted().prefix(64)
        guard !stops.isEmpty else { return nil }
        var out = "<w:tabs>"
        for twips in stops {
            out += "<w:tab w:val=\"left\" w:pos=\"\(twips)\"/>"
        }
        out += "</w:tabs>"
        return out
    }

    /// The indent of the paragraph.
    ///
    /// The indents are the clamped ones: the first line of a paragraph may
    /// not start left of its left indent, so the first line indent is
    /// limited to the left indent. The DOCX writer writes the same values
    /// the PDF draws with, so Word breaks the lines of the paragraph the
    /// same way the PDF breaks them.
    private static func indent(_ props: ParaProps) -> String? {
        let indents = props.clampedIndents
        let left = DocxUnits.twips(fromHwp: indents.left - props.slackLeft)
        let right = DocxUnits.twips(fromHwp: indents.right - props.slackRight)
        let first = DocxUnits.twips(fromHwp: indents.first)
        // The indents are written even when they are zero: the properties
        // of an HWP paragraph are complete, and the indent of the paragraph
        // style must not show through.
        var out = "<w:ind w:left=\"\(left)\" w:right=\"\(right)\""
        if first >= 0 {
            out += " w:firstLine=\"\(first)\""
        } else {
            out += " w:hanging=\"\(-first)\""
        }
        out += "/>"
        return out
    }
}
