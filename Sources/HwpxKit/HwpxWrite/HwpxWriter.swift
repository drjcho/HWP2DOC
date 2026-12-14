// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Writes the document model as an HWPX package, the format of Hangul.
///
/// The package follows the files Hangul writes: the `mimetype` entry first
/// and stored, the version, the header part with the fonts, border fills,
/// character and paragraph properties, one section part per section, the
/// pictures under `BinData`, and the package files of `META-INF` and
/// `Contents/content.hpf`. The writer leaves the line layout out: Hangul
/// lays the lines out when it opens the file.
public struct HwpxWriter {
    public let document: Document
    /// The memos are kept as memos of Hangul when true.
    public var writesMemos: Bool

    public init(document: Document, writesMemos: Bool = false) {
        self.document = document
        self.writesMemos = writesMemos
    }

    static let namespaces = """
    xmlns:ha="http://www.hancom.co.kr/hwpml/2011/app" xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph" \
    xmlns:hp10="http://www.hancom.co.kr/hwpml/2016/paragraph" xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" \
    xmlns:hc="http://www.hancom.co.kr/hwpml/2011/core" xmlns:hh="http://www.hancom.co.kr/hwpml/2011/head" \
    xmlns:hhs="http://www.hancom.co.kr/hwpml/2011/history" xmlns:hm="http://www.hancom.co.kr/hwpml/2011/master-page" \
    xmlns:hpf="http://www.hancom.co.kr/schema/2011/hpf" xmlns:dc="http://purl.org/dc/elements/1.1/" \
    xmlns:opf="http://www.idpf.org/2007/opf/" xmlns:ooxmlchart="http://www.hancom.co.kr/hwpml/2016/ooxmlchart" \
    xmlns:hwpunitchar="http://www.hancom.co.kr/hwpml/2016/HwpUnitChar" xmlns:epub="http://www.idpf.org/2007/ops" \
    xmlns:config="urn:oasis:names:tc:opendocument:xmlns:config:1.0"
    """

    static let unitCharNamespace = "http://www.hancom.co.kr/hwpml/2016/HwpUnitChar"
    static let declaration = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\" ?>"

    /// The package as the bytes of a ZIP file.
    public func write() throws -> Data {
        var state = WriteState()
        let sections = document.sections.isEmpty ? [Section()] : document.sections
        var sectionParts: [String] = []
        for (index, section) in sections.enumerated() {
            sectionParts.append(sectionXML(section, index: index, state: &state))
        }
        let zip = ZipWriter()
        try zip.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try zip.addEntry(name: "version.xml", data: Data(versionXML().utf8))
        try zip.addEntry(name: "Contents/header.xml", data: Data(headerXML(sectionCount: sections.count).utf8))
        for (index, part) in sectionParts.enumerated() {
            try zip.addEntry(name: "Contents/section\(index).xml", data: Data(part.utf8))
        }
        let binaries = document.binaries.values.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
        for item in binaries {
            try zip.addEntry(name: item.path, data: item.data, compress: false)
        }
        try zip.addEntry(name: "settings.xml", data: Data(settingsXML().utf8))
        try zip.addEntry(name: "Preview/PrvText.txt", data: Data(previewText().utf8))
        try zip.addEntry(name: "META-INF/container.xml", data: Data(containerXML().utf8))
        try zip.addEntry(name: "META-INF/manifest.xml", data: Data(manifestXML().utf8))
        try zip.addEntry(name: "META-INF/container.rdf", data: Data(rdfXML(sectionCount: sections.count).utf8))
        try zip.addEntry(name: "Contents/content.hpf", data: Data(contentHPF(sectionCount: sections.count, binaries: binaries).utf8))
        return zip.build()
    }

    // MARK: - Package files

    func versionXML() -> String {
        Self.declaration + "<hv:HCFVersion xmlns:hv=\"http://www.hancom.co.kr/hwpml/2011/version\" tagetApplication=\"WORDPROCESSOR\" major=\"5\" minor=\"1\" micro=\"0\" buildNumber=\"1\" os=\"1\" xmlVersion=\"1.4\" application=\"Hancom Office Hangul\" appVersion=\"11, 0, 0, 0 WIN32LEWindows_10\"/>"
    }

    func settingsXML() -> String {
        Self.declaration + "<ha:HWPApplicationSetting xmlns:ha=\"http://www.hancom.co.kr/hwpml/2011/app\" xmlns:config=\"urn:oasis:names:tc:opendocument:xmlns:config:1.0\"><ha:CaretPosition listIDRef=\"0\" paraIDRef=\"0\" pos=\"0\"/></ha:HWPApplicationSetting>"
    }

    func containerXML() -> String {
        Self.declaration + "<ocf:container xmlns:ocf=\"urn:oasis:names:tc:opendocument:xmlns:container\" xmlns:hpf=\"http://www.hancom.co.kr/schema/2011/hpf\"><ocf:rootfiles><ocf:rootfile full-path=\"Contents/content.hpf\" media-type=\"application/hwpml-package+xml\"/><ocf:rootfile full-path=\"Preview/PrvText.txt\" media-type=\"text/plain\"/><ocf:rootfile full-path=\"META-INF/container.rdf\" media-type=\"application/rdf+xml\"/></ocf:rootfiles></ocf:container>"
    }

    func manifestXML() -> String {
        Self.declaration + "<odf:manifest xmlns:odf=\"urn:oasis:names:tc:opendocument:xmlns:manifest:1.0\"/>"
    }

    func rdfXML(sectionCount: Int) -> String {
        var out = Self.declaration + "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">"
        let pkg = "http://www.hancom.co.kr/hwpml/2016/meta/pkg#"
        out += "<rdf:Description rdf:about=\"\"><ns0:hasPart xmlns:ns0=\"\(pkg)\" rdf:resource=\"Contents/header.xml\"/></rdf:Description>"
        out += "<rdf:Description rdf:about=\"Contents/header.xml\"><rdf:type rdf:resource=\"\(pkg)HeaderFile\"/></rdf:Description>"
        for index in 0..<sectionCount {
            out += "<rdf:Description rdf:about=\"\"><ns0:hasPart xmlns:ns0=\"\(pkg)\" rdf:resource=\"Contents/section\(index).xml\"/></rdf:Description>"
            out += "<rdf:Description rdf:about=\"Contents/section\(index).xml\"><rdf:type rdf:resource=\"\(pkg)SectionFile\"/></rdf:Description>"
        }
        out += "<rdf:Description rdf:about=\"\"><rdf:type rdf:resource=\"\(pkg)Document\"/></rdf:Description></rdf:RDF>"
        return out
    }

    func contentHPF(sectionCount: Int, binaries: [BinaryItem]) -> String {
        let meta = document.metadata
        var out = Self.declaration + "<opf:package \(Self.namespaces) version=\"\" unique-identifier=\"\" id=\"\"><opf:metadata>"
        out += "<opf:title>\(esc(meta.title))</opf:title><opf:language>ko</opf:language>"
        out += "<opf:meta name=\"creator\" content=\"text\">\(esc(meta.author))</opf:meta>"
        out += "<opf:meta name=\"subject\" content=\"text\">\(esc(meta.subject))</opf:meta>"
        out += "<opf:meta name=\"description\" content=\"text\">\(esc(meta.summary))</opf:meta>"
        out += "<opf:meta name=\"keyword\" content=\"text\">\(esc(meta.keywords))</opf:meta>"
        if !meta.created.isEmpty { out += "<opf:meta name=\"CreatedDate\" content=\"text\">\(esc(meta.created))</opf:meta>" }
        if !meta.modified.isEmpty { out += "<opf:meta name=\"ModifiedDate\" content=\"text\">\(esc(meta.modified))</opf:meta>" }
        out += "</opf:metadata><opf:manifest>"
        out += "<opf:item id=\"header\" href=\"Contents/header.xml\" media-type=\"application/xml\"/>"
        for item in binaries {
            out += "<opf:item id=\"\(esc(item.id))\" href=\"\(esc(item.path))\" media-type=\"\(esc(item.mediaType))\" isEmbeded=\"1\"/>"
        }
        for index in 0..<sectionCount {
            out += "<opf:item id=\"section\(index)\" href=\"Contents/section\(index).xml\" media-type=\"application/xml\"/>"
        }
        out += "<opf:item id=\"settings\" href=\"settings.xml\" media-type=\"application/xml\"/></opf:manifest><opf:spine>"
        out += "<opf:itemref idref=\"header\" linear=\"yes\"/>"
        for index in 0..<sectionCount {
            out += "<opf:itemref idref=\"section\(index)\" linear=\"yes\"/>"
        }
        out += "</opf:spine></opf:package>"
        return out
    }

    func previewText() -> String {
        var lines: [String] = []
        var count = 0
        for section in document.sections {
            for block in section.blocks {
                guard case .paragraph(let paragraph) = block else { continue }
                let text = paragraph.plainText
                lines.append(text)
                count += text.count
                if count > 1000 { return lines.joined(separator: "\r\n") }
            }
        }
        return lines.joined(separator: "\r\n")
    }

    // MARK: - Header

    static let scriptOrder: [(Script, String)] = [
        (.hangul, "HANGUL"), (.latin, "LATIN"), (.hanja, "HANJA"), (.japanese, "JAPANESE"),
        (.other, "OTHER"), (.symbol, "SYMBOL"), (.user, "USER"),
    ]

    func headerXML(sectionCount: Int) -> String {
        var out = Self.declaration + "<hh:head \(Self.namespaces) version=\"1.4\" secCnt=\"\(sectionCount)\">"
        out += "<hh:beginNum page=\"1\" footnote=\"1\" endnote=\"1\" pic=\"1\" tbl=\"1\" equation=\"1\"/><hh:refList>"

        // Fonts, by script. A script without fonts takes the fonts of the
        // Latin script, so every reference of a character property resolves.
        out += "<hh:fontfaces itemCnt=\"7\">"
        for (script, lang) in Self.scriptOrder {
            var faces = document.fonts[script] ?? document.fonts[.latin] ?? document.fonts[.hangul] ?? [:]
            if faces.isEmpty { faces = [0: FontFace(name: "함초롬바탕")] }
            out += "<hh:fontface lang=\"\(lang)\" fontCnt=\"\(faces.count)\">"
            for id in faces.keys.sorted() {
                let face = faces[id]!
                out += "<hh:font id=\"\(id)\" face=\"\(esc(face.name))\" type=\"TTF\" isEmbedded=\"0\">"
                out += "<hh:typeInfo familyType=\"FCAT_GOTHIC\" weight=\"6\" proportion=\"0\" contrast=\"0\" strokeVariation=\"1\" armStyle=\"1\" letterform=\"1\" midline=\"1\" xHeight=\"1\"/>"
                out += "</hh:font>"
            }
            out += "</hh:fontface>"
        }
        out += "</hh:fontfaces>"

        // Border fills. Identifier 1 has no border and no fill.
        var fills = document.borderFills
        if fills[1] == nil {
            fills[1] = BorderFill(id: 1)
        }
        out += "<hh:borderFills itemCnt=\"\(fills.count)\">"
        for id in fills.keys.sorted() {
            out += borderFillXML(fills[id]!)
        }
        out += "</hh:borderFills>"

        // Character properties. The last one is the plain one of the style
        // of the document, so the style carries nothing of one paragraph.
        var chars = document.charProps
        let styleChar = (chars.keys.max() ?? -1) + 1
        chars[styleChar] = CharProps(id: styleChar, fonts: Dictionary(uniqueKeysWithValues: Script.allCases.map { ($0, "0") }))
        out += "<hh:charProperties itemCnt=\"\(chars.count)\">"
        for id in chars.keys.sorted() {
            out += charPrXML(chars[id]!)
        }
        out += "</hh:charProperties>"

        // Tab definitions. Identifier 0 is the one without stops.
        var tabs = document.tabDefs
        if tabs[0] == nil { tabs[0] = TabDef(id: 0) }
        out += "<hh:tabProperties itemCnt=\"\(tabs.count)\">"
        for id in tabs.keys.sorted() {
            let tab = tabs[id]!
            if tab.positions.isEmpty {
                out += "<hh:tabPr id=\"\(id)\" autoTabLeft=\"0\" autoTabRight=\"0\"/>"
                continue
            }
            out += "<hh:tabPr id=\"\(id)\" autoTabLeft=\"0\" autoTabRight=\"0\">"
            for position in tab.positions {
                out += "<hp:switch><hp:case hp:required-namespace=\"\(Self.unitCharNamespace)\"><hh:tabItem pos=\"\(position)\" type=\"LEFT\" leader=\"NONE\" unit=\"HWPUNIT\"/></hp:case>"
                out += "<hp:default><hh:tabItem pos=\"\(position * 2)\" type=\"LEFT\" leader=\"NONE\"/></hp:default></hp:switch>"
            }
            out += "</hh:tabPr>"
        }
        out += "</hh:tabProperties>"

        if !document.bullets.isEmpty {
            out += "<hh:bullets itemCnt=\"\(document.bullets.count)\">"
            for id in document.bullets.keys.sorted() {
                let bullet = document.bullets[id]!
                let char = bullet.text.isEmpty ? "●" : bullet.text
                out += "<hh:bullet id=\"\(id)\" char=\"\(esc(char))\" useImage=\"0\"><hh:paraHead level=\"0\" align=\"LEFT\" useInstWidth=\"0\" autoIndent=\"\(bullet.autoIndent ? 1 : 0)\" widthAdjust=\"0\" textOffsetType=\"\(bullet.textOffsetIsPercent ? "PERCENT" : "HWPUNIT")\" textOffset=\"\(bullet.textOffset)\" numFormat=\"DIGIT\" charPrIDRef=\"4294967295\" checkable=\"0\"/></hh:bullet>"
            }
            out += "</hh:bullets>"
        }

        // Paragraph properties.
        var paras = document.paraProps
        let stylePara = (paras.keys.max() ?? -1) + 1
        var plain = ParaProps(id: stylePara)
        plain.lineSpacingValue = 160
        paras[stylePara] = plain
        out += "<hh:paraProperties itemCnt=\"\(paras.count)\">"
        for id in paras.keys.sorted() {
            out += paraPrXML(paras[id]!)
        }
        out += "</hh:paraProperties>"

        out += "<hh:styles itemCnt=\"1\"><hh:style id=\"0\" type=\"PARA\" name=\"바탕글\" engName=\"Normal\" paraPrIDRef=\"\(stylePara)\" charPrIDRef=\"\(styleChar)\" nextStyleIDRef=\"0\" langID=\"1042\" lockForm=\"0\"/></hh:styles>"
        out += "</hh:refList><hh:compatibleDocument targetProgram=\"HWP201X\"><hh:layoutCompatibility/></hh:compatibleDocument>"
        out += "<hh:docOption><hh:linkinfo path=\"\" pageInherit=\"0\" footnoteInherit=\"0\"/></hh:docOption><hh:trackchageConfig flags=\"56\"/></hh:head>"
        return out
    }

    func borderFillXML(_ fill: BorderFill) -> String {
        var out = "<hh:borderFill id=\"\(fill.id)\" threeD=\"0\" shadow=\"0\" centerLine=\"NONE\" breakCellSeparateLine=\"0\">"
        out += "<hh:slash type=\"NONE\" Crooked=\"0\" isCounter=\"0\"/><hh:backSlash type=\"NONE\" Crooked=\"0\" isCounter=\"0\"/>"
        for (side, name) in [(BorderStyle.Side.left, "leftBorder"), (.right, "rightBorder"), (.top, "topBorder"), (.bottom, "bottomBorder")] {
            let border = fill.borders.first { $0.side == side } ?? BorderStyle(side: side)
            let width = border.width > 0 ? border.width : 0.1
            out += "<hh:\(name) type=\"\(border.kind.rawValue)\" width=\"\(Self.widthText(width)) mm\" color=\"\(Self.color(border.color))\"/>"
        }
        out += "<hh:diagonal type=\"SOLID\" width=\"0.1 mm\" color=\"#000000\"/>"
        if let color = fill.fillColor {
            out += "<hc:fillBrush><hc:winBrush faceColor=\"\(Self.color(color))\" hatchColor=\"#000000\" alpha=\"0\"/></hc:fillBrush>"
        }
        out += "</hh:borderFill>"
        return out
    }

    static func widthText(_ value: Double) -> String {
        let text = String(format: "%.2f", value)
        var trimmed = text
        while trimmed.hasSuffix("0") { trimmed.removeLast() }
        if trimmed.hasSuffix(".") { trimmed.removeLast() }
        return trimmed
    }

    static func color(_ value: Int) -> String {
        String(format: "#%06X", value & 0xFFFFFF)
    }

    func charPrXML(_ props: CharProps) -> String {
        let shade = props.shadeColor.map { Self.color($0) } ?? "none"
        var out = "<hh:charPr id=\"\(props.id)\" height=\"\(props.height)\" textColor=\"\(Self.color(props.textColor))\" shadeColor=\"\(shade)\" useFontSpace=\"0\" useKerning=\"0\" symMark=\"NONE\" borderFillIDRef=\"\(props.borderFillID ?? 1)\">"
        func group(_ name: String, _ values: [Script: Int], fallback: Int) -> String {
            var item = "<hh:\(name)"
            for (script, _) in Self.scriptOrder {
                item += " \(script.rawValue)=\"\(values[script] ?? fallback)\""
            }
            return item + "/>"
        }
        var fontRefs: [Script: Int] = [:]
        for (script, _) in Self.scriptOrder {
            let id = Int(props.fonts[script] ?? props.fonts[.latin] ?? "0") ?? 0
            let faces = document.fonts[script] ?? document.fonts[.latin] ?? [:]
            fontRefs[script] = faces[id] != nil ? id : (faces.keys.sorted().first ?? 0)
        }
        out += group("fontRef", fontRefs, fallback: 0)
        out += group("ratio", props.ratios, fallback: 100)
        out += group("spacing", props.spacings, fallback: 0)
        out += group("relSz", props.relativeSizes, fallback: 100)
        out += group("offset", props.offsets, fallback: 0)
        if props.bold { out += "<hh:bold/>" }
        if props.italic { out += "<hh:italic/>" }
        let underline = props.underlineType.isEmpty ? "NONE" : props.underlineType
        let shape = props.underlineShape.isEmpty ? "SOLID" : props.underlineShape
        out += "<hh:underline type=\"\(underline)\" shape=\"\(shape)\" color=\"\(Self.color(props.underlineColor))\"/>"
        out += "<hh:strikeout shape=\"\(props.strikeout ? "SOLID" : "NONE")\" color=\"\(Self.color(props.textColor))\"/>"
        out += "<hh:outline type=\"NONE\"/>"
        out += "<hh:shadow type=\"NONE\" color=\"#B2B2B2\" offsetX=\"10\" offsetY=\"10\"/>"
        if props.verticalAlign == 1 { out += "<hh:supscript/>" }
        if props.verticalAlign == 2 { out += "<hh:subscript/>" }
        out += "</hh:charPr>"
        return out
    }

    func paraPrXML(_ props: ParaProps) -> String {
        let align: String
        switch props.alignment {
        case .justify: align = "JUSTIFY"
        case .left: align = "LEFT"
        case .right: align = "RIGHT"
        case .center: align = "CENTER"
        case .distribute: align = "DISTRIBUTE"
        }
        var out = "<hh:paraPr id=\"\(props.id)\" tabPrIDRef=\"\(props.tabDefID ?? 0)\" condense=\"\(props.condense ? 1 : 0)\" fontLineHeight=\"0\" snapToGrid=\"\(props.snapToGrid ? 1 : 0)\" suppressLineNumbers=\"0\" checked=\"0\">"
        out += "<hh:align horizontal=\"\(align)\" vertical=\"BASELINE\"/>"
        if let bullet = props.bulletID, props.heading == .bullet {
            out += "<hh:heading type=\"BULLET\" idRef=\"\(bullet)\" level=\"\(props.bulletLevel)\"/>"
        } else {
            out += "<hh:heading type=\"NONE\" idRef=\"0\" level=\"0\"/>"
        }
        let word = props.breakSetting.isEmpty ? "KEEP_WORD" : props.breakSetting
        out += "<hh:breakSetting breakLatinWord=\"KEEP_WORD\" breakNonLatinWord=\"\(word)\" widowOrphan=\"\(props.widowControl ? 1 : 0)\" keepWithNext=\"\(props.keepWithNext ? 1 : 0)\" keepLines=\"\(props.keepLines ? 1 : 0)\" pageBreakBefore=\"\(props.pageBreakBefore ? 1 : 0)\" lineWrap=\"BREAK\"/>"
        out += "<hh:autoSpacing eAsianEng=\"\(props.autoSpaceLatin ? 1 : 0)\" eAsianNum=\"\(props.autoSpaceDigits ? 1 : 0)\"/>"
        func margin(_ factor: Int) -> String {
            "<hh:margin><hc:intent value=\"\(props.indentFirstLine * factor)\" unit=\"HWPUNIT\"/><hc:left value=\"\(props.indentLeft * factor)\" unit=\"HWPUNIT\"/><hc:right value=\"\(props.indentRight * factor)\" unit=\"HWPUNIT\"/><hc:prev value=\"\(props.spaceBefore * factor)\" unit=\"HWPUNIT\"/><hc:next value=\"\(props.spaceAfter * factor)\" unit=\"HWPUNIT\"/></hh:margin>"
        }
        let type = props.lineSpacingType == .inheritFromLinkedStyle ? LineSpacingType.percent : props.lineSpacingType
        let spacing = "<hh:lineSpacing type=\"\(type.rawValue)\" value=\"\(props.lineSpacingValue)\" unit=\"HWPUNIT\"/>"
        out += "<hp:switch><hp:case hp:required-namespace=\"\(Self.unitCharNamespace)\">\(margin(1))\(spacing)</hp:case>"
        out += "<hp:default>\(margin(2))\(spacing)</hp:default></hp:switch>"
        out += "<hh:border borderFillIDRef=\"\(props.borderFillID ?? 1)\" offsetLeft=\"0\" offsetRight=\"0\" offsetTop=\"0\" offsetBottom=\"0\" connect=\"0\" ignoreMargin=\"0\"/>"
        out += "</hh:paraPr>"
        return out
    }

    // MARK: - Sections

    struct WriteState {
        var nextID = 1_000_000_000
        var footnote = 0
        mutating func id() -> Int {
            nextID += 1
            return nextID
        }
    }

    func sectionXML(_ section: Section, index: Int, state: inout WriteState) -> String {
        var out = Self.declaration + "<hs:sec \(Self.namespaces)>"
        var paragraphs: [Paragraph] = []
        for block in section.blocks {
            switch block {
            case .paragraph(let paragraph): paragraphs.append(paragraph)
            case .table(let table): paragraphs.append(Paragraph(inlines: [.table(table)]))
            case .picture(let picture): paragraphs.append(Paragraph(inlines: [.picture(picture)]))
            case .separator: break
            }
        }
        if paragraphs.isEmpty {
            paragraphs.append(Paragraph(inlines: [.text(Run(text: ""))]))
        }
        for (position, paragraph) in paragraphs.enumerated() {
            out += paragraphXML(paragraph, state: &state, sectionHead: position == 0 ? section : nil)
        }
        out += "</hs:sec>"
        return out
    }

    func secPrXML(_ section: Section) -> String {
        let page = section.page
        let width = page.width.hwpUnits > 0 ? page.width.hwpUnits : 59528
        let height = page.height.hwpUnits > 0 ? page.height.hwpUnits : 84188
        // HWP names the portrait page "WIDELY" and the landscape page
        // "NARROWLY".
        let landscape = page.orientation == .landscape ? "NARROWLY" : "WIDELY"
        var out = "<hp:secPr id=\"\" textDirection=\"HORIZONTAL\" spaceColumns=\"\(section.columns.gap.hwpUnits > 0 ? section.columns.gap.hwpUnits : 1134)\" tabStop=\"8000\" tabStopVal=\"4000\" tabStopUnit=\"HWPUNIT\" outlineShapeIDRef=\"0\" memoShapeIDRef=\"0\" textVerticalWidthHead=\"0\" masterPageCnt=\"0\">"
        out += "<hp:grid lineGrid=\"0\" charGrid=\"0\" wonggojiFormat=\"0\"/>"
        out += "<hp:startNum pageStartsOn=\"BOTH\" page=\"\(section.startPageNumber == 1 ? 0 : section.startPageNumber)\" pic=\"0\" tbl=\"0\" equation=\"0\"/>"
        out += "<hp:visibility hideFirstHeader=\"0\" hideFirstFooter=\"0\" hideFirstMasterPage=\"0\" border=\"SHOW_ALL\" fill=\"SHOW_ALL\" hideFirstPageNum=\"0\" hideFirstEmptyLine=\"0\" showLineNumber=\"0\"/>"
        out += "<hp:lineNumberShape restartType=\"0\" countBy=\"0\" distance=\"0\" startNumber=\"0\"/>"
        out += "<hp:pagePr landscape=\"\(landscape)\" width=\"\(width)\" height=\"\(height)\" gutterType=\"LEFT_ONLY\">"
        out += "<hp:margin header=\"\(page.headerMargin.hwpUnits)\" footer=\"\(page.footerMargin.hwpUnits)\" gutter=\"\(page.gutterMargin.hwpUnits)\" left=\"\(page.marginLeft.hwpUnits)\" right=\"\(page.marginRight.hwpUnits)\" top=\"\(page.marginTop.hwpUnits)\" bottom=\"\(page.marginBottom.hwpUnits)\"/></hp:pagePr>"
        out += "<hp:footNotePr><hp:autoNumFormat type=\"DIGIT\" userChar=\"\" prefixChar=\"\" suffixChar=\")\" supscript=\"0\"/><hp:noteLine length=\"-1\" type=\"SOLID\" width=\"0.12 mm\" color=\"#000000\"/><hp:noteSpacing betweenNotes=\"283\" belowLine=\"567\" aboveLine=\"850\"/><hp:numbering type=\"CONTINUOUS\" newNum=\"1\"/><hp:placement place=\"EACH_COLUMN\" beneathText=\"0\"/></hp:footNotePr>"
        out += "<hp:endNotePr><hp:autoNumFormat type=\"DIGIT\" userChar=\"\" prefixChar=\"\" suffixChar=\")\" supscript=\"0\"/><hp:noteLine length=\"14692344\" type=\"SOLID\" width=\"0.12 mm\" color=\"#000000\"/><hp:noteSpacing betweenNotes=\"0\" belowLine=\"567\" aboveLine=\"850\"/><hp:numbering type=\"CONTINUOUS\" newNum=\"1\"/><hp:placement place=\"END_OF_DOCUMENT\" beneathText=\"0\"/></hp:endNotePr>"
        for type in ["BOTH", "EVEN", "ODD"] {
            out += "<hp:pageBorderFill type=\"\(type)\" borderFillIDRef=\"1\" textBorder=\"PAPER\" headerInside=\"0\" footerInside=\"0\" fillArea=\"PAPER\"><hp:offset left=\"1417\" right=\"1417\" top=\"1417\" bottom=\"1417\"/></hp:pageBorderFill>"
        }
        out += "</hp:secPr>"
        let columns = max(1, section.columns.count)
        out += "<hp:ctrl><hp:colPr id=\"\" type=\"NEWSPAPER\" layout=\"LEFT\" colCount=\"\(columns)\" sameSz=\"1\" sameGap=\"\(columns > 1 ? section.columns.gap.hwpUnits : 0)\"/></hp:ctrl>"
        return out
    }

    func paragraphXML(_ paragraph: Paragraph, state: inout WriteState, sectionHead: Section? = nil) -> String {
        let props = paragraph.properties.paraProps
        var out = "<hp:p id=\"0\" paraPrIDRef=\"\(props.id)\" styleIDRef=\"0\" pageBreak=\"\(props.pageBreakBefore ? 1 : 0)\" columnBreak=\"0\" merged=\"0\">"
        let firstChar = firstCharID(paragraph.inlines)
        if let section = sectionHead {
            out += "<hp:run charPrIDRef=\"\(firstChar)\">" + secPrXML(section) + "</hp:run>"
            if let position = section.page.pageNumberPosition {
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:ctrl><hp:pageNum pos=\"\(position)\" formatType=\"DIGIT\" sideChar=\"\(esc(section.page.pageNumberSideCharacter))\"/></hp:ctrl></hp:run>"
            }
            let bodyWidth = (section.page.width.hwpUnits > 0 ? section.page.width.hwpUnits : 59528)
                - section.page.marginLeft.hwpUnits - section.page.marginRight.hwpUnits
            for header in section.headers {
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:ctrl><hp:header id=\"\(state.id())\" applyPageType=\"BOTH\">"
                out += subList(header.paragraphs, vertAlign: "TOP", width: bodyWidth, height: section.page.headerMargin.hwpUnits, state: &state)
                out += "</hp:header></hp:ctrl></hp:run>"
            }
            for footer in section.footers {
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:ctrl><hp:footer id=\"\(state.id())\" applyPageType=\"BOTH\">"
                out += subList(footer.paragraphs, vertAlign: "BOTTOM", width: bodyWidth, height: section.page.footerMargin.hwpUnits, state: &state)
                out += "</hp:footer></hp:ctrl></hp:run>"
            }
        }
        var wroteRun = false
        for inline in Self.flatten(paragraph.inlines) {
            switch inline {
            case .text(let run):
                out += "<hp:run charPrIDRef=\"\(run.charProps.id)\">"
                out += run.text.isEmpty ? "" : "<hp:t>\(esc(run.text))</hp:t>"
                out += "</hp:run>"
            case .tab:
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:t><hp:tab width=\"4000\" leader=\"0\" type=\"1\"/></hp:t></hp:run>"
            case .lineBreak:
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:t><hp:lineBreak/></hp:t></hp:run>"
            case .hyperlink(let link):
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:t>\(esc(link.text))</hp:t></hp:run>"
            case .field(let field):
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:t>\(esc(field.text))</hp:t></hp:run>"
            case .bullet(let bullet):
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:t>\(esc(bullet.text))</hp:t></hp:run>"
            case .unsupported(let object):
                if !object.text.isEmpty {
                    out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:t>\(esc(object.text))</hp:t></hp:run>"
                }
            case .footnote(let note):
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:ctrl>" + footnoteXML(note, kind: "footNote", state: &state) + "</hp:ctrl></hp:run>"
            case .endnote(let note):
                out += "<hp:run charPrIDRef=\"\(firstChar)\"><hp:ctrl>" + footnoteXML(Footnote(number: note.number, text: note.text), kind: "endNote", state: &state) + "</hp:ctrl></hp:run>"
            case .memo:
                break
            case .picture(let picture):
                out += "<hp:run charPrIDRef=\"\(firstChar)\">" + pictureXML(picture, state: &state) + "<hp:t/></hp:run>"
            case .table(let table):
                out += "<hp:run charPrIDRef=\"\(firstChar)\">" + tableXML(table, state: &state) + "<hp:t/></hp:run>"
            case .group:
                break
            }
            wroteRun = true
        }
        if !wroteRun {
            out += "<hp:run charPrIDRef=\"\(firstChar)\"/>"
        }
        out += "</hp:p>"
        return out
    }

    static func flatten(_ inlines: [Inline]) -> [Inline] {
        var result: [Inline] = []
        for inline in inlines {
            if case .group(let items) = inline { result += flatten(items) } else { result.append(inline) }
        }
        return result
    }

    func firstCharID(_ inlines: [Inline]) -> Int {
        for inline in Self.flatten(inlines) {
            if case .text(let run) = inline { return run.charProps.id }
        }
        return document.charProps.keys.sorted().first ?? 0
    }

    func subList(_ paragraphs: [Paragraph], vertAlign: String, width: Int = 0, height: Int = 0, state: inout WriteState) -> String {
        var out = "<hp:subList id=\"\" textDirection=\"HORIZONTAL\" lineWrap=\"BREAK\" vertAlign=\"\(vertAlign)\" linkListIDRef=\"0\" linkListNextIDRef=\"0\" textWidth=\"\(width)\" textHeight=\"\(height)\" hasTextRef=\"0\" hasNumRef=\"0\">"
        let list = paragraphs.isEmpty ? [Paragraph(inlines: [.text(Run(text: ""))])] : paragraphs
        for paragraph in list {
            out += paragraphXML(paragraph, state: &state)
        }
        out += "</hp:subList>"
        return out
    }

    func footnoteXML(_ note: Footnote, kind: String, state: inout WriteState) -> String {
        state.footnote += 1
        let charID = document.charProps.keys.sorted().first ?? 0
        let paraID = document.paraProps.keys.sorted().first ?? 0
        var out = "<hp:\(kind) number=\"\(note.number)\" suffixChar=\"41\" instId=\"\(state.id())\">"
        out += "<hp:subList id=\"\" textDirection=\"HORIZONTAL\" lineWrap=\"BREAK\" vertAlign=\"TOP\" linkListIDRef=\"0\" linkListNextIDRef=\"0\" textWidth=\"0\" textHeight=\"0\" hasTextRef=\"0\" hasNumRef=\"0\">"
        let numType = kind == "footNote" ? "FOOTNOTE" : "ENDNOTE"
        out += "<hp:p id=\"0\" paraPrIDRef=\"\(paraID)\" styleIDRef=\"0\" pageBreak=\"0\" columnBreak=\"0\" merged=\"0\"><hp:run charPrIDRef=\"\(charID)\"><hp:ctrl><hp:autoNum num=\"\(note.number)\" numType=\"\(numType)\"><hp:autoNumFormat type=\"DIGIT\" userChar=\"\" prefixChar=\"\" suffixChar=\")\" supscript=\"0\"/></hp:autoNum></hp:ctrl><hp:t> \(esc(note.text))</hp:t></hp:run></hp:p>"
        out += "</hp:subList></hp:\(kind)>"
        return out
    }

    func pictureXML(_ picture: Picture, state: inout WriteState) -> String {
        let width = max(1, picture.width.hwpUnits)
        let height = max(1, picture.height.hwpUnits)
        var out = "<hp:pic id=\"\(state.id())\" zOrder=\"0\" numberingType=\"PICTURE\" textWrap=\"TOP_AND_BOTTOM\" textFlow=\"BOTH_SIDES\" lock=\"0\" dropcapstyle=\"None\" href=\"\" groupLevel=\"0\" instid=\"\(state.id())\" reverse=\"0\">"
        out += "<hp:offset x=\"0\" y=\"0\"/><hp:orgSz width=\"\(width)\" height=\"\(height)\"/><hp:curSz width=\"\(width)\" height=\"\(height)\"/>"
        out += "<hp:flip horizontal=\"0\" vertical=\"0\"/><hp:rotationInfo angle=\"0\" centerX=\"\(width / 2)\" centerY=\"\(height / 2)\" rotateimage=\"1\"/>"
        out += "<hp:renderingInfo><hc:transMatrix e1=\"1\" e2=\"0\" e3=\"0\" e4=\"0\" e5=\"1\" e6=\"0\"/><hc:scaMatrix e1=\"1\" e2=\"0\" e3=\"0\" e4=\"0\" e5=\"1\" e6=\"0\"/><hc:rotMatrix e1=\"1\" e2=\"0\" e3=\"0\" e4=\"0\" e5=\"1\" e6=\"0\"/></hp:renderingInfo>"
        out += "<hp:imgRect><hc:pt0 x=\"0\" y=\"0\"/><hc:pt1 x=\"\(width)\" y=\"0\"/><hc:pt2 x=\"\(width)\" y=\"\(height)\"/><hc:pt3 x=\"0\" y=\"\(height)\"/></hp:imgRect>"
        out += "<hp:imgClip left=\"0\" right=\"\(width)\" top=\"0\" bottom=\"\(height)\"/><hp:inMargin left=\"0\" right=\"0\" top=\"0\" bottom=\"0\"/>"
        out += "<hp:imgDim dimwidth=\"\(width)\" dimheight=\"\(height)\"/>"
        out += "<hc:img binaryItemIDRef=\"\(esc(picture.binaryID))\" bright=\"0\" contrast=\"0\" effect=\"REAL_PIC\" alpha=\"0\"/><hp:effects/>"
        out += "<hp:sz width=\"\(width)\" widthRelTo=\"ABSOLUTE\" height=\"\(height)\" heightRelTo=\"ABSOLUTE\" protect=\"0\"/>"
        out += "<hp:pos treatAsChar=\"1\" affectLSpacing=\"0\" flowWithText=\"1\" allowOverlap=\"0\" holdAnchorAndSO=\"0\" vertRelTo=\"PARA\" horzRelTo=\"PARA\" vertAlign=\"TOP\" horzAlign=\"LEFT\" vertOffset=\"0\" horzOffset=\"0\"/>"
        out += "<hp:outMargin left=\"0\" right=\"0\" top=\"0\" bottom=\"0\"/>"
        out += "</hp:pic>"
        return out
    }

    func tableXML(_ table: Table, state: inout WriteState) -> String {
        let width = table.width.hwpUnits > 0 ? table.width.hwpUnits : table.columnWidths.reduce(0) { $0 + $1.hwpUnits }
        // The height of the table is the sum of its rows.
        var rowHeights = Array(repeating: 0, count: max(1, table.rowCount))
        for cell in table.cells where cell.rowSpan == 1 && cell.row < rowHeights.count {
            rowHeights[cell.row] = max(rowHeights[cell.row], cell.height.hwpUnits)
        }
        let height = max(table.height.hwpUnits, rowHeights.reduce(0, +))
        let margin = table.innerMargin
        let breakValue: String
        switch table.pageBreak {
        case .none: breakValue = "NONE"
        case .table: breakValue = "TABLE"
        case .cell: breakValue = "CELL"
        }
        var out = "<hp:tbl id=\"\(state.id())\" zOrder=\"0\" numberingType=\"TABLE\" textWrap=\"TOP_AND_BOTTOM\" textFlow=\"BOTH_SIDES\" lock=\"0\" dropcapstyle=\"None\" pageBreak=\"\(breakValue)\" repeatHeader=\"\(table.repeatHeader ? 1 : 0)\" rowCnt=\"\(table.rowCount)\" colCnt=\"\(table.columnCount)\" cellSpacing=\"0\" borderFillIDRef=\"\(table.borderFillID ?? 1)\" noAdjust=\"0\">"
        out += "<hp:sz width=\"\(width)\" widthRelTo=\"ABSOLUTE\" height=\"\(height)\" heightRelTo=\"ABSOLUTE\" protect=\"0\"/>"
        out += "<hp:pos treatAsChar=\"1\" affectLSpacing=\"0\" flowWithText=\"1\" allowOverlap=\"0\" holdAnchorAndSO=\"0\" vertRelTo=\"PARA\" horzRelTo=\"COLUMN\" vertAlign=\"TOP\" horzAlign=\"\(table.placement.horizontalAlign)\" vertOffset=\"0\" horzOffset=\"0\"/>"
        out += "<hp:outMargin left=\"0\" right=\"0\" top=\"0\" bottom=\"0\"/>"
        out += "<hp:inMargin left=\"\(margin.left.hwpUnits)\" right=\"\(margin.right.hwpUnits)\" top=\"\(margin.top.hwpUnits)\" bottom=\"\(margin.bottom.hwpUnits)\"/>"
        for row in 0..<table.rowCount {
            out += "<hp:tr>"
            for cell in table.cells.filter({ $0.row == row }).sorted(by: { $0.column < $1.column }) {
                let cellMargin = cell.margin ?? margin
                let vertical: String
                switch cell.verticalAlign {
                case .top: vertical = "TOP"
                case .center: vertical = "CENTER"
                case .bottom: vertical = "BOTTOM"
                }
                let cellWidth = cell.width.hwpUnits > 0 ? cell.width.hwpUnits
                    : table.columnWidths[cell.column..<min(table.columnWidths.count, cell.column + cell.columnSpan)].reduce(0) { $0 + $1.hwpUnits }
                out += "<hp:tc name=\"\" header=\"\(cell.isHeader ? 1 : 0)\" hasMargin=\"\(cell.margin == nil ? 0 : 1)\" protect=\"0\" editable=\"0\" dirty=\"0\" borderFillIDRef=\"\(cell.borderFillID ?? 1)\">"
                out += subList(cell.paragraphs, vertAlign: vertical, state: &state)
                out += "<hp:cellAddr colAddr=\"\(cell.column)\" rowAddr=\"\(cell.row)\"/>"
                out += "<hp:cellSpan colSpan=\"\(cell.columnSpan)\" rowSpan=\"\(cell.rowSpan)\"/>"
                out += "<hp:cellSz width=\"\(cellWidth)\" height=\"\(max(1, cell.height.hwpUnits))\"/>"
                out += "<hp:cellMargin left=\"\(cellMargin.left.hwpUnits)\" right=\"\(cellMargin.right.hwpUnits)\" top=\"\(cellMargin.top.hwpUnits)\" bottom=\"\(cellMargin.bottom.hwpUnits)\"/>"
                out += "</hp:tc>"
            }
            out += "</hp:tr>"
        }
        out += "</hp:tbl>"
        return out
    }

    func esc(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.count)
        for scalar in value.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            default:
                // XML 1.0 refuses most control characters.
                if scalar.value < 0x20 && scalar != "\t" && scalar != "\n" && scalar != "\r" { continue }
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
