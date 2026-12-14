// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CoreText
import Foundation
import HwpxKit

/// The shaper over Core Text. Section 4, platform seams, and section 9.
///
/// The shaper and `CoreGraphicsPdfCanvas` are a matched pair: the payload of
/// a shaped line is a Core Text line, and only that canvas can draw it.
///
/// Two rules shape a run:
///
/// - the letter spacing is a kern of `fontSize * pct / 100` after every
///   glyph, so the run is shaped with that kern and the advances carry it;
/// - the character width is a horizontal scale of `ratio / 100` on the glyph
///   run, applied through the text matrix, so the advances scale with it.
struct CoreTextShaper: TextShaper {
    /// The name of the font the shaper falls back to when the font of a run
    /// does not exist on the Mac.
    static let fallbackFontName = "Apple SD Gothic Neo"

    init() {}

    /// The metrics of a run: the width it takes and how it sits in its
    /// line.
    func measure(_ run: StyledRun) -> RunMetrics {
        guard case .success(let shaped) = shapeText(run) else {
            return RunMetrics(advance: 0)
        }
        let font = makeFont(name: run.fontName, size: run.fontSize, properties: run.properties)
        return RunMetrics(
            advance: shaped.advance,
            ascent: CTFontGetAscent(font),
            descent: -CTFontGetDescent(font)
        )
    }

    /// The offsets in a text where a line may break.
    ///
    /// The offsets are the offsets of the characters, counted in characters
    /// from the start of the text.
    ///
    /// - `KEEP_WORD`: the offset of every space, so a word stays whole.
    /// - `BREAK_WORD`: the offset of every character, so a line may break
    ///   anywhere.
    ///
    /// The Korean punctuation rules apply to both: a character
    /// that may not close a line is not a break position, and a character
    /// that may not open a line is not one either.
    func breakCandidates(_ text: StyledText) -> [Int] {
        let characters = Array(text.text)
        let breakAnywhere = text.breakSetting.uppercased() == "BREAK_WORD"
        var result: [Int] = []
        for offset in 1..<max(1, characters.count) {
            let before = characters[offset - 1]
            let after = characters[offset]
            // A character that may not close a line cannot be the last
            // character of a line, so the break goes before it.
            guard ScriptClassifier.mayEndLine(before) else { continue }
            // A character that may not open a line cannot be the first
            // character of a line, so the break goes after it.
            guard ScriptClassifier.mayStartLine(after) else { continue }
            if breakAnywhere {
                result.append(offset)
            } else if ScriptClassifier.isSpace(before) {
                result.append(offset)
            }
        }
        return result
    }

    /// Shapes runs into a line of the given width.
    ///
    /// The runs are shaped with the font, the width ratio and the letter
    /// spacing of their script class.
    ///
    /// - Parameters:
    ///   - runs: the runs of the line.
    ///   - width: the width the line may take.
    ///   - fit: the rule that fits the line into the width.
    func shape(_ runs: [StyledRun], width: Double, fit: FitRule) -> ShapedLine {
        var shapedRuns: [ShapedRun] = []
        var total = 0.0
        var ascent = 0.0
        var descent = 0.0
        var groups: [[StyledRun]] = []
        var offsets: [Double] = []
        var offset = 0.0
        for run in runs {
            guard case .success(let shaped) = shapeText(run) else { continue }
            shapedRuns.append(shaped)
            total += shaped.advance
            let font = makeFont(name: run.fontName, size: run.fontSize, properties: run.properties)
            ascent = max(ascent, CTFontGetAscent(font))
            descent = max(descent, -CTFontGetDescent(font))
            // The runs of a line are cut at the places the line may break,
            // so a word of a paragraph that has no space is a group of one
            // character runs. The runs that share a width ratio are drawn
            // with the same text matrix, so they are one group, and one
            // group is one Core Text line.
            let ratio = run.widthRatio
            if groups.last?.first?.widthRatio != ratio {
                groups.append([])
                offsets.append(offset)
            }
            groups[groups.count - 1].append(run)
            offset += shaped.advance
        }
        // The canvas draws the parts of the line one after the other. A
        // group is one text object in the PDF, so a reader that puts the
        // text of a page back together reads the word in the order it was
        // written, and not in the order the parts were shaped in.
        var parts: [CoreTextPart] = []
        for (index, group) in groups.enumerated() {
            guard let line = line(of: group) else { continue }
            parts.append(
                CoreTextPart(line: line, offset: offsets[index], ratio: group[0].widthRatio)
            )
        }
        return ShapedLine(
            runs: shapedRuns,
            width: total,
            ascent: ascent,
            descent: descent,
            platformPayload: PlatformPayload(CoreTextLine(parts: parts))
        )
    }

    /// The Core Text line of a group of runs.
    ///
    /// The line is built from one attributed string, and every run of the
    /// group carries its own font and its own letter spacing, so the line
    /// holds the text of the group in the order it was written.
    private func line(of group: [StyledRun]) -> CTLine? {
        let text = NSMutableAttributedString()
        for run in group {
            let fontName = run.fontName.isEmpty ? Self.fallbackFontName : run.fontName
            let font = makeFont(name: fontName, size: run.fontSize, properties: run.properties)
            text.append(
                NSAttributedString(
                    string: run.text,
                    attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): font,
                        NSAttributedString.Key(kCTKernAttributeName as String): run.letterSpacing,
                    ]
                )
            )
        }
        guard text.length > 0 else { return nil }
        return CTLineCreateWithAttributedString(text)
    }

    /// Shapes one run and measures it.
    private func shapeText(_ run: StyledRun) -> Result<ShapedRun, ShapeError> {
        let fontName = run.fontName.isEmpty ? Self.fallbackFontName : run.fontName
        let ratio = run.widthRatio
        let letterSpacing = run.letterSpacing
        let font = makeFont(name: fontName, size: run.fontSize, properties: run.properties)
        let attributed = NSAttributedString(
            string: run.text,
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTKernAttributeName as String): letterSpacing,
            ]
        )
        let line = CTLineCreateWithAttributedString(attributed)
        let glyphs = self.glyphs(
            of: line,
            text: run.text,
            ratio: ratio,
            letterSpacing: letterSpacing
        )
        let shaped = ShapedRun(
            text: run.text,
            script: run.script,
            fontName: fontName,
            fontSize: run.fontSize,
            widthRatio: ratio,
            letterSpacing: letterSpacing,
            glyphs: glyphs,
            properties: run.properties,
            platformPayload: PlatformPayload(line)
        )
        return .success(shaped)
    }

    /// The glyphs of a shaped line, with their advances scaled.
    ///
    /// Core Text gives the advances of a run; the width ratio of the character shape
    /// scales them, because the glyphs themselves are drawn through a text
    /// matrix that scales them the same way.
    ///
    /// The letter spacing is a kern after every glyph, and Core Text puts
    /// the kern into the advance of the glyph. The kern is the space
    /// between two glyphs and not the width of a glyph, so it is taken out
    /// before the advance is scaled and put back after it.
    private func glyphs(
        of line: CTLine,
        text: String,
        ratio: Double,
        letterSpacing: Double
    ) -> [ShapedGlyph] {
        var result: [ShapedGlyph] = []
        let characters = Array(text)
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }

            // Core Text writes one advance per glyph and one string index
            // per glyph, so both buffers are allocated here and freed after
            // the call. A buffer of a Swift array is not used: the write of
            // the framework into it leaves the buffer of the array in a
            // state the runtime rejects when the array grows.
            let advances = UnsafeMutablePointer<CGSize>.allocate(capacity: count)
            defer { advances.deallocate() }
            CTRunGetAdvances(run, CFRange(location: 0, length: count), advances)

            let indices = UnsafeMutablePointer<CFIndex>.allocate(capacity: count)
            defer { indices.deallocate() }
            CTRunGetStringIndices(run, CFRange(location: 0, length: count), indices)

            let range = CTRunGetStringRange(run)
            for index in 0..<count {
                let cluster = range.location + indices[index]
                let character: Character
                if cluster >= 0, cluster < characters.count {
                    character = characters[cluster]
                } else {
                    character = " "
                }
                result.append(
                    ShapedGlyph(
                        cluster: cluster,
                        character: character,
                        advance: (Double(advances[index].width) - letterSpacing) * ratio + letterSpacing
                    )
                )
            }
        }
        return result
    }

    /// The font of a run, with its style.
    ///
    /// A face that does not exist on the Mac is not a fatal error: the
    /// shaper falls back to the last resort font of the system, so a document
    /// with a font the Mac lacks still lays out.
    ///
    /// The descriptor keeps the family of the face and adds the traits of
    /// the run to it. A descriptor that carries the traits alone loses the
    /// family and Core Text picks another face instead.
    private func makeFont(name: String, size: Double, properties: CharProps) -> CTFont {
        let base = CTFontCreateWithName(name as CFString, size, nil)
        var traits = CTFontCopyTraits(base) as? [CFString: Any] ?? [:]
        traits[kCTFontWeightTrait] = properties.bold ? 0.5 : 0.0
        traits[kCTFontSlantTrait] = properties.italic ? 0.2 : 0.0
        var attributes: [CFString: Any] = [:]
        attributes[kCTFontFamilyNameAttribute] = CTFontCopyFamilyName(base) as String
        attributes[kCTFontTraitsAttribute] = traits
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }
}

/// One glyph of a shaped run.
struct ShapedGlyph: Equatable, Sendable {
    /// The offset of the character in the text of the run.
    public var cluster: Int
    /// The character the glyph stands for.
    public var character: Character
    /// The width the glyph takes, in points, after the width ratio of the run
    /// is applied.
    public var advance: Double

    public init(cluster: Int, character: Character, advance: Double) {
        self.cluster = cluster
        self.character = character
        self.advance = advance
    }
}

/// A line of Core Text, with the parts it is made of.
///
/// The line is the payload the shaper and the canvas that matches it share.
/// Every part of the line is a Core Text line of one run of the text, with
/// the place it starts at and the character width it is drawn with.
struct CoreTextLine {
    /// The parts of the line, in order.
    var parts: [CoreTextPart]

    init(parts: [CoreTextPart]) {
        self.parts = parts
    }
}

/// One part of a Core Text line.
struct CoreTextPart {
    /// The Core Text line of the part.
    var line: CTLine
    /// The place the part starts at, in points, from the start of the line.
    var offset: Double
    /// The horizontal scale the part is drawn with.
    var ratio: Double

    init(line: CTLine, offset: Double, ratio: Double) {
        self.line = line
        self.offset = offset
        self.ratio = ratio
    }
}

/// A run of glyphs of one script class, shaped with one font.
struct ShapedRun: Equatable, Sendable {
    /// The text the run was shaped from.
    public var text: String
    /// The script class of the run.
    public var script: Script
    /// The name of the font the run uses.
    public var fontName: String
    /// The size of the font, in points.
    public var fontSize: Double
    /// The horizontal scale of the run, from the width ratio of the
    /// properties. One is the natural width.
    public var widthRatio: Double
    /// The letter spacing of the run, in points, after every glyph.
    public var letterSpacing: Double
    /// The glyphs of the run.
    public var glyphs: [ShapedGlyph]
    /// The properties the run was shaped with.
    ///
    /// The properties are kept so a part of the run can be shaped again with
    /// the same font, the same width ratio and the same letter spacing.
    public var properties: CharProps
    /// The payload the shaper and the canvas that matches it share.
    ///
    /// The value is opaque outside the pair. A canvas that does not know the
    /// payload draws nothing rather than guessing at it.
    public var platformPayload: PlatformPayload?

    public init(
        text: String,
        script: Script,
        fontName: String,
        fontSize: Double,
        widthRatio: Double = 1.0,
        letterSpacing: Double = 0.0,
        glyphs: [ShapedGlyph] = [],
        properties: CharProps = CharProps(id: 0),
        platformPayload: PlatformPayload? = nil
    ) {
        self.text = text
        self.script = script
        self.fontName = fontName
        self.fontSize = fontSize
        self.widthRatio = widthRatio
        self.letterSpacing = letterSpacing
        self.glyphs = glyphs
        self.properties = properties
        self.platformPayload = platformPayload
    }
    /// The width of the run, in points.
    ///
    /// The width is the sum of the advances of the glyphs. The advances
    /// carry the letter spacing already: the shaper shapes the run with a
    /// kern of that size after every glyph, and Core Text adds the kern to
    /// the advance of the glyph it follows.
    public var advance: Double {
        glyphs.reduce(0.0) { $0 + $1.advance }
    }

    /// The height of the run, in points.
    ///
    /// The height of a run is the size of its font. A line takes the height
    /// of the largest run on it.
    public var height: Double {
        fontSize
    }
}
