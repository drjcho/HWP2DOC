// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads the header part of a package. Section 6.2.
///
/// The header part carries the document settings, the fonts, the styles, the
/// bullets and the numberings. Everything the body refers to by identifier is
/// defined here.
struct HeaderParser {
    private let part: String

    init(part: String) {
        self.part = part
    }

    /// The document the header describes, and the unknown elements it found.
    func parse(
        data: Data,
        xml: XMLParsing,
        unknown: UnknownElementRecorder
    ) throws -> Document {
        var result = Document()
        var currentFontScript: Script?
        var currentCharProps: CharProps?
        var currentParaProps: ParaProps?
        var currentStyle: Style?
        var currentBullet: BulletDefinition?
        var currentNumbering: Numbering?
        var currentNumberingLevel: NumberingLevel?
        var currentTabDef: TabDef?
        var currentBorderFill: BorderFill?
        var pendingBorder: BorderStyle?
        var currentFontFace: FontFace?
        var fontFaceID: Int?
        var textBuffer = ""
        var inFontFaceName = false
        var unknownDepth = 0
        var inSwitch = false
        // Whether the switch the parser is inside gave a tab stop in its
        // case branch. The default branch repeats the stop in the old unit,
        // which is twice the HWPUNIT value, so it is read only as a fallback.
        var switchGaveTabStop = false
        var switchBranch = ""
        var caseParaPr: ParaProps?
        var defaultParaPr: ParaProps?

        /// The values of the branch being read, so the margin and the line
        /// spacing of one branch do not overwrite each other.
        func branchProps() -> ParaProps? {
            switch switchBranch {
            case "case": return caseParaPr ?? currentParaProps
            case "default": return defaultParaPr ?? currentParaProps
            default: return currentParaProps
            }
        }

        func storeBranch(_ props: ParaProps) {
            switch switchBranch {
            case "case": caseParaPr = props
            case "default": defaultParaPr = props
            default: break
            }
        }

        /// Records the attributes the reader does not know. Section 6.3.
        func recordUnknownAttributes(of element: XMLElement) {
            let known = HWPXAttributes.known(of: element.xmlName)
            for name in element.attributes.keys.sorted() where !known.contains(name) {
                unknown.record(
                    attributeName: name,
                    elementName: element.name,
                    part: part,
                    path: element.path
                )
            }
        }

        try xml.parse(data, maximumDepth: 256) { event in
            switch event {
            case .start(let element):
                let known = Self.knownElements.contains(element.xmlName)
                if unknownDepth > 0 {
                    // The parser is inside an unknown element. The whole
                    // subtree is skipped.
                    if !known { unknownDepth += 1 }
                    return
                }
                if !known {
                    unknown.record(elementName: element.name, part: part, path: element.path)
                    // The attributes of an unknown element go with the
                    // element: they are part of the subtree the reader skips.
                    unknownDepth += 1
                    return
                }
                recordUnknownAttributes(of: element)
                // A real file writes the margins of a paragraph and the fill
                // of a border fill as children in the core namespace.
                if element.namespace == HWPXNamespace.core {
                    switch element.localName {
                    case "intent", "left", "right", "prev", "next":
                        guard currentParaProps != nil else { break }
                        let value = element.intAttribute("value", default: 0)
                        if inSwitch {
                            if var props = branchProps() {
                                Self.setMargin(&props, side: element.localName, value: value)
                                storeBranch(props)
                            }
                        } else if var props = currentParaProps {
                            Self.setMargin(&props, side: element.localName, value: value)
                            currentParaProps = props
                        }
                    case "winBrush":
                        if let color = Self.optionalColor(element.attribute("faceColor")) {
                            currentBorderFill?.fillColor = color
                        }
                    default:
                        break
                    }
                    return
                }
                switch element.localName {
                case "fontface":
                    currentFontFace = FontFace(name: "")
                    fontFaceID = element.intAttribute("id")
                    currentFontScript = Self.script(ofLanguage: element.attribute("lang"))
                case "font":
                    // A real file: one hh:font per face, under the hh:fontface
                    // of its script.
                    if let face = element.attribute("face"),
                       let id = element.intAttribute("id"),
                       let script = currentFontScript {
                        result.fonts[script, default: [:]][id] = FontFace(
                            name: face,
                            kind: element.attribute("type", default: ""),
                            isEmbedded: element.attribute("isEmbedded", default: "0") == "1"
                        )
                    }
                case "fontRef":
                    for script in Script.allCases {
                        if let value = element.attribute(script.rawValue) {
                            currentCharProps?.fonts[script] = value
                        }
                    }
                case "ratio":
                    for script in Script.allCases {
                        if let value = element.intAttribute(script.rawValue) {
                            currentCharProps?.ratios[script] = value
                        }
                    }
                case "spacing":
                    for script in Script.allCases {
                        if let value = element.intAttribute(script.rawValue) {
                            currentCharProps?.spacings[script] = value
                        }
                    }
                case "relSz":
                    for script in Script.allCases {
                        if let value = element.intAttribute(script.rawValue) {
                            currentCharProps?.relativeSizes[script] = value
                        }
                    }
                case "offset":
                    for script in Script.allCases {
                        if let value = element.intAttribute(script.rawValue) {
                            currentCharProps?.offsets[script] = value
                        }
                    }
                case "bold":
                    currentCharProps?.bold = true
                case "italic":
                    currentCharProps?.italic = true
                case "underline":
                    currentCharProps?.underlineType = element.attribute("type", default: "NONE")
                    currentCharProps?.underlineShape = element.attribute("shape", default: "")
                    if let color = Self.optionalColor(element.attribute("color")) {
                        currentCharProps?.underlineColor = color
                    }
                case "strikeout":
                    currentCharProps?.strikeout = Self.isStrikeout(element.attribute("shape", default: "NONE"))
                case "outline":
                    currentCharProps?.outline = element.attribute("type", default: "NONE") != "NONE"
                case "shadow":
                    currentCharProps?.shadow = element.attribute("type", default: "NONE") != "NONE"
                case "supscript":
                    currentCharProps?.verticalAlign = 1
                case "subscript":
                    currentCharProps?.verticalAlign = 2
                case "align":
                    if let value = element.attribute("horizontal"),
                       let alignment = Self.alignment(value) {
                        currentParaProps?.alignment = alignment
                    }
                case "heading":
                    let type = element.attribute("type", default: "NONE")
                    if type == "BULLET" {
                        currentParaProps?.heading = .bullet
                        currentParaProps?.bulletID = element.intAttribute("idRef")
                    } else if type == "OUTLINE" {
                        currentParaProps?.heading = .outline
                    } else if type == "NUMBER" {
                        currentParaProps?.heading = .number
                    }
                    if let level = element.intAttribute("level") {
                        currentParaProps?.bulletLevel = level
                    }
                case "autoSpacing":
                    currentParaProps?.autoSpaceLatin = element.attribute("eAsianEng", default: "0") == "1"
                    currentParaProps?.autoSpaceDigits = element.attribute("eAsianNum", default: "0") == "1"
                case "breakSetting":
                    currentParaProps?.keepWithNext = element.attribute("keepWithNext", default: "0") == "1"
                    currentParaProps?.keepLines = element.attribute("keepLines", default: "0") == "1"
                    currentParaProps?.widowControl = element.attribute("widowOrphan", default: "0") == "1"
                    if element.attribute("pageBreakBefore", default: "0") == "1" {
                        currentParaProps?.pageBreakBefore = true
                    }
                    if let word = element.attribute("breakNonLatinWord") {
                        currentParaProps?.breakSetting = word
                    }
                case "leftBorder", "rightBorder", "topBorder", "bottomBorder":
                    currentBorderFill?.borders.append(Self.realBorder(from: element))
                case "tabPr":
                    currentTabDef = TabDef(id: element.intAttribute("id", default: 0))
                case "tabItem":
                    if let position = element.intAttribute("pos") {
                        if inSwitch, switchBranch == "default" {
                            if !switchGaveTabStop {
                                currentTabDef?.positions.append(position / 2)
                            }
                        } else {
                            currentTabDef?.positions.append(position)
                            if inSwitch { switchGaveTabStop = true }
                        }
                    }
                case "fontname":
                    inFontFaceName = true
                case "charPr":
                    var props = CharProps(id: element.intAttribute("id", default: 0))
                    applyCharPr(&props, element: element)
                    currentCharProps = props
                case "paraPr":
                    var props = ParaProps(id: element.intAttribute("id", default: 0))
                    applyParaPr(&props, element: element)
                    currentParaProps = props
                case "switch":
                    inSwitch = true
                    switchBranch = ""
                    switchGaveTabStop = false
                case "case":
                    switchBranch = "case"
                case "default":
                    switchBranch = "default"
                case "margin":
                    guard inSwitch, var props = branchProps() else { break }
                    applySwitchMargin(&props, element: element)
                    storeBranch(props)
                case "lineSpacing":
                    guard inSwitch, var props = branchProps() else { break }
                    if let type = element.attribute("type").flatMap(Self.lineSpacingType) {
                        props.lineSpacingType = type
                    }
                    props.lineSpacingValue = element.intAttribute("value", default: props.lineSpacingValue)
                    storeBranch(props)
                case "style":
                    currentStyle = Style(
                        id: element.intAttribute("id", default: 0),
                        name: element.attribute("name", default: ""),
                        kind: Self.styleKind(element.attribute("type", default: "PARAGRAPH"))
                    )
                case "bullet":
                    currentBullet = BulletDefinition(id: element.intAttribute("id", default: 0))
                case "paraHead":
                    if currentNumberingLevel == nil, var bullet = currentBullet {
                        bullet.autoIndent = element.attribute("autoIndent", default: "0") == "1"
                        bullet.textOffset = element.intAttribute("textOffset", default: 50)
                        bullet.textOffsetIsPercent = element.attribute("textOffsetType", default: "PERCENT") == "PERCENT"
                        currentBullet = bullet
                    }
                case "numbering":
                    currentNumbering = Numbering(id: element.intAttribute("id", default: 0))
                case "level":
                    currentNumberingLevel = NumberingLevel()
                case "tabDef":
                    currentTabDef = TabDef(id: element.intAttribute("id", default: 0))
                case "borderFill":
                    currentBorderFill = BorderFill(id: element.intAttribute("id", default: 0))
                case "left", "right", "top", "bottom", "horizontal", "vertical":
                    pendingBorder = Self.borderStyle(from: element)
                case "slash":
                    // The slash element carries the diagonals of the
                    // definition: the one from the top left to the bottom
                    // right, and the one from the top right to the bottom
                    // left.
                    let kind = BorderKind(rawValue: element.attribute("type", default: "NONE")) ?? .none
                    guard kind != .none else { break }
                    let style = BorderStyle(kind: kind, width: 0, color: 0x000000)
                    let crooked = element.attribute("Crooked", default: "0") == "1"
                    if crooked {
                        currentBorderFill?.diagonalUp = style
                    } else {
                        currentBorderFill?.diagonalDown = style
                    }
                case "refList":
                    break
                default:
                    break
                }
            case .text(let text):
                textBuffer += text
                if inFontFaceName {
                    currentFontFace?.name += text
                }
            case .end(let element):
                let known = Self.knownElements.contains(element.xmlName)
                if unknownDepth > 0 {
                    // The parser is inside an unknown element. The end of a
                    // known element inside it is not read either.
                    if !known { unknownDepth = max(0, unknownDepth - 1) }
                    textBuffer = ""
                    return
                }
                if !known {
                    unknownDepth = max(0, unknownDepth - 1)
                    textBuffer = ""
                    return
                }
                switch element.localName {
                case "fontface":
                    if var face = currentFontFace, let id = fontFaceID {
                        for script in Script.allCases {
                            result.fonts[script, default: [:]][id] = face
                        }
                    }
                    currentFontFace = nil
                    fontFaceID = nil
                    inFontFaceName = false
                case "fontname":
                    inFontFaceName = false
                case "charPr":
                    if let props = currentCharProps {
                        result.charProps[props.id] = props
                    }
                    currentCharProps = nil
                case "paraPr":
                    if var props = currentParaProps {
                        // The switch rule of section 5, quirk 1: the case
                        // branch wins, and the default branch is halved.
                        if let caseProps = caseParaPr {
                            props.indentFirstLine = caseProps.indentFirstLine
                            props.indentLeft = caseProps.indentLeft
                            props.indentRight = caseProps.indentRight
                            props.spaceBefore = caseProps.spaceBefore
                            props.spaceAfter = caseProps.spaceAfter
                            props.lineSpacingType = caseProps.lineSpacingType
                            props.lineSpacingValue = caseProps.lineSpacingValue
                        } else if let defaultProps = defaultParaPr {
                            props.indentFirstLine = defaultProps.indentFirstLine / 2
                            props.indentLeft = defaultProps.indentLeft / 2
                            props.indentRight = defaultProps.indentRight / 2
                            props.spaceBefore = defaultProps.spaceBefore / 2
                            props.spaceAfter = defaultProps.spaceAfter / 2
                            props.lineSpacingType = defaultProps.lineSpacingType
                            props.lineSpacingValue = defaultProps.lineSpacingValue
                        }
                        result.paraProps[props.id] = props
                    }
                    currentParaProps = nil
                    caseParaPr = nil
                    defaultParaPr = nil
                case "switch":
                    inSwitch = false
                    switchBranch = ""
                case "style":
                    if var style = currentStyle {
                        style.charPropsID = element.intAttribute("charPrIDRef")
                        style.paraPropsID = element.intAttribute("paraPrIDRef")
                        style.basedOn = element.intAttribute("basedOn")
                        style.linkedWith = element.intAttribute("linkStyleIDRef")
                        result.styles[style.id] = style
                    }
                    currentStyle = nil
                case "bullet":
                    if var bullet = currentBullet {
                        bullet.text = element.attribute("text") ?? element.attribute("char") ?? ""
                        bullet.codePoint = Self.codePoint(of: bullet.text)
                        bullet.fontName = element.attribute("fontRef", default: "")
                        result.bullets[bullet.id] = bullet
                    }
                    currentBullet = nil
                case "numbering":
                    if var numbering = currentNumbering {
                        result.numberings[numbering.id] = numbering
                    }
                    currentNumbering = nil
                case "level":
                    if var level = currentNumberingLevel {
                        level.text = element.attribute("text", default: "")
                        level.indent = element.intAttribute("indent", default: 0)
                        level.margin = element.intAttribute("margin", default: 0)
                        currentNumbering?.levels.append(level)
                    }
                    currentNumberingLevel = nil
                case "tabDef":
                    if var tabDef = currentTabDef {
                        tabDef.positions = Self.tabPositions(from: element)
                        result.tabDefs[tabDef.id] = tabDef
                    }
                    currentTabDef = nil
                case "tabPr":
                    if let tabDef = currentTabDef {
                        result.tabDefs[tabDef.id] = tabDef
                    }
                    currentTabDef = nil
                case "borderFill":
                    if var fill = currentBorderFill {
                        fill.fillName = element.attribute("fill", default: "")
                        result.borderFills[fill.id] = fill
                    }
                    currentBorderFill = nil
                case "left", "right", "top", "bottom", "horizontal", "vertical":
                    if let border = pendingBorder {
                        currentBorderFill?.borders.append(border)
                    }
                    pendingBorder = nil
                default:
                    break
                }
                textBuffer = ""
            }
        }
        return result
    }

    /// The elements the reader knows in a header part.
    ///
    /// A name is a namespace and a local name. The prefix of an element never
    /// takes part in the match.
    static let knownElements: Set<HWPXNamespace.Name> = [
        .head("head"), .head("beginNum"), .head("refList"), .head("fontfaces"),
        .head("fontface"), .head("fontname"), .head("fontScripts"), .head("font"),
        .head("borderfills"),
        // The names of a real file.
        .head("borderFills"), .head("leftBorder"), .head("rightBorder"),
        .head("topBorder"), .head("bottomBorder"), .head("diagonal"), .head("backSlash"),
        .head("fontRef"), .head("ratio"), .head("spacing"), .head("relSz"), .head("offset"),
        .head("bold"), .head("italic"), .head("underline"), .head("strikeout"),
        .head("outline"), .head("shadow"), .head("emboss"), .head("engrave"),
        .head("supscript"), .head("subscript"),
        .head("align"), .head("heading"), .head("breakSetting"), .head("autoSpacing"),
        .head("border"), .head("margin"), .head("lineSpacing"),
        .head("tabPr"), .head("tabItem"), .head("typeInfo"), .head("substFont"),
        .head("paraHead"),
        .core("intent"), .core("left"), .core("right"), .core("prev"), .core("next"),
        .core("fillBrush"), .core("winBrush"),
        .head("borderFill"), .head("slash"), .head("left"), .head("right"),
        .head("top"),
        .head("bottom"), .head("horizontal"), .head("vertical"), .head("cellMargin"),
        .head("charProperties"), .head("charPr"), .head("tabProperties"),
        .head("tabDef"),
        .head("tab"), .head("numberings"), .head("numbering"), .head("level"),
        .head("paraProperties"),
        .head("paraPr"), .head("styles"), .head("style"), .head("bullets"),
        .head("bullet"),
        .head("placeHolder"), .head("embeddedFontList"), .head("embeddedFont"),
        .head("memoryRecordList"), .head("forbiddenWordList"),
        .head("layoutCompatibility"),
        .head("compatibleDocument"), .head("docInfo"), .head("summary"),
        .head("title"),
        .head("subject"), .head("author"), .head("keywords"), .head("creationDate"),
        .head("modificationDate"), .head("lastPrintedDate"), .head("revisionNumber"),
        .head("totalPageCount"), .head("distributeDocInfo"), .head("conveyorToDocInfo"),
        .head("editConfig"), .head("secPr"), .head("footNotePr"),
        .paragraph("switch"), .paragraph("case"), .paragraph("default"),
        .paragraph("margin"), .paragraph("lineSpacing"),
        .head("endNotePr"),
        .head("curvesegment"),
        .head("curveSegment"), .head("rect"), .head("form"), .head("checkbox"),
        .head("dropCap"), .head("equation"), .head("textWrap"), .head("imgRect"),
    ]

    // MARK: - Attribute readers

    private func applyCharPr(_ props: inout CharProps, element: XMLElement) {
        props.height = element.intAttribute("height", default: props.height)
        props.textColor = Self.color(
            element.attribute("textColor") ?? element.attribute("color"),
            fallback: props.textColor
        )
        props.shadeColor = Self.optionalColor(element.attribute("shadeColor"))
        props.bold = element.attribute("bold", default: "0") == "1"
        props.italic = element.attribute("italic", default: "0") == "1"
        props.strikeout = element.attribute("strikeout", default: "0") == "1"
        props.outline = element.attribute("outline", default: "0") == "1"
        props.shadow = element.attribute("shadow", default: "0") == "1"
        props.underlineType = element.attribute("underline", default: props.underlineType)
        props.underlineShape = element.attribute("underlineShape", default: props.underlineShape)
        props.underlineColor = Self.color(element.attribute("underlineColor"), fallback: props.underlineColor)
        props.verticalAlign = element.intAttribute("vertAlign", default: props.verticalAlign)
        props.borderFillID = element.intAttribute("borderFillIDRef")
        for script in Script.allCases {
            if let value = element.attribute(script.rawValue + "fontRef") {
                props.fonts[script] = value
            }
            if let value = element.intAttribute(script.rawValue + "ratio") {
                props.ratios[script] = value
            }
            if let value = element.intAttribute(script.rawValue + "spacing") {
                props.spacings[script] = value
            }
            if let value = element.intAttribute(script.rawValue + "relSz") {
                props.relativeSizes[script] = value
            }
            if let value = element.intAttribute(script.rawValue + "offset") {
                props.offsets[script] = value
            }
        }
    }

    /// The margins of one branch of an `hp:switch`.
    private func applySwitchMargin(_ props: inout ParaProps, element: XMLElement) {
        props.indentFirstLine = element.intAttribute("indentFirstLine", default: props.indentFirstLine)
        props.indentLeft = element.intAttribute("indentLeft", default: props.indentLeft)
        props.indentRight = element.intAttribute("indentRight", default: props.indentRight)
        props.spaceBefore = element.intAttribute("spaceBefore", default: props.spaceBefore)
        props.spaceAfter = element.intAttribute("spaceAfter", default: props.spaceAfter)
    }

    private func applyParaPr(_ props: inout ParaProps, element: XMLElement) {
        if let value = element.attribute("align") {
            props.alignment = Self.alignment(value) ?? props.alignment
        }
        if let value = element.attribute("heading") {
            props.heading = Self.heading(value) ?? props.heading
        }
        if let value = element.attribute("lineSpacingType") {
            props.lineSpacingType = Self.lineSpacingType(value) ?? props.lineSpacingType
        }
        props.lineSpacingValue = element.intAttribute("lineSpacing", default: props.lineSpacingValue)
        props.bulletID = element.intAttribute("bulletIDRef")
        props.bulletLevel = element.intAttribute("bulletLevel", default: props.bulletLevel)
        props.pageBreakBefore = element.attribute("pageBreak", default: "0") == "1"
        props.columnBreakBefore = element.attribute("columnBreak", default: "0") == "1"
        props.breakSetting = element.attribute("breakSetting", default: props.breakSetting)
        props.keepLines = element.attribute("keepLines", default: "0") == "1"
        props.widowControl = element.attribute("widowControl", default: "1") == "1"
        props.indentFirstLine = element.intAttribute("indentFirstLine", default: props.indentFirstLine)
        props.indentLeft = element.intAttribute("indentLeft", default: props.indentLeft)
        props.indentRight = element.intAttribute("indentRight", default: props.indentRight)
        props.spaceBefore = element.intAttribute("spaceBefore", default: props.spaceBefore)
        props.spaceAfter = element.intAttribute("spaceAfter", default: props.spaceAfter)
        props.condense = element.attribute("condense", default: "0") == "1"
        props.snapToGrid = element.attribute("snapToGrid", default: "1") == "1"
        props.tabDefID = element.intAttribute("tabDefIDRef") ?? element.intAttribute("tabPrIDRef")
        props.borderFillID = element.intAttribute("borderFillIDRef")
    }

    // MARK: - Value readers

    /// The switch rule of section 5, quirk 1. The `hp:case` branch wins when
    /// it is there. When only `hp:default` exists, its margin values are
    /// halved, because the default branch carries twice the value of the case
    /// branch.
    static func switchMargins(caseValue: Int?, defaultValue: Int?) -> Int? {
        if let caseValue { return caseValue }
        guard let defaultValue else { return nil }
        return defaultValue / 2
    }

    /// The script of an `hh:fontface` of a real file, from its `lang`.
    static func script(ofLanguage value: String?) -> Script? {
        switch value {
        case "HANGUL": return .hangul
        case "LATIN": return .latin
        case "HANJA": return .hanja
        case "JAPANESE": return .japanese
        case "OTHER": return .other
        case "SYMBOL": return .symbol
        case "USER": return .user
        default: return nil
        }
    }

    /// One margin of a paragraph, from a child of `hh:margin` in a real file.
    static func setMargin(_ props: inout ParaProps, side: String, value: Int) {
        switch side {
        case "intent": props.indentFirstLine = value
        case "left": props.indentLeft = value
        case "right": props.indentRight = value
        case "prev": props.spaceBefore = value
        case "next": props.spaceAfter = value
        default: break
        }
    }

    /// The kind of a style. A real file writes PARA and CHAR.
    static func styleKind(_ value: String) -> String {
        switch value {
        case "PARA": return "PARAGRAPH"
        case "CHAR": return "CHARACTER"
        default: return value
        }
    }

    /// Whether the shape of an `hh:strikeout` strikes the text out. A real
    /// file writes the shape 3D on character properties that are not struck
    /// out, so only the line shapes count.
    static func isStrikeout(_ shape: String) -> Bool {
        switch shape {
        case "NONE", "3D", "": return false
        default: return true
        }
    }

    /// The kind of a border line, from the `type` of a real file.
    static func realBorderKind(_ value: String) -> BorderKind {
        switch value {
        case "NONE": return .none
        case "SOLID": return .solid
        case "DASH", "LONG_DASH": return .dashed
        case "DOT", "CIRCLE": return .dotted
        case "DASH_DOT": return .dashDot
        case "DASH_DOT_DOT": return .dashDotDot
        case "DOUBLE_SLIM", "SLIM_THICK", "THICK_SLIM", "SLIM_THICK_SLIM": return .double
        case "WAVE": return .wave
        case "DOUBLEWAVE": return .doubleWave
        default: return BorderKind(rawValue: value) ?? .solid
        }
    }

    /// A border of a border fill of a real file: `hh:leftBorder` and the
    /// other three sides, each with `type`, `width` and `color`.
    static func realBorder(from element: XMLElement) -> BorderStyle {
        let side: BorderStyle.Side
        switch element.localName {
        case "rightBorder": side = .right
        case "topBorder": side = .top
        case "bottomBorder": side = .bottom
        default: side = .left
        }
        return BorderStyle(
            side: side,
            kind: realBorderKind(element.attribute("type", default: "NONE")),
            width: millimeters(element.attribute("width")),
            color: element.attribute("color").flatMap { parseColor($0) } ?? 0x000000
        )
    }

    static func alignment(_ value: String) -> TextAlignment? {
        switch value {
        case "JUSTIFY": return .justify
        case "LEFT": return .left
        case "RIGHT": return .right
        case "CENTER": return .center
        case "DISTRIBUTE": return .distribute
        default: return nil
        }
    }

    static func heading(_ value: String) -> HeadingKind? {
        switch value {
        case "NONE": return .none
        case "OUTLINE": return .outline
        case "NUMBER": return .number
        case "BULLET": return .bullet
        default: return nil
        }
    }

    static func lineSpacingType(_ value: String) -> LineSpacingType? {
        switch value {
        case "PERCENT": return .percent
        case "FIXED": return .fixed
        case "BETWEEN_FONT_LINES": return .betweenFontLines
        case "BETWEEN_FONT_LINES_AT_LEAST": return .betweenFontLinesAtLeast
        case "BETWEEN_FONT_LINES_WITH_EXTRA": return .betweenFontLinesWithExtra
        case "INHERIT_FROM_LINKED_STYLE": return .inheritFromLinkedStyle
        case "ONLY_IN_FIXED": return .onlyInFixed
        default: return nil
        }
    }

    static func color(_ value: String?, fallback: Int) -> Int {
        guard let value else { return fallback }
        return parseColor(value) ?? fallback
    }

    static func optionalColor(_ value: String?) -> Int? {
        guard let value else { return nil }
        return parseColor(value)
    }

    /// A colour is written as a 6 digit hex number, with or without a hash.
    static func parseColor(_ value: String) -> Int? {
        var text = value.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let number = Int(text, radix: 16) else { return nil }
        return number
    }

    /// The code point of a bullet character, which may be a private use one.
    static func codePoint(of text: String) -> Int? {
        guard let scalar = text.unicodeScalars.first else { return nil }
        return Int(scalar.value)
    }

    private static func tabPositions(from element: XMLElement) -> [Int] {
        guard let raw = element.attribute("tab") else { return [] }
        return raw.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    }

    /// A border of a border fill. The width is written in millimeters.
    static func borderStyle(from element: XMLElement) -> BorderStyle {
        BorderStyle(
            side: Self.borderSide(from: element.name),
            kind: BorderKind(rawValue: element.attribute("borderType", default: "NONE")) ?? .none,
            width: Self.millimeters(element.attribute("width")),
            color: element.attribute("color").flatMap { parseColor($0) } ?? 0x000000
        )
    }

    /// The side a border element sits on.
    ///
    /// The element name carries the side, so a writer knows which edge of the
    /// table or the cell the line belongs to.
    static func borderSide(from elementName: String) -> BorderStyle.Side {
        switch elementName {
        case "hh:left": return .left
        case "hh:right": return .right
        case "hh:top": return .top
        case "hh:bottom": return .bottom
        case "hh:horizontal": return .horizontal
        case "hh:vertical": return .vertical
        default: return .left
        }
    }

    /// A width written as "0.12 mm". The number is the width in millimeters.
    static func millimeters(_ value: String?) -> Double {
        guard let value else { return 0 }
        let parts = value.split(separator: " ")
        guard let number = parts.first else { return 0 }
        return Double(number) ?? 0
    }
}
