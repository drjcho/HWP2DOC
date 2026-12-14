// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The script class of a character, and the Korean punctuation rules of the
/// line breaking. Section 9, the line breaking.
///
/// The rules are the standard Korean ones:
///
/// - a character that may not open a line stays on the line it is on, so it
///   moves down with the character before it;
/// - a character that may not close a line moves down to the next line, so
///   the line before it never ends with it.
enum ScriptClassifier {
    /// The characters that may not open a line.
    ///
    /// These are the closing marks of the Korean typography: a closing
    /// bracket, a closing quote, and the small letters that follow them.
    static let cannotStartLine: Set<Character> = [
        ")", "]", "}", "〉", "》", "」", "』", "】", "〕", "｝", "）",
        "”", "’", "〉", "】", "〕", "》", "」", "』",
        "ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "っ", "ゃ", "ゅ", "ょ", "ゎ", "ゕ", "ゖ",
        "ァ", "ィ", "ゥ", "ェ", "ォ", "ッ", "ャ", "ュ", "ョ", "ヮ", "ヵ", "ヶ",
        "%", "‰", "℃", "℉", "°", "″", "′", "＄", "￦", "％",
    ]

    /// The characters that may not close a line.
    ///
    /// These are the opening marks of the Korean typography: an opening
    /// bracket, an opening quote, and the currency and percent signs that
    /// open an amount.
    static let cannotEndLine: Set<Character> = [
        "(", "[", "{", "〈", "《", "「", "『", "【", "〔", "｛", "（",
        "“", "‘", "＄", "￦", "%",
    ]

    /// The script class of a character.
    ///
    /// The classes are the ones the model carries: hangul, latin, hanja,
    /// japanese, symbol and other. A character no class claims is `other`,
    /// which takes the font the document gives for that class.
    static func script(of character: Character) -> HwpxScript {
        guard let scalar = character.unicodeScalars.first else { return .other }
        let value = scalar.value

        // Hangul syllables, jamo and the compatibility jamo.
        if (0xAC00...0xD7A3).contains(value) { return .hangul }
        if (0x1100...0x11FF).contains(value) { return .hangul }
        if (0x3130...0x318F).contains(value) { return .hangul }
        if (0xA960...0xA97F).contains(value) { return .hangul }
        if (0xD7B0...0xD7FF).contains(value) { return .hangul }
        if (0xFFA0...0xFFDC).contains(value) { return .hangul }

        // Hanja, the Chinese characters of the CJK unified ideographs.
        if (0x4E00...0x9FFF).contains(value) { return .hanja }
        if (0x3400...0x4DBF).contains(value) { return .hanja }
        if (0xF900...0xFAFF).contains(value) { return .hanja }

        // Japanese kana.
        if (0x3040...0x309F).contains(value) { return .japanese }
        if (0x30A0...0x30FF).contains(value) { return .japanese }
        if (0x31F0...0x31FF).contains(value) { return .japanese }
        if (0xFF66...0xFF9D).contains(value) { return .japanese }

        // Latin, the letters, the digits and the marks that go with them.
        if (0x0041...0x005A).contains(value) { return .latin }
        if (0x0061...0x007A).contains(value) { return .latin }
        if (0x0030...0x0039).contains(value) { return .latin }
        if (0x00C0...0x024F).contains(value) { return .latin }
        if (0x1E00...0x1EFF).contains(value) { return .latin }

        // Symbols: the punctuation, the marks and the symbols that are not
        // letters of a script.
        if (0x2000...0x206F).contains(value) { return .symbol }
        if (0x20A0...0x20CF).contains(value) { return .symbol }
        if (0x2190...0x21FF).contains(value) { return .symbol }
        if (0x2200...0x22FF).contains(value) { return .symbol }
        if (0x2500...0x27BF).contains(value) { return .symbol }
        if (0x3000...0x303F).contains(value) { return .symbol }
        if (0xFF01...0xFF20).contains(value) { return .symbol }
        if (0xFF3B...0xFF40).contains(value) { return .symbol }
        if (0xFF5B...0xFF65).contains(value) { return .symbol }

        return .other
    }

    /// Whether a character may open a line.
    static func mayStartLine(_ character: Character) -> Bool {
        !cannotStartLine.contains(character)
    }

    /// Whether a character may close a line.
    static func mayEndLine(_ character: Character) -> Bool {
        !cannotEndLine.contains(character)
    }

    /// Whether a character is a space.
    ///
    /// The spaces of the line breaking are the spaces of the text and the
    /// tabs. A tab is a break opportunity of its own.
    static func isSpace(_ character: Character) -> Bool {
        character == " " || character == "\t"
    }
}

/// The script class of a character, as the model names it.
///
/// The model carries the classes as `HwpxKit.Script`, which also has a
/// `user` class for the private use area. The classifier never returns
/// `user`: a private use character is a symbol of the document, and the
/// document gives it a font of its own.
enum HwpxScript: Equatable, Sendable {
    case hangul
    case latin
    case hanja
    case japanese
    case symbol
    case other

    /// The script class of the model this class names.
    var modelScript: HwpxKit.Script {
        switch self {
        case .hangul: return .hangul
        case .latin: return .latin
        case .hanja: return .hanja
        case .japanese: return .japanese
        case .symbol: return .symbol
        case .other: return .other
        }
    }
}
