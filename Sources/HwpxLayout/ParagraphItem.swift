// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// One item of a paragraph: a run of text, a tab, a line break, or the
/// bullet of the paragraph.
///
/// The text of a paragraph is split into items, so a run carries the font,
/// the width ratio and the letter spacing of its own script class, and a
/// tab or a line break is an item of its own.
struct ParagraphItem {
    /// What the item is.
    var kind: ParagraphItemKind
    /// The run of the item.
    var run: StyledRun

    init(kind: ParagraphItemKind, run: StyledRun) {
        self.kind = kind
        self.run = run
    }
}

/// What an item of a paragraph is.
enum ParagraphItemKind {
    /// A run of text.
    case text
    /// A tab.
    case tab
    /// A line break.
    case lineBreak
    /// The bullet of the paragraph.
    case bullet
}

/// The offsets of the items of a paragraph in its text.
///
/// The offset counts the code units of the text, which is the rule of
/// `textPos` of section 5: the text counts its code units, an inline
/// control counts 8 and a tab or a line break counts 1.
enum ParagraphOffsets {
    /// The offset and the length of each item of a paragraph, and the
    /// position of the end of the text.
    ///
    /// The end of the text is the position after the last item, which is
    /// not the sum of the lengths: a line break takes a position of its
    /// own and is not an item of the text.
    static func of(
        _ items: [ParagraphItem]
    ) -> (offsets: [(run: StyledRun, offset: Int, length: Int)], end: Int) {
        var result: [(run: StyledRun, offset: Int, length: Int)] = []
        var offset = 0
        for item in items {
            switch item.kind {
            case .text, .bullet:
                let length = item.run.text.utf16.count
                result.append((run: item.run, offset: offset, length: length))
                offset += length
            case .tab:
                result.append((run: item.run, offset: offset, length: TextPosition.breakWidth))
                offset += TextPosition.breakWidth
            case .lineBreak:
                offset += TextPosition.breakWidth
            }
        }
        return (result, offset)
    }
}
