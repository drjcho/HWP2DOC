// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The character format of a run of a Word document, as the cascade of
/// the defaults, the styles and the run itself leaves it.
struct DocxRunFormat: Equatable {
    var ascii: String?
    var eastAsia: String?
    var asciiTheme: String?
    var eastAsiaTheme: String?
    var halfPoints = 20
    var bold = false
    var italic = false
    var underline: String?
    var strike = false
    var color: Int?
    var highlight: Int?
    var shade: Int?
    var vertAlign = 0
    var spacingTwips = 0
    var scale = 100
    var positionHalfPoints = 0
    var hidden = false
    var caps = false

    /// Applies a `w:rPr` element on top of the format.
    mutating func apply(_ rPr: DocxNode?) {
        guard let rPr else { return }
        for item in rPr.children {
            switch item.name {
            case "rFonts":
                if let value = item.attr("ascii") ?? item.attr("hAnsi") { ascii = value; asciiTheme = nil }
                else if let value = item.attr("asciiTheme") ?? item.attr("hAnsiTheme") { asciiTheme = value; ascii = nil }
                if let value = item.attr("eastAsia") { eastAsia = value; eastAsiaTheme = nil }
                else if let value = item.attr("eastAsiaTheme") { eastAsiaTheme = value; eastAsia = nil }
            case "sz":
                if let value = item.int("val") { halfPoints = value }
            case "b": bold = item.isOn
            case "i": italic = item.isOn
            case "strike", "dstrike": strike = item.isOn
            case "caps", "smallCaps": caps = item.isOn
            case "vanish": hidden = item.isOn
            case "u":
                let value = item.attr("val") ?? "single"
                underline = value == "none" ? nil : value
            case "color":
                if let value = item.attr("val"), value != "auto" { color = DocxColors.hex(value) } else { color = nil }
            case "highlight":
                if let value = item.attr("val") { highlight = value == "none" ? nil : DocxColors.highlight(value) }
            case "shd":
                if let value = item.attr("fill"), value != "auto" { shade = DocxColors.hex(value) }
            case "vertAlign":
                switch item.attr("val") {
                case "superscript": vertAlign = 1
                case "subscript": vertAlign = 2
                default: vertAlign = 0
                }
            case "spacing":
                spacingTwips = item.int("val") ?? 0
            case "w":
                scale = item.int("val") ?? 100
            case "position":
                positionHalfPoints = item.int("val") ?? 0
            default:
                break
            }
        }
    }
}

/// The paragraph format of a Word document, after the cascade.
struct DocxParaFormat: Equatable {
    var alignment = "left"
    var left = 0
    var right = 0
    var firstLine = 0
    var hanging = 0
    var before = 0
    var after = 0
    var beforeAuto = false
    var afterAuto = false
    var line = 240
    var lineRule = "auto"
    var keepNext = false
    var keepLines = false
    var pageBreakBefore = false
    var widowControl = true
    var contextualSpacing = false
    var numID: String?
    var numLevel = 0
    var tabs: [Int] = []
    var shade: Int?
    var snapToGrid = true

    mutating func apply(_ pPr: DocxNode?) {
        guard let pPr else { return }
        for item in pPr.children {
            switch item.name {
            case "jc":
                alignment = item.attr("val") ?? alignment
            case "ind":
                if let value = item.int("left") ?? item.int("start") { left = value }
                if let value = item.int("right") ?? item.int("end") { right = value }
                if let value = item.int("firstLine") { firstLine = value; hanging = 0 }
                if let value = item.int("hanging") { hanging = value; firstLine = 0 }
            case "spacing":
                if let value = item.int("before") { before = value }
                if let value = item.int("after") { after = value }
                if let value = item.attr("beforeAutospacing") { beforeAuto = value == "1" || value == "true" }
                if let value = item.attr("afterAutospacing") { afterAuto = value == "1" || value == "true" }
                if let value = item.int("line") { line = value }
                if let value = item.attr("lineRule") { lineRule = value }
            case "keepNext": keepNext = item.isOn
            case "keepLines": keepLines = item.isOn
            case "pageBreakBefore": pageBreakBefore = item.isOn
            case "widowControl": widowControl = item.isOn
            case "contextualSpacing": contextualSpacing = item.isOn
            case "snapToGrid": snapToGrid = item.isOn
            case "numPr":
                if let id = item.child("numId")?.attr("val") { numID = id }
                if let level = item.child("ilvl")?.int("val") { numLevel = level }
            case "tabs":
                for tab in item.all("tab") {
                    guard let position = tab.int("pos") else { continue }
                    if tab.attr("val") == "clear" {
                        tabs.removeAll { $0 == position }
                    } else if !tabs.contains(position) {
                        tabs.append(position)
                    }
                }
                tabs.sort()
            case "shd":
                if let value = item.attr("fill"), value != "auto" { shade = DocxColors.hex(value) }
            default:
                break
            }
        }
    }
}

/// The colours of the Word format.
enum DocxColors {
    static func hex(_ value: String) -> Int? {
        guard value.count == 6 else { return nil }
        return Int(value, radix: 16)
    }

    /// The colours of the highlight names of Word.
    static func highlight(_ name: String) -> Int? {
        let table: [String: Int] = [
            "yellow": 0xFFFF00, "green": 0x00FF00, "cyan": 0x00FFFF, "magenta": 0xFF00FF,
            "blue": 0x0000FF, "red": 0xFF0000, "darkBlue": 0x000080, "darkCyan": 0x008080,
            "darkGreen": 0x008000, "darkMagenta": 0x800080, "darkRed": 0x800000,
            "darkYellow": 0x808000, "darkGray": 0x808080, "lightGray": 0xC0C0C0, "black": 0x000000,
            "white": 0xFFFFFF,
        ]
        return table[name]
    }
}

/// The line height of a font in Word, as a share of its size, for the
/// single spacing of the `auto` rule. Word takes the ascent, the descent
/// and the gap of the font; Hangul takes a percent of the size, so the
/// percent of a paragraph is its factor of Word times the multiple.
enum DocxLineMetrics {
    static func factor(for font: String) -> Double {
        let key = font.lowercased().replacingOccurrences(of: " ", with: "")
        let table: [String: Double] = [
            "calibri": 1.2207, "calibrilight": 1.2207, "aptos": 1.2, "aptosdisplay": 1.2,
            "arial": 1.149, "timesnewroman": 1.149, "cambria": 1.172, "helvetica": 1.149,
            "malgungothic": 1.33, "맑은고딕": 1.33,
            "batang": 1.15, "바탕": 1.15, "batangche": 1.15, "바탕체": 1.15,
            "dotum": 1.15, "돋움": 1.15, "dotumche": 1.15, "돋움체": 1.15,
            "gulim": 1.15, "굴림": 1.15, "gulimche": 1.15, "굴림체": 1.15,
            "gungsuh": 1.15, "궁서": 1.15,
            "nanumgothic": 1.15, "나눔고딕": 1.15, "nanummyeongjo": 1.15, "나눔명조": 1.15,
            "applesdgothicneo": 1.2, "notosanskr": 1.448, "notoserifkr": 1.448,
            "garamond": 1.123, "georgia": 1.136, "verdana": 1.215, "tahoma": 1.207,
            "segoeui": 1.33, "centurygothic": 1.225, "consolas": 1.172, "couriernew": 1.133,
            "함초롬바탕": 1.0, "함초롬돋움": 1.0, "hcrbatang": 1.0, "hcrdotum": 1.0,
        ]
        return table[key] ?? 1.2
    }
}
