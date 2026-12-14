// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads a Word document into the document model, so the HWPX writer can
/// write it as an HWPX file.
///
/// The model is the one the HWPX reader fills, so the reader of Word
/// resolves every format the way Word shows it: the defaults of the
/// document, then the styles, then the paragraph or the run itself. The
/// numbers of lists are written as the text Word shows in front of the
/// paragraph. Lengths become HWP units: a twip is five of them, a point a
/// hundred.
public enum DocxReader {
    public static func read(
        data: Data,
        limits: ZipLimits = .standard,
        report: inout ConversionReport
    ) throws -> Document {
        let zip: ZipReader
        do {
            zip = try ZipReader(data: data, limits: limits)
        } catch {
            throw HwpxError.malformedSection("the file is not a Word document: \(error)")
        }
        let importer = try DocxImport(zip: zip)
        let document = try importer.run()
        for note in importer.notes {
            report.add(severity: .warning, code: "docx.read", message: note, part: "word/document.xml")
        }
        return document
    }
}

final class DocxImport {
    let zip: ZipReader
    var notes: [String] = []

    // The parts of the package.
    private var documentRels: [String: String] = [:]
    private var styles: [String: DocxNode] = [:]
    private var defaultParagraphStyle: String?
    private var defaultTableStyle: String?
    private var runDefaults = DocxRunFormat()
    private var paraDefaults = DocxParaFormat()
    private var abstractNums: [String: DocxNode] = [:]
    private var nums: [String: (abstract: String, overrides: [Int: Int])] = [:]
    private var counters: [String: [Int: Int]] = [:]
    private var themeFonts: [String: String] = [:]
    private var footnotes: [String: String] = [:]
    private var comments: [String: Memo] = [:]
    private var defaultTab = 720
    /// The compatibility mode of Word: 15 for Word 2013 and later, less for
    /// a document of an older Word, which lays some things out the old way.
    private var compatibilityMode = 12

    // What the model gets.
    private var document = Document()
    private var fontIDs: [Script: [String: Int]] = [:]
    private var charKeys: [String: Int] = [:]
    private var paraKeys: [String: Int] = [:]
    private var borderKeys: [String: Int] = [:]
    private var tabKeys: [String: Int] = [:]
    private var imageCount = 0
    private var footnoteNumber = 0
    private var pendingPageBreak = false
    private var lastPartHoldsPageField = false
    private var pageFieldAlignment: String?
    private var pageFieldIndex: Int?
    /// The footer that became the page number, kept for its height.
    private var pageNumberParagraphs: [Paragraph] = []

    init(zip: ZipReader) throws {
        self.zip = zip
    }

    // MARK: - The parts

    private func part(_ path: String) -> DocxNode? {
        guard zip.entryNames.contains(path), let data = try? zip.data(forEntry: path) else { return nil }
        return try? DocxNode.parse(data)
    }

    private func relationships(of path: String) -> [String: String] {
        let folder = (path as NSString).deletingLastPathComponent
        let name = (path as NSString).lastPathComponent
        guard let root = part("\(folder)/_rels/\(name).rels")?.child("Relationships") else { return [:] }
        var result: [String: String] = [:]
        for rel in root.all("Relationship") {
            guard let id = rel.attr("Id"), let target = rel.attr("Target") else { continue }
            if rel.attr("TargetMode") == "External" {
                result[id] = target
            } else if target.hasPrefix("/") {
                result[id] = String(target.dropFirst())
            } else {
                result[id] = ((folder as NSString).appendingPathComponent(target) as NSString).standardizingPath
            }
        }
        return result
    }

    private func mainPartPath() -> String {
        if let root = part("_rels/.rels")?.child("Relationships") {
            for rel in root.all("Relationship") where rel.attr("Type")?.hasSuffix("/officeDocument") == true {
                if let target = rel.attr("Target") {
                    return target.hasPrefix("/") ? String(target.dropFirst()) : target
                }
            }
        }
        return "word/document.xml"
    }

    func run() throws -> Document {
        let mainPath = mainPartPath()
        let mainRoot: DocxNode
        do {
            mainRoot = try DocxNode.parse(try zip.data(forEntry: mainPath))
        } catch {
            throw HwpxError.malformedSection("the Word document could not be read: \(error)")
        }
        guard let main = mainRoot.child("document"), let body = main.child("body") else {
            throw HwpxError.malformedSection("the Word document has no body")
        }
        documentRels = relationships(of: mainPath)
        readTheme()
        readStyles()
        readNumbering()
        readSettings()
        readFootnotes()
        readComments()
        readCoreProperties()

        // The fonts every document has, so the identifiers start at zero.
        _ = fontID(for: resolvedFont(theme: nil, name: nil, eastAsia: true))

        // The body: a section ends at the properties of a paragraph that
        // carry a section, and the last section at the end of the body.
        var blocks: [Block] = []
        for item in body.children {
            switch item.name {
            case "p":
                blocks.append(contentsOf: paragraphBlocks(item))
                if let sectPr = item.child("pPr")?.child("sectPr") {
                    document.sections.append(section(sectPr, blocks: blocks))
                    blocks = []
                }
            case "tbl":
                blocks.append(contentsOf: tableBlocks(item))
            case "sdt":
                for child in item.child("sdtContent")?.children ?? [] {
                    if child.name == "p" { blocks.append(contentsOf: paragraphBlocks(child)) }
                    if child.name == "tbl" { blocks.append(contentsOf: tableBlocks(child)) }
                }
            case "sectPr":
                document.sections.append(section(item, blocks: blocks))
                blocks = []
            default:
                break
            }
        }
        if !blocks.isEmpty || document.sections.isEmpty {
            document.sections.append(section(nil, blocks: blocks))
        }
        return document
    }

    // MARK: - Theme, styles, numbering, settings

    private func readTheme() {
        guard let theme = part("word/theme/theme1.xml")?.descendant("fontScheme") else { return }
        for (key, node) in [("major", theme.child("majorFont")), ("minor", theme.child("minorFont"))] {
            guard let node else { continue }
            themeFonts[key + "Latin"] = node.child("latin")?.attr("typeface")
            var eastAsia = node.child("ea")?.attr("typeface") ?? ""
            for font in node.all("font") where font.attr("script") == "Hang" {
                eastAsia = font.attr("typeface") ?? eastAsia
            }
            themeFonts[key + "EastAsia"] = eastAsia
        }
    }

    private func readStyles() {
        guard let root = part("word/styles.xml")?.child("styles") else { return }
        if let defaults = root.child("docDefaults") {
            runDefaults.apply(defaults.child("rPrDefault")?.child("rPr"))
            paraDefaults.apply(defaults.child("pPrDefault")?.child("pPr"))
        }
        for style in root.all("style") {
            guard let id = style.attr("styleId") else { continue }
            styles[id] = style
            if style.attr("default") == "1" || style.attr("default") == "true" {
                if style.attr("type") == "paragraph" { defaultParagraphStyle = id }
                if style.attr("type") == "table" { defaultTableStyle = id }
            }
        }
    }

    /// The chain of a style, from the root down to the style itself.
    private func styleChain(_ id: String?) -> [DocxNode] {
        var chain: [DocxNode] = []
        var current = id
        var seen = Set<String>()
        while let name = current, let style = styles[name], seen.insert(name).inserted {
            chain.insert(style, at: 0)
            current = style.child("basedOn")?.attr("val")
        }
        return chain
    }

    private func readNumbering() {
        guard let root = part("word/numbering.xml")?.child("numbering") else { return }
        for abstract in root.all("abstractNum") {
            if let id = abstract.attr("abstractNumId") { abstractNums[id] = abstract }
        }
        for num in root.all("num") {
            guard let id = num.attr("numId"), let abstract = num.child("abstractNumId")?.attr("val") else { continue }
            var overrides: [Int: Int] = [:]
            for item in num.all("lvlOverride") {
                if let level = item.int("ilvl"), let start = item.child("startOverride")?.int("val") {
                    overrides[level] = start
                }
            }
            nums[id] = (abstract, overrides)
        }
    }

    private func readSettings() {
        guard let root = part("word/settings.xml")?.child("settings") else { return }
        if let value = root.child("defaultTabStop")?.int("val"), value > 0 { defaultTab = value }
        for item in root.child("compat")?.all("compatSetting") ?? [] where item.attr("name") == "compatibilityMode" {
            compatibilityMode = Int(item.attr("val") ?? "") ?? compatibilityMode
        }
    }

    private func readFootnotes() {
        guard let root = part("word/footnotes.xml")?.child("footnotes") else { return }
        for note in root.all("footnote") {
            guard let id = note.attr("id"), (Int(id) ?? 0) > 0 else { continue }
            footnotes[id] = note.all("p").map { plainText(of: $0) }.joined(separator: "\n")
                .trimmingCharacters(in: .whitespaces)
        }
    }

    private func readComments() {
        guard let root = part("word/comments.xml")?.child("comments") else { return }
        for comment in root.all("comment") {
            guard let id = comment.attr("id") else { continue }
            let stamp = comment.attr("date") ?? ""
            let parts = stamp.split(separator: "T")
            comments[id] = Memo(
                author: comment.attr("author") ?? "",
                date: parts.first.map(String.init) ?? "",
                time: parts.count > 1 ? String(parts[1].prefix(8)) : "",
                text: comment.all("p").map { plainText(of: $0) }.joined(separator: "\n")
            )
        }
    }

    private func readCoreProperties() {
        guard let root = part("docProps/core.xml")?.child("coreProperties") else { return }
        document.metadata.title = root.child("title")?.text ?? ""
        document.metadata.subject = root.child("subject")?.text ?? ""
        document.metadata.author = root.child("creator")?.text ?? ""
        document.metadata.keywords = root.child("keywords")?.text ?? ""
        document.metadata.summary = root.child("description")?.text ?? ""
        document.metadata.created = root.child("created")?.text ?? ""
        document.metadata.modified = root.child("modified")?.text ?? ""
    }

    private func plainText(of node: DocxNode) -> String {
        var out = ""
        func walk(_ item: DocxNode) {
            switch item.name {
            case "t": out += item.text
            case "tab": out += "\t"
            case "br", "cr": out += "\n"
            case "footnoteRef", "endnoteRef", "annotationRef": return
            default: item.children.forEach(walk)
            }
        }
        walk(node)
        return out
    }

    // MARK: - Formats

    private func resolvedFont(theme: String?, name: String?, eastAsia: Bool) -> String {
        if let name, !name.isEmpty { return name }
        if let theme {
            let major = theme.hasPrefix("major")
            let key = (major ? "major" : "minor") + (theme.lowercased().contains("eastasia") ? "EastAsia" : "Latin")
            if let value = themeFonts[key], !value.isEmpty { return value }
            if let value = themeFonts[(major ? "major" : "minor") + "Latin"], !value.isEmpty { return value }
        }
        // A run that names no font and no theme font takes Word's own
        // default, Times New Roman; the theme counts only when named.
        return eastAsia ? "맑은 고딕" : "Times New Roman"
    }

    private func fontID(for name: String) -> Int {
        var id = 0
        for script in Script.allCases {
            if let existing = fontIDs[script]?[name] {
                id = existing
                continue
            }
            let next = fontIDs[script]?.count ?? 0
            fontIDs[script, default: [:]][name] = next
            document.fonts[script, default: [:]][next] = FontFace(name: name, kind: "TTF")
            id = next
        }
        return id
    }

    /// The styles of the tables the reader is inside, innermost last. The
    /// table style comes after the defaults and before the paragraph style.
    private var tableStyles: [String] = []

    private func runFormat(paragraphStyle: String?, runStyle: String?, direct: DocxNode?) -> DocxRunFormat {
        var format = runDefaults
        if let table = tableStyles.last {
            for style in styleChain(table) { format.apply(style.child("rPr")) }
        }
        for style in styleChain(paragraphStyle ?? defaultParagraphStyle) { format.apply(style.child("rPr")) }
        for style in styleChain(runStyle) { format.apply(style.child("rPr")) }
        format.apply(direct)
        return format
    }

    private func paraFormat(style: String?, direct: DocxNode?) -> DocxParaFormat {
        var format = paraDefaults
        if let table = tableStyles.last {
            for item in styleChain(table) { format.apply(item.child("pPr")) }
        }
        for item in styleChain(style ?? defaultParagraphStyle) { format.apply(item.child("pPr")) }
        format.apply(direct)
        return format
    }

    /// The character properties of a run format, shared by identifier.
    private func charProps(_ format: DocxRunFormat) -> CharProps {
        let latinName = resolvedFont(theme: format.asciiTheme, name: format.ascii, eastAsia: false)
        let eastName = resolvedFont(theme: format.eastAsiaTheme, name: format.eastAsia, eastAsia: true)
        let latin = String(fontID(for: latinName))
        let east = String(fontID(for: eastName))
        var props = CharProps(id: 0)
        props.height = max(100, format.halfPoints * 50)
        props.textColor = format.color ?? 0
        props.shadeColor = format.highlight ?? format.shade
        for script in Script.allCases {
            let isEast = script == .hangul || script == .hanja || script == .japanese
            props.fonts[script] = isEast ? east : latin
            props.ratios[script] = min(200, max(50, format.scale))
            let points = Double(format.halfPoints) / 2
            let spacing = points > 0 ? Int((Double(format.spacingTwips) / 20 / points * 100).rounded()) : 0
            props.spacings[script] = min(50, max(-50, spacing))
            props.relativeSizes[script] = 100
            let offset = points > 0 ? Int((Double(-format.positionHalfPoints) / 2 / points * 100).rounded()) : 0
            props.offsets[script] = min(100, max(-100, offset))
        }
        props.bold = format.bold
        props.italic = format.italic
        if let underline = format.underline {
            props.underlineType = "BOTTOM"
            props.underlineShape = Self.underlineShape(underline)
            props.underlineColor = format.color ?? 0
        }
        props.strikeout = format.strike
        props.verticalAlign = format.vertAlign
        let key = "\(props)"
        if let id = charKeys[key] {
            props.id = id
            return props
        }
        let id = charKeys.count
        charKeys[key] = id
        props.id = id
        document.charProps[id] = props
        return props
    }

    private static func underlineShape(_ value: String) -> String {
        switch value {
        case "double": return "DOUBLE"
        case "dotted", "dottedHeavy": return "DOT"
        case "dash", "dashedHeavy", "dashLong", "dashLongHeavy": return "DASH"
        case "dotDash", "dashDotHeavy": return "DASH_DOT"
        case "dotDotDash", "dashDotDotHeavy": return "DASH_DOT_DOT"
        case "wave", "wavyHeavy", "wavyDouble": return "WAVE"
        case "thick": return "THICK"
        default: return "SOLID"
        }
    }

    /// The paragraph properties of a paragraph format.
    private func paraProps(_ format: DocxParaFormat, runFormat: DocxRunFormat, label: (indent: Int, hanging: Int)?, lineFactor: Double? = nil) -> ParaProps {
        var props = ParaProps(id: 0)
        switch format.alignment {
        case "center": props.alignment = .center
        case "right", "end": props.alignment = .right
        case "both", "lowKashida", "mediumKashida", "highKashida", "thaiDistribute": props.alignment = .justify
        case "distribute": props.alignment = .distribute
        default: props.alignment = .left
        }
        var left = format.left
        var hanging = format.hanging
        var firstLine = format.firstLine
        if let label {
            left = label.indent
            hanging = label.hanging
            firstLine = 0
        }
        // Word puts the first line at the left indent minus the hanging, and
        // the other lines at the left indent; HWP keeps the first line at
        // its left indent and moves the other lines by the hanging.
        if hanging > 0 {
            props.indentLeft = (left - hanging) * 5
            props.indentFirstLine = -hanging * 5
        } else {
            props.indentLeft = left * 5
            props.indentFirstLine = firstLine * 5
        }
        props.indentRight = format.right * 5
        props.spaceBefore = (format.beforeAuto ? 280 : format.before) * 5
        props.spaceAfter = (format.afterAuto ? 280 : format.after) * 5
        switch format.lineRule {
        case "exact":
            props.lineSpacingType = .fixed
            props.lineSpacingValue = max(100, format.line * 5)
        case "atLeast":
            // The line is at least the value; HWP has no such rule that Hangul
            // reads the same way, so the larger of the value and the single
            // line of the font wins.
            let font = resolvedFont(theme: runFormat.eastAsiaTheme, name: runFormat.eastAsia, eastAsia: true)
            let factor = lineFactor ?? DocxLineMetrics.factor(for: font)
            let single = Double(runFormat.halfPoints) * 10 * factor
            if Double(format.line) > single {
                props.lineSpacingType = .fixed
                props.lineSpacingValue = format.line * 5
            } else {
                props.lineSpacingType = .percent
                props.lineSpacingValue = Int((factor * 100).rounded())
            }
        default:
            let font = resolvedFont(theme: runFormat.eastAsiaTheme, name: runFormat.eastAsia, eastAsia: true)
            let factor = lineFactor ?? DocxLineMetrics.factor(for: font)
            let multiple = Double(format.line) / 240
            props.lineSpacingType = .percent
            props.lineSpacingValue = max(50, Int((multiple * factor * 100).rounded()))
        }
        props.keepWithNext = format.keepNext
        props.keepLines = format.keepLines
        props.widowControl = format.widowControl
        props.snapToGrid = false
        props.breakSetting = "KEEP_WORD"
        var tabs = format.tabs
        if let label { tabs = Array(Set(tabs + [label.indent])).sorted() }
        if !tabs.isEmpty {
            let positions = tabs.map { $0 * 5 }
            if let id = tabKeys["\(positions)"] {
                props.tabDefID = id
            } else {
                let id = tabKeys.count + 1
                tabKeys["\(positions)"] = id
                document.tabDefs[id] = TabDef(id: id, positions: positions)
                props.tabDefID = id
            }
        }
        if let shade = format.shade {
            props.borderFillID = borderFill(borders: [], fill: shade)
        }
        if let id = paraKeys["\(props)"] {
            props.id = id
            return props
        }
        let id = paraKeys.count
        paraKeys["\(props)"] = id
        props.id = id
        document.paraProps[id] = props
        return props
    }

    /// Paragraph properties made here, shared by identifier.
    private func registered(_ props: ParaProps) -> ParaProps {
        var props = props
        props.id = 0
        if let id = paraKeys["\(props)"] {
            props.id = id
            return props
        }
        let id = paraKeys.count
        paraKeys["\(props)"] = id
        props.id = id
        document.paraProps[id] = props
        return props
    }

    /// A border and fill definition, shared by identifier. Identifier 1 is
    /// the definition without borders every HWPX file starts with.
    private func borderFill(borders: [BorderStyle], fill: Int?) -> Int {
        let sides: [BorderStyle.Side] = [.left, .right, .top, .bottom]
        let full = sides.map { side in
            borders.first { $0.side == side } ?? BorderStyle(side: side, kind: .none, width: 0.1, color: 0)
        }
        if document.borderFills.isEmpty {
            let empty = sides.map { BorderStyle(side: $0, kind: .none, width: 0.1, color: 0) }
            borderKeys["\(empty)|nil"] = 1
            document.borderFills[1] = BorderFill(id: 1, borders: empty)
        }
        if let id = borderKeys["\(full)|\(String(describing: fill))"] { return id }
        let id = document.borderFills.count + 1
        borderKeys["\(full)|\(String(describing: fill))"] = id
        document.borderFills[id] = BorderFill(id: id, borders: full, fillColor: fill)
        return id
    }

    // MARK: - Numbering

    private func numberLabel(_ format: DocxParaFormat) -> (text: String, level: DocxNode?, runFormat: DocxNode?)? {
        guard let numID = format.numID, numID != "0", let num = nums[numID],
              let abstract = abstractNums[num.abstract] else { return nil }
        var abstractNode = abstract
        if let link = abstract.child("numStyleLink")?.attr("val"),
           let styleNum = styles[link]?.child("pPr")?.child("numPr")?.child("numId")?.attr("val"),
           let linked = nums[styleNum], let target = abstractNums[linked.abstract] {
            abstractNode = target
        }
        let levels = abstractNode.all("lvl")
        guard let level = levels.first(where: { $0.int("ilvl") == format.numLevel }) else { return nil }
        let key = num.abstract
        var state = counters[key] ?? [:]
        let start = num.overrides[format.numLevel] ?? level.child("start")?.int("val") ?? 1
        state[format.numLevel] = (state[format.numLevel] ?? (start - 1)) + 1
        for deeper in state.keys where deeper > format.numLevel { state[deeper] = nil }
        counters[key] = state
        var text = level.child("lvlText")?.attr("val") ?? ""
        let fmt = level.child("numFmt")?.attr("val") ?? "decimal"
        if fmt == "bullet" {
            text = Self.bulletText(text)
        } else {
            for index in 0...8 {
                let token = "%\(index + 1)"
                guard text.contains(token) else { continue }
                let levelNode = levels.first { $0.int("ilvl") == index }
                let levelFormat = index == format.numLevel ? fmt : (levelNode?.child("numFmt")?.attr("val") ?? "decimal")
                let levelStart = levelNode?.child("start")?.int("val") ?? 1
                let value = state[index] ?? levelStart
                text = text.replacingOccurrences(of: token, with: Self.number(value, format: levelFormat))
            }
        }
        if text.isEmpty { return nil }
        return (text, level, level.child("rPr"))
    }

    private static func bulletText(_ text: String) -> String {
        // The Symbol and Wingdings bullets of Word sit in the private use
        // area; the plain bullet is what the reader sees.
        guard let scalar = text.unicodeScalars.first else { return "•" }
        switch scalar.value {
        case 0xF0B7, 0xF06C, 0xF09F: return "•"
        case 0xF0A7, 0xF0FC: return "▪"
        case 0xF06E: return "■"
        case 0xF0D8: return "➢"
        case 0xF076: return "❖"
        case 0xF0A8: return "◆"
        case 0xE000...0xF8FF: return "•"
        default: return text
        }
    }

    private static func number(_ value: Int, format: String) -> String {
        switch format {
        case "lowerLetter": return letters(value).lowercased()
        case "upperLetter": return letters(value)
        case "lowerRoman": return roman(value).lowercased()
        case "upperRoman": return roman(value)
        case "ganada":
            let table = Array("가나다라마바사아자차카타파하")
            return String(table[(max(1, value) - 1) % table.count])
        case "chosung":
            let table = Array("ㄱㄴㄷㄹㅁㅂㅅㅇㅈㅊㅋㅌㅍㅎ")
            return String(table[(max(1, value) - 1) % table.count])
        case "decimalEnclosedCircle", "decimalEnclosedCircleChinese":
            if (1...20).contains(value), let scalar = Unicode.Scalar(0x2460 + value - 1) { return String(Character(scalar)) }
            return String(value)
        case "decimalZero": return value < 10 ? "0\(value)" : String(value)
        case "none": return ""
        default: return String(value)
        }
    }

    private static func letters(_ value: Int) -> String {
        let count = (max(1, value) - 1) / 26 + 1
        let letter = Character(Unicode.Scalar(65 + (max(1, value) - 1) % 26)!)
        return String(repeating: letter, count: count)
    }

    private static func roman(_ value: Int) -> String {
        var number = max(1, value)
        var out = ""
        for (amount, symbol) in [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"),
                                 (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")] {
            while number >= amount { out += symbol; number -= amount }
        }
        return out
    }

    // MARK: - Paragraphs

    private func paragraphBlocks(_ node: DocxNode, inCell: Bool = false) -> [Block] {
        let pPr = node.child("pPr")
        let styleID = pPr?.child("pStyle")?.attr("val")
        var format = paraFormat(style: styleID, direct: pPr)
        // A paragraph of a list takes the indents of its level, unless the
        // paragraph sets its own.
        var label: (text: String, level: DocxNode?, runFormat: DocxNode?)?
        if format.numID == nil, let styleNum = styleChain(styleID ?? defaultParagraphStyle).reversed()
            .compactMap({ $0.child("pPr")?.child("numPr") }).first {
            format.numID = styleNum.child("numId")?.attr("val")
            format.numLevel = styleNum.child("ilvl")?.int("val") ?? format.numLevel
        }
        label = numberLabel(format)
        var labelIndent: (indent: Int, hanging: Int)?
        if let level = label?.level, let ind = level.child("pPr")?.child("ind") {
            let directInd = pPr?.child("ind")
            let indent = directInd?.int("left") ?? directInd?.int("start") ?? ind.int("left") ?? ind.int("start") ?? 0
            let hanging = directInd?.int("hanging") ?? ind.int("hanging") ?? 0
            labelIndent = (indent, hanging)
        }
        let paragraphRun = runFormat(paragraphStyle: styleID, runStyle: nil, direct: pPr?.child("rPr"))
        // Word leaves out the space between two paragraphs of one style when
        // the paragraph asks for it.
        if format.contextualSpacing {
            let own = styleID ?? defaultParagraphStyle
            func style(of node: DocxNode?) -> String? {
                guard let node else { return "#none" }
                return node.child("pPr")?.child("pStyle")?.attr("val") ?? defaultParagraphStyle
            }
            if let previous = node.siblingParagraph(after: false), style(of: previous) == own {
                format.before = 0
                format.beforeAuto = false
            }
            if let next = node.siblingParagraph(after: true), style(of: next) == own {
                format.after = 0
                format.afterAuto = false
            }
        }
        if pendingPageBreak {
            format.pageBreakBefore = true
            pendingPageBreak = false
        }

        var inlines: [Inline] = []
        var firstRunFormat: DocxRunFormat?
        var textFormats: [(DocxRunFormat, String)] = []
        var blocks: [Block] = []
        var breakAfter = false

        if let label {
            var labelFormat = runFormat(paragraphStyle: styleID, runStyle: nil, direct: pPr?.child("rPr"))
            labelFormat.apply(label.runFormat)
            labelFormat.underline = nil
            // The bullet fonts of Word draw the private use area; the
            // bullet is written as a plain character, so it keeps the font
            // of the paragraph.
            let symbolFonts = ["symbol", "wingdings", "wingdings 2", "wingdings 3", "webdings", "courier new"]
            if let font = labelFormat.ascii, symbolFonts.contains(font.lowercased()) {
                labelFormat.ascii = paragraphRun.ascii
                labelFormat.asciiTheme = paragraphRun.asciiTheme
                labelFormat.eastAsia = paragraphRun.eastAsia
                labelFormat.eastAsiaTheme = paragraphRun.eastAsiaTheme
            }
            let suffix = label.level?.child("suff")?.attr("val") ?? "tab"
            inlines.append(.text(Run(text: label.text, charProps: charProps(labelFormat))))
            if suffix == "tab" {
                inlines.append(.tab)
            } else if suffix == "space" {
                inlines.append(.text(Run(text: " ", charProps: charProps(labelFormat))))
            }
        }

        func addRun(_ run: DocxNode, hyperlink: Bool) {
            let rPr = run.child("rPr")
            let format = runFormat(paragraphStyle: styleID, runStyle: rPr?.child("rStyle")?.attr("val"), direct: rPr)
            if format.hidden { return }
            if firstRunFormat == nil { firstRunFormat = format }
            let props = charProps(format)
            var text = ""
            func flush() {
                guard !text.isEmpty else { return }
                textFormats.append((format, text))
                inlines.append(.text(Run(text: format.caps ? text.uppercased() : text, charProps: props)))
                text = ""
            }
            for item in run.children {
                switch item.name {
                case "t": text += item.text
                case "tab", "ptab":
                    flush(); inlines.append(.tab)
                case "br", "cr":
                    flush()
                    if item.attr("type") == "page" {
                        breakAfter = true
                    } else {
                        inlines.append(.lineBreak)
                    }
                case "noBreakHyphen": text += "\u{2011}"
                case "softHyphen": break
                case "sym":
                    if let code = item.attr("char"), let value = Int(code, radix: 16) {
                        let mapped = value >= 0xF000 ? value - 0xF000 : value
                        if let scalar = Unicode.Scalar(mapped) { text += String(Character(scalar)) }
                    }
                case "drawing", "pict", "object":
                    flush()
                    if let picture = picture(item) { inlines.append(.picture(picture)) }
                case "footnoteReference":
                    flush()
                    footnoteNumber += 1
                    inlines.append(.footnote(Footnote(number: footnoteNumber, text: footnotes[item.attr("id") ?? ""] ?? "")))
                case "commentReference":
                    flush()
                    if let memo = comments[item.attr("id") ?? ""] { inlines.append(.memo(memo)) }
                case "lastRenderedPageBreak", "fldChar", "instrText", "rPr":
                    break
                default:
                    break
                }
            }
            flush()
        }

        var fieldDepth = 0
        var showResult = true
        func walk(_ items: [DocxNode], hyperlink: Bool) {
            for item in items {
                switch item.name {
                case "r":
                    // A complex field shows its result: the runs between
                    // `separate` and `end`; the instruction is left out.
                    if let char = item.child("fldChar")?.attr("fldCharType") {
                        if char == "begin" { fieldDepth += 1; showResult = false }
                        if char == "separate" { showResult = true }
                        if char == "end" { fieldDepth = max(0, fieldDepth - 1); showResult = true }
                        continue
                    }
                    if fieldDepth > 0 && !showResult { continue }
                    addRun(item, hyperlink: hyperlink)
                case "hyperlink", "smartTag", "customXml", "ins", "fldSimple", "dir", "bdo":
                    walk(item.children, hyperlink: hyperlink || item.name == "hyperlink")
                case "sdt":
                    walk(item.child("sdtContent")?.children ?? [], hyperlink: hyperlink)
                case "del", "moveFrom", "pPr", "proofErr", "bookmarkStart", "bookmarkEnd",
                     "commentRangeStart", "commentRangeEnd":
                    break
                case "oMath", "oMathPara":
                    inlines.append(.text(Run(text: plainText(of: item), charProps: charProps(paragraphRun))))
                default:
                    break
                }
            }
        }
        walk(node.children, hyperlink: false)

        let mainFormat = firstRunFormat ?? paragraphRun
        // Word's single line is the tallest line of the fonts of the
        // paragraph; Hangul's percent is a share of the largest size. The
        // share of a line is therefore the tallest line over the largest
        // size.
        var tallest = 0.0
        var largest = 0
        let measured = textFormats.isEmpty ? [(paragraphRun, "x")] : textFormats
        for (runFormat, text) in measured {
            let hangul = text.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) || (0x3130...0x318F).contains($0.value) }
            let font = hangul
                ? resolvedFont(theme: runFormat.eastAsiaTheme, name: runFormat.eastAsia, eastAsia: true)
                : resolvedFont(theme: runFormat.asciiTheme, name: runFormat.ascii, eastAsia: false)
            tallest = max(tallest, DocxLineMetrics.factor(for: font) * Double(runFormat.halfPoints))
            largest = max(largest, runFormat.halfPoints)
        }
        let lineFactor = largest > 0 ? tallest / Double(largest) : 1.2
        let props = paraProps(format, runFormat: mainFormat, label: labelIndent, lineFactor: lineFactor)
        // An empty paragraph keeps the size of its mark, so its line is as
        // tall as Word draws it.
        let markProps = charProps(paragraphRun)
        if inlines.isEmpty {
            inlines.append(.text(Run(text: "", charProps: markProps)))
        }
        var paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: props, styleName: nil, styleID: 0),
            inlines: inlines
        )
        paragraph.properties.paraProps.pageBreakBefore = format.pageBreakBefore
        blocks.append(.paragraph(paragraph))
        if breakAfter { pendingPageBreak = true }
        return blocks
    }

    // MARK: - Pictures

    private func picture(_ node: DocxNode) -> Picture? {
        guard let blip = node.descendant("blip"),
              let rid = blip.attr("embed") ?? blip.attr("link"),
              let path = documentRels[rid],
              let data = try? zip.data(forEntry: path) else {
            if let image = node.descendant("imagedata"), let rid = image.attr("id"),
               let path = documentRels[rid], let data = try? zip.data(forEntry: path) {
                return storePicture(data: data, path: path, cx: nil, cy: nil, node: node)
            }
            return nil
        }
        let extent = node.descendant("extent")
        return storePicture(data: data, path: path, cx: extent?.int("cx"), cy: extent?.int("cy"), node: node)
    }

    private func storePicture(data: Data, path: String, cx: Int?, cy: Int?, node: DocxNode) -> Picture {
        imageCount += 1
        let ext = (path as NSString).pathExtension.lowercased()
        let id = "image\(imageCount)"
        let mediaType: String
        switch ext {
        case "png": mediaType = "image/png"
        case "jpg", "jpeg": mediaType = "image/jpeg"
        case "gif": mediaType = "image/gif"
        case "bmp": mediaType = "image/bmp"
        case "emf": mediaType = "image/x-emf"
        case "wmf": mediaType = "image/x-wmf"
        case "tif", "tiff": mediaType = "image/tiff"
        default: mediaType = "application/octet-stream"
        }
        document.binaries[id] = BinaryItem(id: id, path: "BinData/\(id).\(ext.isEmpty ? "png" : ext)", mediaType: mediaType, data: data)
        // EMU: 914400 to the inch, HWP: 7200 to the inch.
        let width = cx.map { $0 / 127 } ?? 14400
        let height = cy.map { $0 / 127 } ?? 14400
        return Picture(binaryID: id, width: .hwp(width), height: .hwp(height))
    }

    // MARK: - Tables

    private func tableBlocks(_ node: DocxNode) -> [Block] {
        guard var table = table(node) else { return [] }
        var props = ParaProps(id: 0)
        // The indent of the table is the left indent of its paragraph.
        props.indentLeft = table.outerMargin.left.hwpUnits
        table.outerMargin = Insets()
        props.alignment = table.placement.horizontalAlign == "CENTER" ? .center
            : table.placement.horizontalAlign == "RIGHT" ? .right : .left
        props.lineSpacingType = .percent
        props.lineSpacingValue = 100
        props.snapToGrid = false
        if let id = paraKeys["\(props)"] { props.id = id } else {
            let id = paraKeys.count
            paraKeys["\(props)"] = id
            props.id = id
            document.paraProps[id] = props
        }
        var paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: props, styleID: 0),
            inlines: [.table(table)]
        )
        if pendingPageBreak {
            paragraph.properties.paraProps.pageBreakBefore = true
            pendingPageBreak = false
        }
        return [.paragraph(paragraph)]
    }

    private struct TableLook {
        var borders: [String: BorderStyle] = [:]
        var margins: [String: Int] = ["left": 108, "right": 108, "top": 0, "bottom": 0]
        var shade: Int?
    }

    private func tableLook(_ tblPr: DocxNode?) -> TableLook {
        var look = TableLook()
        let styleID = tblPr?.child("tblStyle")?.attr("val") ?? defaultTableStyle
        var nodes = styleChain(styleID).compactMap { $0.child("tblPr") }
        if let tblPr { nodes.append(tblPr) }
        for item in nodes {
            if let borders = item.child("tblBorders") {
                for side in borders.children {
                    look.borders[side.name] = border(side, side: .top)
                }
            }
            if let margins = item.child("tblCellMar") {
                for side in margins.children {
                    let key = side.name == "start" ? "left" : side.name == "end" ? "right" : side.name
                    look.margins[key] = side.int("w") ?? look.margins[key]
                }
            }
            if let shd = item.child("shd")?.attr("fill"), shd != "auto" { look.shade = DocxColors.hex(shd) }
        }
        return look
    }

    private func border(_ node: DocxNode, side: BorderStyle.Side) -> BorderStyle {
        let value = node.attr("val") ?? "none"
        let kind: BorderKind
        switch value {
        case "nil", "none": kind = .none
        case "double", "triple", "thinThickSmallGap", "thickThinSmallGap", "thinThickMediumGap",
             "thickThinMediumGap", "thinThickLargeGap", "thickThinLargeGap": kind = .double
        case "dotted": kind = .dotted
        case "dashed", "dashSmallGap": kind = .dashed
        case "dotDash": kind = .dashDot
        case "dotDotDash": kind = .dashDotDot
        case "wave", "doubleWave": kind = .wave
        default: kind = .solid
        }
        let eighths = Double(node.int("sz") ?? 4)
        let millimeters = eighths / 8 * 25.4 / 72
        let color = node.attr("color").flatMap { $0 == "auto" ? 0 : DocxColors.hex($0) } ?? 0
        return BorderStyle(side: side, kind: kind, width: Self.snapWidth(millimeters), color: color)
    }

    static let widths: [Double] = [0.1, 0.12, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.7, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0]

    static func snapWidth(_ value: Double) -> Double {
        widths.min { abs($0 - value) < abs($1 - value) } ?? 0.12
    }

    private func table(_ node: DocxNode) -> Table? {
        let tblPr = node.child("tblPr")
        let look = tableLook(tblPr)
        tableStyles.append(tblPr?.child("tblStyle")?.attr("val") ?? defaultTableStyle ?? "")
        defer { tableStyles.removeLast() }
        let grid = node.child("tblGrid")?.all("gridCol").map { $0.int("w") ?? 0 } ?? []
        let rows = node.all("tr")
        guard !rows.isEmpty else { return nil }
        let columnCount = max(grid.count, rows.map { row in
            row.all("tc").reduce(0) { $0 + ($1.child("tcPr")?.child("gridSpan")?.int("val") ?? 1) }
        }.max() ?? 0)
        var widths = grid
        while widths.count < columnCount { widths.append(widths.last ?? 1000) }

        struct Slot { var cell: TableCell; var top: Int }
        var cells: [TableCell] = []
        // The rows Word keeps at their height, clipping what does not fit.
        var exactRows: [Int: Int] = [:]
        // The cell that a merge over rows started, by column.
        var openMerges: [Int: Int] = [:]
        var rowHeights: [Int] = []
        for (rowIndex, row) in rows.enumerated() {
            let trPr = row.child("trPr")
            let heightNode = trPr?.child("trHeight")
            let height = (heightNode?.int("val") ?? 0)
            rowHeights.append(height)
            if heightNode?.attr("hRule") == "exact", height > 0 { exactRows[rowIndex] = height * 5 }
            var column = row.child("trPr")?.child("gridBefore")?.int("val") ?? 0
            let rowCells = row.all("tc")
            for (cellIndex, tc) in rowCells.enumerated() {
                let tcPr = tc.child("tcPr")
                let span = max(1, tcPr?.child("gridSpan")?.int("val") ?? 1)
                let merge = tcPr?.child("vMerge")
                if let merge, merge.attr("val") != "restart" {
                    if let index = openMerges[column] {
                        cells[index].rowSpan += 1
                        cells[index].height = .hwp(cells[index].height.hwpUnits + max(height, 0) * 5)
                    }
                    column += span
                    continue
                }
                var cell = TableCell(row: rowIndex, column: column, rowSpan: 1, columnSpan: span)
                let width = widths[column..<min(widths.count, column + span)].reduce(0, +)
                cell.width = .hwp(width * 5)
                cell.height = .hwp(max(height, 0) * 5)
                // The borders: the cell's own, else the edges of the table.
                var sides: [BorderStyle] = []
                let own = tcPr?.child("tcBorders")
                let isTop = rowIndex == 0
                let isBottom = rowIndex == rows.count - 1
                let isLeft = column == 0
                let isRight = column + span >= columnCount
                for (side, names, fallback) in [
                    (BorderStyle.Side.left, ["left", "start"], isLeft ? "left" : "insideV"),
                    (.right, ["right", "end"], isRight ? "right" : "insideV"),
                    (.top, ["top"], isTop ? "top" : "insideH"),
                    (.bottom, ["bottom"], isBottom ? "bottom" : "insideH"),
                ] {
                    var style: BorderStyle?
                    for name in names { if let item = own?.child(name) { style = border(item, side: side) } }
                    if style == nil, let edge = look.borders[fallback] ?? look.borders[fallback == "left" ? "start" : fallback == "right" ? "end" : fallback] {
                        style = edge
                        style?.side = side
                    }
                    sides.append(style ?? BorderStyle(side: side, kind: .none, width: 0.1, color: 0))
                }
                var fill = look.shade
                if let shd = tcPr?.child("shd")?.attr("fill"), shd != "auto" { fill = DocxColors.hex(shd) }
                cell.borderFillID = borderFill(borders: sides, fill: fill)
                var margins = look.margins
                if let mar = tcPr?.child("tcMar") {
                    for side in mar.children {
                        let key = side.name == "start" ? "left" : side.name == "end" ? "right" : side.name
                        margins[key] = side.int("w") ?? margins[key]
                    }
                }
                cell.margin = Insets(
                    left: .hwp((margins["left"] ?? 108) * 5), right: .hwp((margins["right"] ?? 108) * 5),
                    top: .hwp((margins["top"] ?? 0) * 5), bottom: .hwp((margins["bottom"] ?? 0) * 5)
                )
                switch tcPr?.child("vAlign")?.attr("val") {
                case "center": cell.verticalAlign = .center
                case "bottom": cell.verticalAlign = .bottom
                default: cell.verticalAlign = .top
                }
                for item in tc.children {
                    if item.name == "p" {
                        for block in paragraphBlocks(item, inCell: true) {
                            if case .paragraph(let paragraph) = block { cell.paragraphs.append(paragraph) }
                        }
                    } else if item.name == "tbl", let inner = table(item) {
                        var props = ParaProps(id: 0)
                        props.alignment = .left
                        props.snapToGrid = false
                        if let id = paraKeys["\(props)"] { props.id = id } else {
                            let id = paraKeys.count; paraKeys["\(props)"] = id; props.id = id; document.paraProps[id] = props
                        }
                        cell.paragraphs.append(Paragraph(properties: ParagraphProperties(paraProps: props, styleID: 0), inlines: [.table(inner)]))
                    }
                }
                if cell.paragraphs.isEmpty {
                    cell.paragraphs.append(Paragraph(properties: ParagraphProperties(paraProps: paraProps(paraDefaults, runFormat: runDefaults, label: nil), styleID: 0), inlines: [.text(Run(text: "", charProps: charProps(runDefaults)))]))
                }
                cells.append(cell)
                if merge != nil {
                    for spanned in column..<(column + span) { openMerges[spanned] = cells.count - 1 }
                } else {
                    for spanned in column..<(column + span) { openMerges[spanned] = nil }
                }
                _ = cellIndex
                column += span
            }
        }
        // Hangul grows a row to its content, Word keeps an exact row at its
        // height. The lines of a cell of such a row are made to fit it.
        for index in cells.indices {
            let cell = cells[index]
            let rowsOfCell = cell.row..<(cell.row + cell.rowSpan)
            guard rowsOfCell.allSatisfy({ exactRows[$0] != nil }) else { continue }
            let height = rowsOfCell.reduce(0) { $0 + (exactRows[$1] ?? 0) }
            let margin = cell.margin ?? Insets()
            let room = height - margin.top.hwpUnits - margin.bottom.hwpUnits
            guard room > 0 else { continue }
            let needed = contentHeight(of: cell.paragraphs)
            guard needed > room else { continue }
            let count = max(1, cell.paragraphs.count)
            let pitch = max(100, room / count)
            cells[index].paragraphs = cell.paragraphs.map { paragraph in
                var paragraph = paragraph
                var props = paragraph.properties.paraProps
                props.id = 0
                props.spaceBefore = 0
                props.spaceAfter = 0
                props.lineSpacingType = .fixed
                props.lineSpacingValue = pitch
                paragraph.properties.paraProps = registered(props)
                return paragraph
            }
        }
        var table = Table(rowCount: rows.count, columnCount: columnCount, cells: cells)
        table.columnWidths = widths.map { .hwp($0 * 5) }
        table.width = .hwp(widths.reduce(0, +) * 5)
        table.height = .hwp(rowHeights.reduce(0, +) * 5)
        table.borderFillID = borderFill(borders: [], fill: nil)
        table.innerMargin = Insets(
            left: .hwp((look.margins["left"] ?? 108) * 5), right: .hwp((look.margins["right"] ?? 108) * 5),
            top: .hwp((look.margins["top"] ?? 0) * 5), bottom: .hwp((look.margins["bottom"] ?? 0) * 5)
        )
        table.repeatHeader = rows.first?.child("trPr")?.child("tblHeader") != nil
        switch tblPr?.child("jc")?.attr("val") {
        case "center": table.placement.horizontalAlign = "CENTER"
        case "right", "end": table.placement.horizontalAlign = "RIGHT"
        default: table.placement.horizontalAlign = "LEFT"
        }
        table.pageBreak = .cell
        // The left edge of the table. Word 2013 and later put the edge at
        // the indent of the table; the older modes put the text of the
        // first cell there, so the edge sits a cell margin to the left.
        var indent = 0
        for style in styleChain(tblPr?.child("tblStyle")?.attr("val") ?? defaultTableStyle) {
            if let value = style.child("tblPr")?.child("tblInd")?.int("w") { indent = value }
        }
        if let value = tblPr?.child("tblInd")?.int("w") { indent = value }
        if compatibilityMode < 15 { indent -= look.margins["left"] ?? 108 }
        table.outerMargin = Insets(left: .hwp(indent * 5))
        return table
    }

    // MARK: - Sections

    private func section(_ sectPr: DocxNode?, blocks: [Block]) -> Section {
        var page = PageSetup()
        let size = sectPr?.child("pgSz")
        let margin = sectPr?.child("pgMar")
        let width = size?.int("w") ?? 11906
        let height = size?.int("h") ?? 16838
        page.width = .hwp(width * 5)
        page.height = .hwp(height * 5)
        page.orientation = size?.attr("orient") == "landscape" ? .landscape : .portrait
        let top = abs(margin?.int("top") ?? 1440)
        let bottom = abs(margin?.int("bottom") ?? 1440)
        let header = margin?.int("header") ?? 851
        let footer = margin?.int("footer") ?? 851
        // Word measures the body from the edge of the page; HWP puts the
        // header area between the margin and the body.
        // HWP draws the header below the top margin, in an area as tall as
        // the header margin, and starts the body below it. Word draws the
        // header at its header distance and the body at its top margin.
        page.marginTop = .hwp(max(0, min(header, top)) * 5)
        page.marginBottom = .hwp(max(0, min(footer, bottom)) * 5)
        page.headerMargin = .hwp(max(0, top - header) * 5)
        page.footerMargin = .hwp(max(0, bottom - footer) * 5)
        page.marginLeft = .hwp((margin?.int("left") ?? 1440) * 5)
        page.marginRight = .hwp((margin?.int("right") ?? 1440) * 5)
        page.gutterMargin = .hwp((margin?.int("gutter") ?? 0) * 5)
        var section = Section(page: page, blocks: blocks)
        if let cols = sectPr?.child("cols"), let count = cols.int("num"), count > 1 {
            section.columns = ColumnSetup(count: count, gap: .hwp((cols.int("space") ?? 720) * 5))
        }
        if let start = sectPr?.child("pgNumType")?.int("start") { section.startPageNumber = start }
        for reference in sectPr?.all("headerReference") ?? [] where reference.attr("type") == "default" {
            if let paragraphs = headerFooter(reference) { section.headers.append(HeaderFooter(paragraphs: paragraphs)) }
        }
        pageNumberParagraphs = []
        for reference in sectPr?.all("footerReference") ?? [] where reference.attr("type") == "default" {
            lastPartHoldsPageField = false
            let paragraphs = headerFooter(reference)
            if let footer = pageNumberFooter(paragraphs ?? [], hasField: lastPartHoldsPageField, page: &section.page) {
                section.footers.append(HeaderFooter(paragraphs: footer))
            }
        }
        // Hangul draws the page number in the middle of the bottom margin;
        // the margin is set so the number sits where Word's footer puts it,
        // and the footer area takes the rest of the room below the body.
        if section.footers.isEmpty, section.page.pageNumberPosition != nil {
            // Word stacks the footer up from its distance: the paragraphs
            // after the number sit below it, and the whole footer pushes the
            // body up when it is taller than the bottom margin.
            let after = pageFieldIndex.map { Array(pageNumberParagraphs.dropFirst($0 + 1)) } ?? []
            let numberDistance = footer * 5 + contentHeight(of: after)
            let bodyBottom = max(bottom * 5, footer * 5 + contentHeight(of: pageNumberParagraphs))
            let wanted = max(0, min(bodyBottom, 2 * (numberDistance - 300)))
            section.page.marginBottom = .hwp(wanted)
            section.page.footerMargin = .hwp(max(0, bodyBottom - wanted))
        }
        // Word moves the body down when the header is taller than the room
        // above the body, and up when the footer is; HWP keeps the areas it
        // is given, so they grow to what Word draws.
        if let header = section.headers.first {
            let needed = section.page.marginTop.hwpUnits + contentHeight(of: header.paragraphs)
            let bodyTop = section.page.marginTop.hwpUnits + section.page.headerMargin.hwpUnits
            if needed > bodyTop { section.page.headerMargin = .hwp(needed - section.page.marginTop.hwpUnits) }
        }
        if let footer = section.footers.first {
            let needed = section.page.marginBottom.hwpUnits + contentHeight(of: footer.paragraphs)
            let bodyBottom = section.page.marginBottom.hwpUnits + section.page.footerMargin.hwpUnits
            if needed > bodyBottom { section.page.footerMargin = .hwp(needed - section.page.marginBottom.hwpUnits) }
        }
        return section
    }

    /// The height of paragraphs of one line each, in HWP units, the way
    /// Hangul lays them out.
    private func contentHeight(of paragraphs: [Paragraph]) -> Int {
        var total = 0
        for paragraph in paragraphs {
            let props = paragraph.properties.paraProps
            var size = 0
            var tableHeight = 0
            for inline in paragraph.inlines {
                if case .text(let run) = inline { size = max(size, run.charProps.height) }
                if case .picture(let picture) = inline { size = max(size, picture.height.hwpUnits) }
                if case .table(let table) = inline {
                    var rows: [Int: Int] = [:]
                    for cell in table.cells where cell.rowSpan == 1 {
                        let margin = cell.margin ?? table.innerMargin
                        let content = contentHeight(of: cell.paragraphs) + margin.top.hwpUnits + margin.bottom.hwpUnits
                        rows[cell.row] = max(rows[cell.row] ?? 0, content, cell.height.hwpUnits)
                    }
                    tableHeight += rows.values.reduce(0, +)
                }
            }
            if tableHeight > 0 {
                total += props.spaceBefore + tableHeight + props.spaceAfter
                continue
            }
            if size == 0 { size = 1000 }
            let line: Int
            switch props.lineSpacingType {
            case .fixed: line = props.lineSpacingValue
            default: line = size * props.lineSpacingValue / 100
            }
            total += props.spaceBefore + max(line, size) + props.spaceAfter
        }
        return total
    }

    /// Whether a part holds a field of the page number.
    private func holdsPageField(_ node: DocxNode) -> Bool {
        if node.name == "instrText", node.text.uppercased().contains("PAGE"),
           !node.text.uppercased().contains("NUMPAGES") { return true }
        if node.name == "fldSimple", let instr = node.attr("instr")?.uppercased(),
           instr.contains("PAGE"), !instr.contains("NUMPAGES") { return true }
        return node.children.contains { holdsPageField($0) }
    }

    /// The paragraph that holds the field of the page number.
    private func pageFieldParagraph(_ node: DocxNode) -> DocxNode? {
        if node.name == "p", holdsPageField(node) { return node }
        for child in node.children {
            if let found = pageFieldParagraph(child) { return found }
        }
        return nil
    }

    private func headerFooter(_ reference: DocxNode) -> [Paragraph]? {
        guard let rid = reference.attr("id"), let path = documentRels[rid],
              let root = part(path)?.children.first else { return nil }
        lastPartHoldsPageField = holdsPageField(root)
        pageFieldIndex = nil
        pageFieldAlignment = nil
        if lastPartHoldsPageField, let host = pageFieldParagraph(root) {
            let pPr = host.child("pPr")
            pageFieldAlignment = pPr?.child("framePr")?.attr("xAlign")
                ?? paraFormat(style: pPr?.child("pStyle")?.attr("val"), direct: pPr).alignment
        }
        let saved = documentRels
        documentRels = relationships(of: path)
        defer { documentRels = saved }
        var paragraphs: [Paragraph] = []
        func collect(_ items: [DocxNode]) {
            for item in items {
                if item.name == "sdt" { collect(item.child("sdtContent")?.children ?? []); continue }
                if item.name == "p", pageFieldIndex == nil, holdsPageField(item) { pageFieldIndex = paragraphs.count }
                let blocks = item.name == "p" ? paragraphBlocks(item) : item.name == "tbl" ? tableBlocks(item) : []
                for block in blocks { if case .paragraph(let paragraph) = block { paragraphs.append(paragraph) } }
            }
        }
        collect(root.children)
        let hasText = paragraphs.contains { !$0.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.inlines.contains { if case .picture = $0 { return true }; if case .table = $0 { return true }; return false } }
        _ = hasText
        return paragraphs.isEmpty ? nil : paragraphs
    }

    /// A footer that holds only the page number becomes the page number of
    /// the section, which HWP draws itself; any other footer is kept.
    private func pageNumberFooter(_ paragraphs: [Paragraph], hasField: Bool, page: inout PageSetup) -> [Paragraph]? {
        let text = paragraphs.map(\.plainText).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        let digitsOnly = text.allSatisfy { $0.isNumber || $0 == "-" || $0 == " " }
        if hasField || (!text.isEmpty && digitsOnly), digitsOnly {
            let first = paragraphs.first(where: { !$0.plainText.trimmingCharacters(in: .whitespaces).isEmpty }) ?? paragraphs.last
            var side = first?.properties.paraProps.alignment ?? .center
            switch pageFieldAlignment {
            case "right", "end", "outside": side = .right
            case "left", "start", "inside": side = .left
            case "center": side = .center
            default: break
            }
            switch side {
            case .right: page.pageNumberPosition = "BOTTOM_RIGHT"
            case .left: page.pageNumberPosition = "BOTTOM_LEFT"
            default: page.pageNumberPosition = "BOTTOM_CENTER"
            }
            if text.hasPrefix("-") { page.pageNumberSideCharacter = "-" }
            pageNumberParagraphs = paragraphs
            return nil
        }
        return paragraphs.isEmpty ? nil : paragraphs
    }
}
