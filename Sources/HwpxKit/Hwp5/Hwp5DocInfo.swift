// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One binary item the `DocInfo` stream declares.
struct Hwp5BinaryReference {
    /// The key of the item in the model, such as `BIN0001`.
    let key: String
    /// The path of the stream that holds the bytes.
    let streamPath: String
    /// The extension of the item, in lower case.
    let fileExtension: String
    /// Whether the stream is compressed: nil follows the document.
    let isCompressed: Bool?
}

/// Reads the `DocInfo` stream of a binary HWP 5.0 file into the header
/// part of the model: fonts, borders, character and paragraph properties,
/// tab stops, bullets, numberings and styles.
///
/// The stream holds the same things the header part of an HWPX package
/// holds, as records and not as elements. The reader fills the same model,
/// so a writer cannot tell which kind of file the document came from.
enum Hwp5DocInfoParser {
    /// The border widths of the format, in millimeters, by their index.
    static let borderWidths: [Double] = [
        0.1, 0.12, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5,
        0.6, 0.7, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0,
    ]

    static func parse(_ root: Hwp5Node, into document: inout Document) -> [Hwp5BinaryReference] {
        var binaries: [Hwp5BinaryReference] = []
        var fontCounts: [Int] = []
        var fontIndex = 0
        var borderFillIndex = 0
        var charShapeIndex = 0
        var tabDefIndex = 0
        var numberingIndex = 0
        var bulletIndex = 0
        var paraShapeIndex = 0
        var styleIndex = 0

        for node in root.descendants() {
            let data = node.data
            switch node.tag {
            case Hwp5Tag.idMappings:
                // The counts of what follows. The numbers at one through
                // seven are the counts of the fonts of the seven scripts.
                fontCounts = (1...7).map { data.i32($0 * 4) }
            case Hwp5Tag.binData:
                if let reference = binaryReference(data) {
                    binaries.append(reference)
                } else {
                    // The item keeps its place in the list, because a
                    // picture names an item by its place.
                    binaries.append(
                        Hwp5BinaryReference(key: "", streamPath: "", fileExtension: "", isCompressed: nil)
                    )
                }
            case Hwp5Tag.faceName:
                // The fonts come script by script, in the order of the
                // counts, and the identifier of a font is its place inside
                // its script.
                var script: Script?
                var identifier = fontIndex
                for (index, count) in fontCounts.enumerated() {
                    if identifier < count {
                        script = index < Script.allCases.count ? Script.allCases[index] : nil
                        break
                    }
                    identifier -= count
                }
                fontIndex += 1
                guard let script else { break }
                let name = data.lengthString(1).text
                document.fonts[script, default: [:]][identifier] = FontFace(name: name, kind: "TTF")
            case Hwp5Tag.borderFill:
                borderFillIndex += 1
                document.borderFills[borderFillIndex] = borderFill(data, id: borderFillIndex)
            case Hwp5Tag.charShape:
                document.charProps[charShapeIndex] = charShape(data, id: charShapeIndex)
                charShapeIndex += 1
            case Hwp5Tag.tabDef:
                document.tabDefs[tabDefIndex] = tabDef(data, id: tabDefIndex)
                tabDefIndex += 1
            case Hwp5Tag.numbering:
                numberingIndex += 1
                document.numberings[numberingIndex] = numbering(data, id: numberingIndex)
            case Hwp5Tag.bullet:
                bulletIndex += 1
                let code = data.u16(12)
                let text = code == 0 ? "" : String(decoding: [UInt16(code)], as: UTF16.self)
                var bullet = BulletDefinition(
                    id: bulletIndex,
                    text: text,
                    codePoint: code == 0 ? nil : code
                )
                // The head of the paragraph: bit 3 indents the lines after
                // the first, bit 4 measures the distance in HWP units.
                let attribute = data.u32(0)
                bullet.autoIndent = attribute & 0x8 != 0
                bullet.textOffsetIsPercent = attribute & 0x10 == 0
                bullet.textOffset = data.u16(6)
                document.bullets[bulletIndex] = bullet
            case Hwp5Tag.paraShape:
                document.paraProps[paraShapeIndex] = paraShape(data, id: paraShapeIndex)
                paraShapeIndex += 1
            case Hwp5Tag.style:
                document.styles[styleIndex] = style(data, id: styleIndex)
                styleIndex += 1
            default:
                break
            }
        }
        return binaries
    }

    // MARK: - Binary items

    /// A binary item that sits inside the file. An item that is a link to
    /// a file outside has no bytes here, so it gives nil.
    private static func binaryReference(_ data: Hwp5Bytes) -> Hwp5BinaryReference? {
        let attribute = data.u16(0)
        let kind = attribute & 0xF
        guard kind == 1 || kind == 2 else { return nil }
        let identifier = data.u16(2)
        let fileExtension = data.lengthString(4).text
        let hex = String(identifier, radix: 16, uppercase: true)
        let padded = String(repeating: "0", count: max(0, 4 - hex.count)) + hex
        let key = "BIN" + padded
        let compression = (attribute >> 4) & 0x3
        let isCompressed: Bool?
        switch compression {
        case 1: isCompressed = true
        case 2: isCompressed = false
        default: isCompressed = nil
        }
        return Hwp5BinaryReference(
            key: key,
            streamPath: "BinData/" + key + "." + fileExtension,
            fileExtension: fileExtension.lowercased(),
            isCompressed: isCompressed
        )
    }

    // MARK: - Borders

    /// The kind of a border line, from its number in the format.
    static func borderKind(_ value: Int) -> BorderKind {
        switch value {
        case 0: return .none
        case 1: return .solid
        case 2, 6: return .dashed
        case 3, 7: return .dotted
        case 4: return .dashDot
        case 5: return .dashDotDot
        case 8, 9, 10, 11: return .double
        case 12: return .wave
        case 13: return .doubleWave
        default: return .solid
        }
    }

    /// A border fill: two bytes of flags, then the left, right, top and
    /// bottom border and the diagonal, six bytes each, then the fill.
    private static func borderFill(_ data: Hwp5Bytes, id: Int) -> BorderFill {
        let sides: [BorderStyle.Side] = [.left, .right, .top, .bottom]
        var borders: [BorderStyle] = []
        for (index, side) in sides.enumerated() {
            let base = 2 + index * 6
            let widthIndex = data.u8(base + 1)
            borders.append(
                BorderStyle(
                    side: side,
                    kind: borderKind(data.u8(base)),
                    width: widthIndex < borderWidths.count ? borderWidths[widthIndex] : 0.1,
                    color: Hwp5Color.rgb(data.u32(base + 2))
                )
            )
        }
        var fill = BorderFill(id: id, borders: borders)
        // The fill starts after the four sides and the diagonal. Bit zero
        // of its flags says a colour follows.
        let fillFlags = data.u32(32)
        if fillFlags & 0x1 != 0, data.count >= 40 {
            fill.fillColor = Hwp5Color.optional(data.u32(36))
        }
        return fill
    }

    // MARK: - Character properties

    private static let underlineShapes = [
        "SOLID", "DASH", "DOT", "DASH_DOT", "DASH_DOT_DOT", "LONG_DASH", "CIRCLE",
        "DOUBLE_SLIM", "SLIM_THICK", "THICK_SLIM", "SLIM_THICK_SLIM",
    ]

    private static func charShape(_ data: Hwp5Bytes, id: Int) -> CharProps {
        var props = CharProps(id: id)
        for (index, script) in Script.allCases.enumerated() where index < 7 {
            props.fonts[script] = String(data.u16(index * 2))
            props.ratios[script] = data.u8(14 + index)
            props.spacings[script] = data.i8(21 + index)
            props.relativeSizes[script] = data.u8(28 + index)
            props.offsets[script] = data.i8(35 + index)
        }
        props.height = data.i32(42)
        let attribute = data.u32(46)
        props.italic = attribute & 0x1 != 0
        props.bold = attribute & 0x2 != 0
        switch (attribute >> 2) & 0x3 {
        case 1: props.underlineType = "BOTTOM"
        case 2: props.underlineType = "CENTER"
        case 3: props.underlineType = "TOP"
        default: props.underlineType = "NONE"
        }
        let shape = (attribute >> 4) & 0xF
        props.underlineShape = shape < underlineShapes.count ? underlineShapes[shape] : "SOLID"
        props.outline = (attribute >> 8) & 0x7 != 0
        props.shadow = (attribute >> 11) & 0x3 != 0
        if attribute & (1 << 15) != 0 {
            props.verticalAlign = 1
        } else if attribute & (1 << 16) != 0 {
            props.verticalAlign = 2
        }
        props.strikeout = (attribute >> 18) & 0x7 != 0
        props.textColor = Hwp5Color.rgb(data.u32(52))
        props.underlineColor = Hwp5Color.rgb(data.u32(56))
        props.shadeColor = Hwp5Color.optional(data.u32(60))
        if data.count >= 70 {
            let borderFillID = data.u16(68)
            props.borderFillID = borderFillID == 0 ? nil : borderFillID
        }
        return props
    }

    // MARK: - Paragraph properties

    /// The paragraph properties of the format.
    ///
    /// The format stores the margins, the indent and the space around a
    /// paragraph at twice their size. An HWPX file writes that same number
    /// as its fallback value and the true size next to it, and the model
    /// holds the true size, so the numbers are halved here.
    private static func paraShape(_ data: Hwp5Bytes, id: Int) -> ParaProps {
        var props = ParaProps(id: id)
        let attribute = data.u32(0)
        switch (attribute >> 2) & 0x7 {
        case 1: props.alignment = .left
        case 2: props.alignment = .right
        case 3: props.alignment = .center
        case 4, 5: props.alignment = .distribute
        default: props.alignment = .justify
        }
        props.snapToGrid = attribute & (1 << 8) != 0
        props.condense = (attribute >> 9) & 0x7F != 0
        props.widowControl = attribute & (1 << 16) != 0
        props.keepWithNext = attribute & (1 << 17) != 0
        props.keepLines = attribute & (1 << 18) != 0
        props.pageBreakBefore = attribute & (1 << 19) != 0
        props.autoSpaceLatin = attribute & (1 << 20) != 0
        props.autoSpaceDigits = attribute & (1 << 21) != 0
        switch (attribute >> 23) & 0x3 {
        case 1: props.heading = .outline
        case 2: props.heading = .number
        case 3: props.heading = .bullet
        default: props.heading = .none
        }
        props.bulletLevel = (attribute >> 25) & 0x7
        props.indentLeft = data.i32(4) / 2
        props.indentRight = data.i32(8) / 2
        props.indentFirstLine = data.i32(12) / 2
        props.spaceBefore = data.i32(16) / 2
        props.spaceAfter = data.i32(20) / 2
        props.tabDefID = data.u16(28)
        let headingID = data.u16(30)
        if props.heading == .bullet, headingID != 0 {
            props.bulletID = headingID
        }
        let borderFillID = data.u16(32)
        props.borderFillID = borderFillID == 0 ? nil : borderFillID

        // The line spacing. A file of version 5.0.2.5 or later stores the
        // kind and the value at the end of the record, an older one in the
        // first flags and after the space around the paragraph.
        let kind: Int
        let value: Int
        if data.count >= 54 {
            kind = data.u32(46) & 0x1F
            value = data.u32(50)
        } else {
            kind = attribute & 0x3
            value = data.i32(24)
        }
        switch kind {
        case 1:
            props.lineSpacingType = .fixed
            props.lineSpacingValue = value / 2
        case 2:
            props.lineSpacingType = .betweenFontLines
            props.lineSpacingValue = value / 2
        case 3:
            props.lineSpacingType = .betweenFontLinesAtLeast
            props.lineSpacingValue = value / 2
        default:
            props.lineSpacingType = .percent
            props.lineSpacingValue = value
        }
        return props
    }

    // MARK: - Tab stops, numberings and styles

    /// A tab definition: the flags, the count, then eight bytes per stop.
    /// A stop is stored at twice its place, like the margins.
    private static func tabDef(_ data: Hwp5Bytes, id: Int) -> TabDef {
        var definition = TabDef(id: id)
        let count = min(max(0, data.i32(4)), (max(0, data.count - 8)) / 8)
        for index in 0..<count {
            definition.positions.append(data.i32(8 + index * 8) / 2)
        }
        return definition
    }

    /// A numbering: seven levels, each with twelve bytes of settings and
    /// the text of the number.
    private static func numbering(_ data: Hwp5Bytes, id: Int) -> Numbering {
        var result = Numbering(id: id)
        var offset = 0
        for _ in 0..<7 {
            guard offset + 14 <= data.count else { break }
            let text = data.lengthString(offset + 12)
            result.levels.append(NumberingLevel(text: text.text))
            offset = text.next
        }
        return result
    }

    /// A style: its name, its English name, one byte of flags, the next
    /// style, the language and the paragraph and character properties.
    private static func style(_ data: Hwp5Bytes, id: Int) -> Style {
        let name = data.lengthString(0)
        let englishName = data.lengthString(name.next)
        let base = englishName.next
        let kind = data.u8(base) & 0x7
        return Style(
            id: id,
            name: name.text,
            kind: kind == 1 ? "CHARACTER" : "PARAGRAPH",
            charPropsID: data.u16(base + 6),
            paraPropsID: data.u16(base + 4)
        )
    }
}
