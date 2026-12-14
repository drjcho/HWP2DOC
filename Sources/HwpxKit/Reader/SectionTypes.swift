// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The small types the body parser works with.

/// The kind of a note.
enum NoteKind {
    case footnote
    case endnote
}

/// The state of one paragraph the parser is inside.
struct ParagraphState {
    var styleID: Int?
    var paraPrID: Int?
    var inlines: [Inline] = []
    var lineSegments: [LineSegment] = []
    /// A forced page break or column break written on the paragraph itself.
    var pageBreak = false
    var columnBreak = false

    /// The paragraphs of the caption of a picture the paragraph holds, which
    /// stand before it or after it.
    var leading: [Paragraph] = []
    var trailing: [Paragraph] = []
    /// The code units of the paragraph text read so far, counted the way
    /// the cached layout counts them: one per character, eight per control
    /// and object, eight per tab and one per line break.
    var units = 0
    /// Where the visible text stood at some of those units, so a line start
    /// of the cached layout can be found in the visible text.
    var checkpoints: [(unit: Int, visible: Int)] = []

    init(styleID: Int?, paraPrID: Int?) {
        self.styleID = styleID
        self.paraPrID = paraPrID
    }
}

/// One open field.
struct FieldContext {
    let type: String
    var parameters: [String: String] = [:]

    init(type: String) {
        self.type = type
    }
}

/// Collects the parts of a memo field.
struct MemoBuilder {
    var author = ""
    var date = ""
    var time = ""
    var text = ""

    func build() -> Memo {
        Memo(author: author, date: date, time: time, text: text)
    }
}

/// The elements the reader knows in a body part.
///
/// A name is a namespace and a local name. The prefix of an element never
/// takes part in the match, so a file that renames the prefix of the
/// paragraph namespace reads the same.
enum KnownBodyElements {
    static let names: Set<HWPXNamespace.Name> = [
        .section("sec"),
        .paragraph("p"), .paragraph("run"), .paragraph("t"), .paragraph("tab"),
        .paragraph("lineBreak"), .paragraph("markpenBegin"), .paragraph("markpenEnd"),
        .paragraph("ctrl"), .paragraph("tbl"), .paragraph("tr"),
        .paragraph("tc"), .paragraph("cellAddr"), .paragraph("cellSpan"),
        .paragraph("cellSz"), .paragraph("caption"),
        .paragraph("pic"), .paragraph("lineseg"), .paragraph("linesegarray"),
        .paragraph("subList"), .paragraph("fieldBegin"),
        .paragraph("fieldEnd"), .paragraph("footNote"), .paragraph("endNote"),
        .paragraph("header"), .paragraph("footer"),
        .paragraph("cellMargin"),
        .paragraph("inMargin"), .paragraph("outMargin"),
        .paragraph("lef"), .paragraph("right"), .paragraph("top"), .paragraph("bottom"),
        .paragraph("switch"), .paragraph("case"),
        .paragraph("default"), .paragraph("offset"), .paragraph("borderFill"),
        .paragraph("sz"), .paragraph("shapeComment"),
        .paragraph("rect"), .paragraph("grid"), .paragraph("cellList"), .paragraph("secPr"),
        .paragraph("margin"),
        .paragraph("background"), .paragraph("pagePr"), .paragraph("footNotePr"),
        .paragraph("endNotePr"),
        .paragraph("columnPr"), .paragraph("hyperlink"), .paragraph("equation"),
        .paragraph("memo"), .paragraph("bookmark"), .paragraph("hiddenText"),
        .paragraph("highlight"), .paragraph("imgRect"),
        // The names of a real file.
        .paragraph("pos"), .paragraph("orgSz"), .paragraph("curSz"), .paragraph("imgClip"), .paragraph("imgDim"),
        .paragraph("pageNum"), .paragraph("newNum"), .paragraph("autoNum"), .paragraph("colPr"),
        .paragraph("parameters"), .paragraph("stringParam"), .paragraph("integerParam"),
        .paragraph("booleanParam"), .paragraph("floatParam"),
        .core("img"),
    ]
}
