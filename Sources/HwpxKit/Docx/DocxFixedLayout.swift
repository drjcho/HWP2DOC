// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The fixed layout of the DOCX writer.
///
/// An HWP or HWPX file carries the layout the editor computed: for every
/// line of every paragraph, where the line starts in the text, where it sits
/// in its container and how tall it is. The editor's own PDF draws exactly
/// that layout. Word computes a layout of its own from the paragraph
/// properties, and with other fonts and other rules it breaks lines and
/// pages elsewhere.
///
/// The fixed layout writes the editor's layout into the DOCX instead: a line
/// break where the editor broke the line, an exact line height of the
/// editor's line, the space before a paragraph that puts its first line
/// where the editor put it, and objects at the places the editor gave them.
/// Word then draws the same lines on the same pages.
///
/// All lengths here are in HWPUNIT unless a name says otherwise.
final class DocxLayout {
    /// The geometry of the section being written.
    struct Geometry {
        var pageWidth = 0
        var bodyTop = 0
        var bodyLeft = 0
        var bodyWidth = 0
        var bodyBottom = 0
    }

    /// One container of lines: the body of a section or the content of a
    /// table cell. The cached layout counts the place of a line from the
    /// top of its container, and starts again at the top of every page.
    struct Container {
        /// Where the next line of the Word layout would start.
        var cursor = 0
        /// The place of the last line the editor gave, to see a new page.
        var lastTop: Int?
        /// Where the content of the container starts on the page, on the
        /// first page of the container, when the writer can tell.
        var pageTop: Int?
        /// Where the content of the container starts across the page.
        var pageLeft = 0
        /// The width of the content of the container.
        var width = 0
        /// Whether the container went on to a page after its first one.
        var wentOn = false
        /// The caption being written for an object of the container.
        var caption: CaptionState?
    }

    /// The caption of an object that is being written line by line.
    struct CaptionState {
        var gap: Int
        var isFirst = true
        /// The room left and right of the object in its container, when
        /// the caption takes the width of the object.
        var indents: (left: Int, right: Int)?
        /// Whether the caption stands above its object: the object follows
        /// the caption after the gap.
        var isTop = false
    }

    /// The layout of a table being written: its rows and where its cells
    /// sit on the page.
    struct TableFrame {
        var laidOut = false
        var rowHeights: [Int: (height: Int, exact: Bool)] = [:]
        var rowTops: [Int: Int] = [:]
        var columnLefts: [Int] = []
        var columnWidths: [Int] = []
        var innerMargin = Insets()
        /// The top margin the cells of a row share.
        var rowMarginTops: [Int: Int] = [:]
    }

    var geometry = Geometry()
    /// The tables being written, the innermost last.
    var tables: [TableFrame] = []
    /// Where the next table starts on the page, when the writer can tell.
    var pendingTableTop: Int?
    /// Whether the paragraph being written stays with the next one, because
    /// its table does not break.
    var keepsNext = false
    private var containers: [Int: Container] = [0: Container()]
    private var stack: [Int] = [0]
    private var nextID = 1

    /// The container the writer is in.
    var current: Int { stack.last ?? 0 }
    /// Whether the writer is in the body of the page, outside every cell.
    var atBody: Bool { stack.count == 1 }

    /// The state of the container the writer is in.
    var state: Container {
        get { containers[current] ?? Container() }
        set { containers[current] = newValue }
    }

    /// Starts the body of a section.
    func startSection(_ geometry: Geometry) {
        self.geometry = geometry
        containers = [0: Container(pageTop: geometry.bodyTop, pageLeft: geometry.bodyLeft, width: geometry.bodyWidth)]
        stack = [0]
        nextID = 1
    }

    /// Enters the content of a table cell.
    func enter(pageTop: Int?, pageLeft: Int, width: Int) {
        let id = nextID
        nextID += 1
        containers[id] = Container(pageTop: pageTop, pageLeft: pageLeft, width: width)
        stack.append(id)
    }

    /// Leaves the content of a table cell.
    func leave() {
        guard stack.count > 1 else { return }
        containers[stack.removeLast()] = nil
    }

    /// Whether the editor put the line on a new page of the container.
    func startsNewPage(_ top: Int) -> Bool {
        guard let last = state.lastTop else { return false }
        return top < last
    }

    /// The space before a paragraph whose first line the editor put at
    /// `top`: the distance from where Word would put it.
    func gap(toTop top: Int) -> Int {
        if startsNewPage(top) {
            return top
        }
        return max(0, top - state.cursor)
    }

    /// Records the lines of a paragraph the writer wrote.
    func wrote(lastTop: Int, cursor: Int, firstTop: Int) {
        var container = state
        if let last = container.lastTop, firstTop < last {
            container.wentOn = true
        }
        container.lastTop = lastTop
        container.cursor = cursor
        state = container
    }

    /// Moves the cursor of the container.
    func advance(to cursor: Int) {
        var container = state
        container.cursor = cursor
        state = container
    }

    /// Where a line at `top` in the container sits on the page, when the
    /// writer can tell.
    func pageY(ofTop top: Int) -> Int? {
        let container = state
        guard let pageTop = container.pageTop, !container.wentOn, !startsNewPage(top) else { return nil }
        return pageTop + top
    }
}

/// How a run of a laid out paragraph is written: raised to the top of its
/// line and widened to the width the document's font gives it.
struct DocxRunLayout {
    /// The height of the line the run sits in, in HWPUNIT.
    var linePitch: Int
    /// A factor for the width of every run of the paragraph, so a line the
    /// editor fitted in its width fits in Word too.
    var fit: Double = 1.0
}

/// The widths of the fonts the fixed layout knows, in fractions of the
/// size of the font.
///
/// A document names fonts that are often not installed, and the writer
/// writes a font that is. The two do not have the same widths, so a line
/// of the document is shorter or longer in Word. The writer widens or
/// narrows each run by the ratio of the two widths, so a line keeps its
/// length. Only fonts measured from real files are listed; for any other
/// font the run keeps its width.
enum DocxFontMetrics {
    struct Widths {
        var hangul: Double
        var space: Double
        var latin: Double
        var punctuation: Double
        /// Capital Latin letters, when the font draws them wider.
        var upper: Double? = nil
        /// The widths of single characters the classes above miss by much.
        var exact: [Unicode.Scalar: Double] = [:]
    }

    /// The widths of the Latin letters, digits and signs of Noto Sans KR,
    /// from the font.
    static let notoSansWidths: [Unicode.Scalar: Double] = [
        "a": 0.563, "b": 0.618, "c": 0.510, "d": 0.620, "e": 0.554, "f": 0.325, "g": 0.564, "h": 0.607, "i": 0.275, "j": 0.275, "k": 0.552, "l": 0.284, "m": 0.926, "n": 0.610, "o": 0.606, "p": 0.620, "q": 0.620, "r": 0.388, "s": 0.468, "t": 0.377, "u": 0.607, "v": 0.521, "w": 0.802, "x": 0.498, "y": 0.521, "z": 0.475, "A": 0.608, "B": 0.657, "C": 0.638, "D": 0.688, "E": 0.589, "F": 0.552, "G": 0.689, "H": 0.728, "I": 0.293, "J": 0.535, "K": 0.646, "L": 0.543, "M": 0.812, "N": 0.723, "O": 0.742, "P": 0.633, "Q": 0.742, "R": 0.635, "S": 0.596, "T": 0.599, "U": 0.721, "V": 0.575, "W": 0.878, "X": 0.573, "Y": 0.531, "Z": 0.603, "0": 0.555, "1": 0.555, "2": 0.555, "3": 0.555, "4": 0.555, "5": 0.555, "6": 0.555, "7": 0.555, "8": 0.555, "9": 0.555, "!": 0.323, "\"": 0.474, "#": 0.555, "$": 0.555, "%": 0.921, "&": 0.680, "'": 0.278, "(": 0.338, ")": 0.338, "*": 0.467, "+": 0.555, ",": 0.278, "-": 0.347, ".": 0.278, "/": 0.392, ":": 0.278, ";": 0.278, "<": 0.555, "=": 0.555, ">": 0.555, "?": 0.474, "@": 0.946, "[": 0.338, "\\": 0.392, "]": 0.338, "^": 0.555, "_": 0.559, "`": 0.606, "{": 0.338, "|": 0.270, "}": 0.338, "~": 0.555, "\u{00B7}": 0.561
    ]

    /// The widths of the Latin letters, digits and signs of Dotum, measured
    /// on a page the editor drew.
    static let dotumWidths: [Unicode.Scalar: Double] = [
        "%": 0.910, "(": 0.373, ")": 0.373, "*": 0.582, "-": 0.597, ".": 0.373, "/": 0.418, "A": 0.672, "B": 0.687, "C": 0.716, "D": 0.731, "E": 0.627, "F": 0.597, "G": 0.746, "H": 0.716, "I": 0.254, "K": 0.642, "M": 0.806, "N": 0.701, "O": 0.747, "P": 0.642, "Q": 0.747, "R": 0.672, "S": 0.642, "T": 0.582, "U": 0.717, "W": 0.896, "Y": 0.597, "_": 0.507, "a": 0.582, "b": 0.597, "c": 0.552, "d": 0.597, "e": 0.552, "f": 0.343, "g": 0.597, "h": 0.567, "i": 0.224, "k": 0.508, "l": 0.224, "m": 0.910, "n": 0.567, "o": 0.597, "p": 0.597, "q": 0.597, "r": 0.313, "s": 0.522, "t": 0.313, "u": 0.552, "x": 0.477, "y": 0.478, "j": 0.224, "v": 0.478, "w": 0.776, "z": 0.478, "J": 0.522, "L": 0.582, "V": 0.672, "X": 0.672, "Z": 0.627, ",": 0.373, ":": 0.373, ";": 0.373, "\u{00B7}": 0.328, "0": 0.582, "1": 0.582, "2": 0.582, "3": 0.582, "4": 0.582, "5": 0.582, "6": 0.582, "7": 0.582, "8": 0.582, "9": 0.582
    ]

    /// The face of Microsoft Word a font of the document is written as:
    /// the Korean fonts Word installs on Windows and on the Mac keep their
    /// own face, and the other Korean faces of the editor take the face of
    /// Word of their family. Latin fonts are left to the resolver.
    static func wordFace(for name: String, family: String?) -> String? {
        switch normalized(name) {
        case "돋움", "dotum": return "Dotum"
        case "돋움체", "dotumche": return "DotumChe"
        case "굴림", "gulim": return "Gulim"
        case "굴림체", "gulimche": return "GulimChe"
        case "바탕", "batang": return "Batang"
        case "바탕체", "batangche": return "BatangChe"
        case "궁서", "gungsuh": return "Gungsuh"
        case "궁서체", "gungsuhche": return "GungsuhChe"
        case "맑은고딕", "malgungothic": return "Malgun Gothic"
        default: break
        }
        switch family {
        case "serif": return "Batang"
        case "sans": return "Dotum"
        default: return nil
        }
    }

    /// The fonts a document names. HWP draws a space at half the size of
    /// the font, whatever the font.
    static func source(_ name: String) -> Widths? {
        switch normalized(name) {
        case "휴먼명조", "humanmyeongjo":
            return Widths(hangul: 1.0, space: 0.5, latin: 0.5, punctuation: 0.27)
        case "함초롬바탕", "hcrbatang":
            return Widths(hangul: 0.972, space: 0.5, latin: 0.552, punctuation: 0.324)
        case "돋움체", "dotumche", "굴림체", "gulimche", "바탕체", "batangche", "궁서체", "gungsuhche":
            // Fixed width fonts: every half width character is half the size.
            return Widths(hangul: 1.0, space: 0.5, latin: 0.5, punctuation: 0.5)
        case "돋움", "dotum", "굴림", "gulim":
            return Widths(
                hangul: 1.0, space: 0.5, latin: 0.58, punctuation: 0.42,
                exact: dotumWidths
            )
        default:
            return nil
        }
    }

    /// The fonts the writer writes.
    static func substitute(_ name: String) -> Widths? {
        switch normalized(name) {
        case "nanummyeongjo", "나눔명조":
            return Widths(hangul: 0.950, space: 0.300, latin: 0.537, punctuation: 0.273)
        case "nanumgothic", "나눔고딕":
            return Widths(hangul: 0.940, space: 0.280, latin: 0.560, punctuation: 0.300)
        case "dotum", "gulim":
            // Measured in Word on the Mac: the space of Dotum, Gulim and
            // Batang is a third of the size, not a half.
            return Widths(hangul: 1.0, space: 0.333, latin: 0.58, punctuation: 0.42, exact: dotumWidths)
        case "batang", "gungsuh":
            return Widths(hangul: 1.0, space: 0.333, latin: 0.55, punctuation: 0.35)
        case "dotumche", "gulimche", "batangche", "gungsuhche":
            return Widths(hangul: 1.0, space: 0.5, latin: 0.5, punctuation: 0.5)
        case "notosanskr", "notosanscjkkr":
            return Widths(
                hangul: 0.920, space: 0.224, latin: 0.545, punctuation: 0.400, upper: 0.660,
                exact: notoSansWidths
            )
        default:
            return nil
        }
    }

    /// How far a run is raised in a line of exact height, in half points,
    /// so its baseline sits where the editor draws it: at 85 percent of the
    /// size below the top of the line.
    ///
    /// Measured in Microsoft Word on the Mac with Dotum, DotumChe, Batang
    /// and Times New Roman: Word puts the baseline of a line of exact height
    /// at 0.707 of the height plus 0.147 of the size, and moves raised text
    /// by the raise itself. The raise is therefore 0.705 of the room the
    /// line has above the size of its text.
    static func raise(pitch: Double, size: Double) -> Int {
        Int((2 * 0.705 * (pitch - size)).rounded())
    }

    /// The height of the box of a font, from the top of its ascent to the
    /// bottom of its descent, as a fraction of its size, the way Word and
    /// LibreOffice place it in a line of exact height.
    static func boxRatio(_ name: String) -> Double {
        switch normalized(name) {
        case "nanummyeongjo", "나눔명조", "nanumgothic", "나눔고딕":
            return 1.19
        case "timesnewroman", "liberationserif":
            return 1.15
        case "notosanskr", "notosanscjkkr":
            return 1.45
        default:
            return 1.2
        }
    }

    /// The width of a piece of text in a font, in fractions of the size.
    static func width(of text: String, in widths: Widths) -> Double {
        var total = 0.0
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if let width = widths.exact[scalar] {
                total += width
            } else if (0xAC00...0xD7A3).contains(value) || (0x3131...0x318E).contains(value) || value >= 0x2E80 {
                total += widths.hangul
            } else if value == 0x20 || value == 0xA0 {
                total += widths.space
            } else if (0x41...0x5A).contains(value) {
                total += widths.upper ?? widths.latin
            } else if value < 0x80, CharacterSet.alphanumerics.contains(scalar) {
                total += widths.latin
            } else {
                total += widths.punctuation
            }
        }
        return total
    }

    private static func normalized(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: " ", with: "")
    }
}

/// The text work of a laid out paragraph: the line breaks of the editor and
/// the spaces a paragraph starts with.
enum DocxLineBreaker {
    /// The inlines of a paragraph with a line break at every line start the
    /// editor gave, and the number of runs the breaks split.
    ///
    /// A line that would start with a space gives the space to the end of
    /// the line before, where the editor drew it and where Word does not
    /// stretch it. A line start where the text already holds a line break
    /// needs no second one.
    static func breaking(_ inlines: [Inline], at starts: [Int]) -> (inlines: [Inline], extraRuns: Int) {
        let breaks = Set(starts.dropFirst().filter { $0 > 0 })
        guard !breaks.isEmpty else { return (inlines, 0) }
        var result: [Inline] = []
        var position = 0
        var extra = 0
        var pending = breaks.sorted()
        func lastIsBreak() -> Bool {
            if case .lineBreak? = result.last { return true }
            return false
        }
        for inline in inlines {
            guard case .text(let run) = inline else {
                // A break that falls before an inline that is not text.
                while let next = pending.first, next <= position {
                    pending.removeFirst()
                    if !lastIsBreak(), position > 0 { result.append(.lineBreak) }
                }
                result.append(inline)
                position += Paragraph.visibleLength(of: inline)
                continue
            }
            let units = Array(run.text.utf16)
            var start = 0
            var pieces = 0
            while let next = pending.first, next < position + units.count {
                pending.removeFirst()
                var cut = next - position
                if cut < start { continue }
                // The spaces at the start of the next line stay on this one.
                while cut < units.count, units[cut] == 0x20 { cut += 1 }
                if cut > start {
                    var piece = run
                    piece.text = String(decoding: units[start..<cut], as: UTF16.self)
                    result.append(.text(piece))
                    pieces += 1
                    start = cut
                }
                if cut < units.count, !lastIsBreak() {
                    result.append(.lineBreak)
                }
            }
            if start < units.count {
                var piece = run
                piece.text = String(decoding: units[start..<units.count], as: UTF16.self)
                result.append(.text(piece))
                pieces += 1
            }
            extra += max(0, pieces - 1)
            position += units.count
        }
        return (result, extra)
    }

    /// The spaces the paragraph starts with, taken off its first run.
    /// The third value is the identifier of the character properties of
    /// the run the spaces were in.
    static func takingLeadingSpaces(_ inlines: [Inline]) -> (inlines: [Inline], count: Int, charPropsID: Int) {
        var result = inlines
        for (index, inline) in inlines.enumerated() {
            switch inline {
            case .text(var run):
                let trimmed = run.text.drop { $0 == " " }
                let count = run.text.count - trimmed.count
                guard count > 0, !trimmed.isEmpty else { return (inlines, 0, 0) }
                run.text = String(trimmed)
                result[index] = .text(run)
                return (result, count, run.charProps.id)
            case .bullet, .memo:
                continue
            default:
                return (inlines, 0, 0)
            }
        }
        return (inlines, 0, 0)
    }
}
