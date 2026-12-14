// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The layout of one paragraph in the reflow mode. Section 9.
///
/// The layout turns the inlines of a paragraph into lines of positioned
/// runs. The rules it follows:
///
/// - the runs are split by script class, and the font, the width ratio and
///   the letter spacing of a run come from the character properties of that
///   class;
/// - the line height is the pitch the line spacing rule of the paragraph
///   gives;
/// - the baseline sits at 85 percent of the text height from the line top;
/// - the lines are broken greedily at the legal positions.
///
/// The layout also applies the first line indent or the hanging indent, the
/// left and the right indent, the space before and after, the tab stops,
/// the bullet or the number in the hanging area, and the border and the
/// shading of the paragraph.
struct ParagraphLayout {
    /// The shaper the layout uses.
    private let shaper: TextShaper

    init(shaper: TextShaper) {
        self.shaper = shaper
    }

    /// The paragraph with the indents that are not off the page.
    ///
    /// The replay mode reads the indent of the paragraph itself, so the
    /// paragraph it gets carries the clamped indents.
    static func clamped(_ paragraph: Paragraph) -> Paragraph {
        let properties = paragraph.properties.paraProps
        let indents = properties.clampedIndents
        guard indents.left != properties.indentLeft
            || indents.first != properties.indentFirstLine else { return paragraph }
        var copy = paragraph
        copy.properties.paraProps.indentLeft = indents.left
        copy.properties.paraProps.indentFirstLine = indents.first
        return copy
    }


    /// Lays a paragraph out in the reflow mode.
    ///
    /// - Parameters:
    ///   - paragraph: the paragraph to lay out.
    ///   - width: the width the text of the paragraph may take.
    ///   - bullets: the bullets of the document, for a paragraph that has one.
    ///   - tabStops: the tab stops of the document, for a paragraph that
    ///     has one.
    ///   - warn: called when the paragraph had cached segments that could
    ///     not be used, so the paragraph was reflowed.
    /// - Returns: the laid out paragraph.
    func layout(
        paragraph: Paragraph,
        width: Double,
        bullets: [BulletDefinition] = [],
        tabStops: [TabDef] = [],
        warn: ((String) -> Void)? = nil
    ) -> LaidOutParagraph {
        let properties = paragraph.properties.paraProps
        let items = items(of: paragraph, bullets: bullets)
        let setting = LineBreaker.setting(of: properties.breakSetting)

        // The frame of the paragraph decides the width of every line and
        // where every line starts. It is built once here, and the breaker
        // and the drawer read the same frame, so the two cannot disagree
        // about the lines of the paragraph.
        //
        // The first line indent of the frame is the clamped value: the
        // first line may not start left of the content box, so the hanging
        // indent of the paragraph is the hanging indent the first line may
        // have.
        let frame = LineFrame.frame(properties: properties, width: width)
        let indentLeft = frame.indentLeft
        let indentRight = frame.indentRight

        // The text of the paragraph, for the legal break positions. The tabs are
        // part of it, so the offsets of the break positions and the offsets
        // of the runs line up.
        let text = items
            .filter { $0.kind == .text || $0.kind == .bullet || $0.kind == .tab }
            .map { $0.run.text }
            .joined()
        // The tabs of the paragraph are the places where the text after
        // them jumps to the next tab stop, so they stay in the list of the
        // runs the line is built from.
        let runs = items
            .filter { $0.kind == .text || $0.kind == .tab || $0.kind == .bullet }
            .map { $0.run }

        // The bullet or the number of the paragraph sits in the hanging area
        // of the first line: it is drawn at the left indent, and the text of
        // the paragraph starts after it.
        let bullet = bulletRun(for: paragraph, bullets: bullets)
        let stops = TabStops.stops(of: tabStops.first { $0.id == properties.tabDefID })

        // The replay mode comes first.
        if let replayed = ReplayLayout.layout(
            paragraph: ParagraphLayout.clamped(paragraph),
            items: items,
            width: width,
            shaper: shaper
        ) {
            return replayed
        }
        // The segments were there, but they did not work. The paragraph is
        // reflowed and the report says so.
        if !paragraph.lineSegments.isEmpty {
            warn?("The cached line segments of the paragraph do not fit, so the paragraph was reflowed.")
        }

        // The lines are broken to the width they are drawn in: the room of
        // the line in the box of the frame. The bullet of the paragraph
        // takes its room from the first line.
        let bulletWidth = bullet.map { shaper.measure($0).advance } ?? 0
        let firstWidth = max(0, frame.breakWidth(for: 0) - bulletWidth)
        let otherWidth = frame.breakWidth(for: 1)
        let lines = ParagraphBreaking.breakLines(
            runs: runs,
            text: text,
            firstWidth: firstWidth,
            otherWidth: otherWidth,
            setting: setting,
            shaper: shaper
        )

        var laidOutLines: [LaidOutLine] = []
        var y = 0.0
        for (index, line) in lines.enumerated() {
            let lineLayout = layoutLine(
                line,
                properties: properties,
                frame: frame,
                isFirst: index == 0,
                bullet: index == 0 ? bullet : nil,
                stops: stops
            )
            laidOutLines.append(
                LaidOutLine(
                    runs: lineLayout.runs,
                    origin: LayoutPoint(x: lineLayout.originX, y: y),
                    width: lineLayout.width,
                    height: lineLayout.height,
                    baseline: lineLayout.baseline,
                    lineIndex: index
                )
            )
            y += lineLayout.height
        }

        return LaidOutParagraph(
            lines: laidOutLines,
            alignment: properties.alignment,
            indentLeft: indentLeft,
            indentRight: indentRight,
            // The first line indent of the laid out paragraph is the
            // clamped one, the same value the frame holds.
            indentFirstLine: frame.firstIndent,
            spaceBefore: Double(properties.spaceBefore) / 100.0,
            spaceAfter: Double(properties.spaceAfter) / 100.0,
            properties: properties,
            mode: .reflow
        )
    }

    /// The items of a paragraph, in order.
    ///
    /// The text of a run is split by script class, so each run carries the
    /// font, the width ratio and the letter spacing of its class.
    func items(
        of paragraph: Paragraph,
        bullets: [BulletDefinition]
    ) -> [ParagraphItem] {
        var result: [ParagraphItem] = []

        for inline in paragraph.inlines {
            switch inline {
            case .text(let run):
                result.append(contentsOf: items(of: run))
            case .tab:
                result.append(ParagraphItem(kind: .tab, run: emptyRun("\t")))
            case .lineBreak:
                result.append(ParagraphItem(kind: .lineBreak, run: emptyRun("\n")))
            case .bullet(let bullet):
                result.append(
                    ParagraphItem(kind: .bullet, run: bulletRun(text: bullet.text, fontName: ""))
                )
            case .hyperlink(let link):
                result.append(contentsOf: items(of: link.text, run: Run(text: link.text)))
            case .field(let field):
                result.append(contentsOf: items(of: field.text, run: Run(text: field.text)))
            case .unsupported:
                // The content of an object the engine cannot draw is a
                // loss, and the report says so. The raw script of the
                // object is not text of the document, so it is not drawn
                // here: the gray box of the object carries the name of the
                // element.
                continue
            case .footnote, .endnote, .memo, .picture, .table, .group:
                continue
            }
        }
        return result
    }

    /// The items of a run, split by script class.
    private func items(of run: Run) -> [ParagraphItem] {
        items(of: run.text, run: run)
    }

    /// The items of a piece of text, split by script class.
    ///
    /// The text of a hyperlink, a field or an unsupported object carries no
    /// run of its own, so it takes the properties of a plain run.
    private func items(of text: String, run: Run) -> [ParagraphItem] {
        var result: [ParagraphItem] = []
        var currentClass: HwpxScript?
        var currentText = ""

        func flush() {
            guard !currentText.isEmpty, let script = currentClass else { return }
            let properties = charProps(of: run, script: script)
            result.append(
                ParagraphItem(
                    kind: .text,
                    run: StyledRun(
                        text: currentText,
                        script: script.modelScript,
                        properties: properties
                    )
                )
            )
        }

        for character in text {
            let script = ScriptClassifier.script(of: character)
            if script != currentClass {
                flush()
                currentClass = script
                currentText = ""
            }
            currentText.append(character)
        }
        flush()
        return result
    }

    /// The character properties of a run, for one script class.
    ///
    /// The properties carry the per script font, the ratio and the spacing.
    /// The size of the script comes from the size of the run and the
    /// relative size of the script.
    private func charProps(of run: Run, script: HwpxScript) -> CharProps {
        var properties = run.charProps
        let key = script.modelScript
        if let name = run.fonts[key] {
            properties.fonts[key] = name
        }
        if let ratio = run.ratios[key] {
            properties.ratios[key] = ratio
        }
        if let spacing = run.spacings[key] {
            properties.spacings[key] = spacing
        }
        if let relative = run.relativeSizes[key], relative > 0 {
            properties.height = properties.height * relative / 100
        }
        return properties
    }

    /// A run with no properties, for a tab or a line break.
    private func emptyRun(_ text: String) -> StyledRun {
        StyledRun(text: text, script: .latin, properties: CharProps(id: 0))
    }

    /// The run of a bullet with a text and a font.
    private func bulletRun(text: String, fontName: String) -> StyledRun {
        var properties = CharProps(id: 0)
        properties.height = 1000
        let face = fontName.isEmpty ? CoreTextShaper.fallbackFontName : fontName
        properties.fonts = [.hangul: face, .latin: face]
        let script = ScriptClassifier.script(of: text.first ?? " ")
        return StyledRun(
            text: text,
            script: script.modelScript,
            properties: properties
        )
    }

    /// The bullet of a paragraph, for a paragraph that has one.
    ///
    /// The paragraph names the bullet by its identifier. A bullet with no
    /// text of its own uses the code point the definition carries, which
    /// is the private use code point of the bullet character. A private use
    /// code point is mapped to the plain character the DOCX writer maps it
    /// to, so the PDF shows a bullet and not a box.
    private func bulletRun(
        for paragraph: Paragraph,
        bullets: [BulletDefinition]
    ) -> StyledRun? {
        let properties = paragraph.properties.paraProps
        guard properties.heading == .bullet, let bulletID = properties.bulletID else { return nil }
        guard let definition = bullets.first(where: { $0.id == bulletID }) else { return nil }
        var text = definition.text
        if text.isEmpty, let codePoint = definition.codePoint {
            let mapped = DocxBullets.character(for: codePoint)
            text = mapped.isEmpty ? String(UnicodeScalar(codePoint) ?? " ") : mapped
        }
        guard !text.isEmpty else { return nil }
        return bulletRun(text: text, fontName: definition.fontName)
    }

    /// The layout of one line.
    private struct LineLayout {
        var runs: [PositionedRun]
        var originX: Double
        var width: Double
        var height: Double
        var baseline: Double
    }

    /// Lays one line out.
    ///
    /// The height of the line is the pitch the line spacing rule of the
    /// paragraph gives. The baseline sits at 85 percent of the text height
    /// from the line top.
    ///
    /// The bullet of the paragraph, when the line is the first one, sits in
    /// the hanging area: at the left indent, and the text of the paragraph
    /// starts after it.
    private func layoutLine(
        _ runs: [StyledRun],
        properties: ParaProps,
        frame: LineFrame,
        isFirst: Bool,
        bullet: StyledRun?,
        stops: [Double]
    ) -> LineLayout {
        let metrics = runs.map { shaper.measure($0) }
        let bulletMetrics = bullet.map { shaper.measure($0) }
        let fontSizes = runs.map { $0.fontSize } + (bullet.map { [$0.fontSize] } ?? [])
        let textHeight = fontSizes.max() ?? 0
        let height = LineSpacing.pitch(properties: properties, textHeight: textHeight)
        let baseline = height * 0.85

        // The frame decides where the line starts and how much room it has.
        // The bullet starts the first line, where HWP draws it, and the text
        // of the first line follows it.
        let bulletWidth = isFirst ? (bulletMetrics?.advance ?? 0) : 0

        let textWidth = metrics.reduce(0.0) { $0 + $1.advance }
        let index = isFirst ? 0 : 1
        let lineStart = frame.originX(for: index, textWidth: textWidth + bulletWidth)
        let originX = lineStart + bulletWidth

        var x = originX
        var positioned: [PositionedRun] = []
        if let bullet, let bulletMetric = bulletMetrics {
            // The bullet sits at the start of the first line.
            positioned.append(
                PositionedRun(
                    run: bullet,
                    origin: LayoutPoint(x: lineStart, y: 0),
                    width: bulletMetric.advance
                )
            )
        }
        // The tabs of the line move the text after them to the next tab
        // stop. The stops are the stops of the paragraph, and a tab that is
        // past the last stop moves to the end of the line.
        for (index, run) in runs.enumerated() {
            if run.text == "\t" {
                x = TabStops.destination(stops: stops, position: x, lineWidth: frame.width)
                continue
            }
            positioned.append(
                PositionedRun(
                    run: run,
                    origin: LayoutPoint(x: x, y: 0),
                    width: metrics[index].advance
                )
            )
            x += metrics[index].advance
        }

        // A space at the end of the line hangs at the end of it, the way it
        // hangs at the end of a line of text in Word: the space is not part
        // of the width of the line.
        var width = textWidth
        if let last = positioned.last, isSpace(last.run.text) {
            width = max(0, width - last.width)
        }

        return LineLayout(
            runs: positioned,
            originX: originX,
            width: width,
            height: height,
            baseline: baseline
        )
    }

    /// Whether a text is a space.
    private func isSpace(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { ScriptClassifier.isSpace($0) }
    }
}

/// The pitch the line spacing rule of a paragraph gives. Section 9.
///
/// The rules of the specification:
///
/// - `PERCENT` is a percent of the text height of the line;
/// - `FIXED` is a fixed pitch in hundredths of a point, so 1000 is ten
///   points;
/// - `BETWEEN_FONT_LINES` and `BETWEEN_FONT_LINES_AT_LEAST` are the
///   value of the paragraph and the pitch of the font lines, the larger
///   of the two;
/// - `BETWEEN_FONT_LINES_WITH_EXTRA` adds the value to the pitch of the
///   font lines;
/// - `INHERIT_FROM_LINKED_STYLE` and `ONLY_IN_FIXED` fall back to
///   `PERCENT`, which is the rule the specification names for a rule the
///   engine does not know.
///
/// A value of zero is the pitch of the font lines, whatever the rule is,
/// and never a pitch of zero: a pitch of zero stacks the lines of a
/// paragraph on one baseline.
enum LineSpacing {
    /// The pitch of a line, in points.
    ///
    /// - Parameters:
    ///   - properties: the properties of the paragraph.
    ///   - textHeight: the height of the text of the line, in points.
    static func pitch(properties: ParaProps, textHeight: Double) -> Double {
        let value = properties.lineSpacingValue
        // The pitch of the font lines is the height of the text of the
        // line: the font of the line holds its own text.
        let fontPitch = textHeight
        // A value of zero is the pitch of the font lines, whatever the rule
        // is: a pitch of zero stacks the lines of a paragraph on one
        // baseline.
        guard value != 0 else { return fontPitch }
        switch properties.lineSpacingType {
        case .percent:
            return fontPitch * Double(value) / 100.0
        case .fixed:
            return Double(value) / 100.0
        case .betweenFontLines, .betweenFontLinesAtLeast:
            // The rule of the writer: the pitch is the value of the
            // paragraph, and the pitch of the font lines when the text of
            // the line needs more of it. The value is in hundredths of a
            // point, so three thousand is thirty points.
            return max(fontPitch, Double(value) / 100.0)
        case .betweenFontLinesWithExtra:
            return fontPitch + Double(value) / 100.0
        case .inheritFromLinkedStyle, .onlyInFixed:
            return fontPitch * Double(value) / 100.0
        }
    }
}

