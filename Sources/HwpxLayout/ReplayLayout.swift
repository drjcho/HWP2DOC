// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The layout of one paragraph in the replay mode. Section 9, stage 3.
///
/// The replay mode uses the line breaks the document already carries: the
/// cached line segments of the paragraph. Hangul computed those breaks
/// when it wrote the file, and reproducing them is closer to the original
/// page than breaking the lines again.
///
/// The rules, from section 9 and the measurements of section 5:
///
/// - a line starts at the `textPos` of its segment and ends at the
///   `textPos` of the next one;
/// - the pitch of the line is `vertSize + spacing`;
/// - the baseline sits at the `baseline` of the segment from the line top;
/// - the line is then fitted to the width that is left over: a justified
///   paragraph spreads the difference over its word spaces and a
///   distributed paragraph over its character gaps, and neither stretches
///   the last line of a justified paragraph;
/// - a line that is too wide has its letter spacing tightened down to
///   minus 5 percent of the font size, and is scaled down to 90 percent
///   of the width after that;
/// - a line that still does not fit ends the replay: the paragraph falls
///   back to the reflow mode and the report holds a `warning`.
enum ReplayLayout {
    /// The layout of one line in the replay mode.
    struct LineLayout {
        var runs: [PositionedRun]
        var originX: Double
        var width: Double
        var height: Double
        var baseline: Double
    }

    /// The result of the replay of one paragraph.
    struct Result {
        /// The lines of the paragraph.
        var lines: [LaidOutLine]
        /// The step the fitting of the lines ended on.
        var fit: FitStep
        /// The reason the replay was given up, when it was.
        var failure: String?
    }

    /// The step the fitting of a line ended on. Section 9.
    ///
    /// The steps are in the order the layout tries them: the natural width,
    /// then the stretched width of a justified or a distributed paragraph,
    /// then the tightened letter spacing, then the scaled down width, and
    /// at the end the reflow mode.
    enum FitStep: String, Equatable, Sendable {
        /// The line took its natural width.
        case natural
        /// The line was stretched over its word spaces.
        case justified
        /// The line was stretched over its character gaps.
        case distributed
        /// The line was tightened by its letter spacing.
        case tightened
        /// The line was scaled down to 90 percent of the width.
        case scaled
        /// The line did not fit and the paragraph was reflowed.
        case reflowed
    }

    /// The smallest letter spacing the tightening of a line may reach, as a
    /// percent of the font size.
    static let minimumLetterSpacingPercent = -5.0

    /// The width a line is scaled down to when the tightened letter spacing
    /// is not enough.
    static let scaledWidthPercent = 90.0

    /// Lays a paragraph out in the replay mode and returns the paragraph.
    ///
    /// The offsets of the runs count the code units of the text, which is
    /// the rule of `textPos` of section 5: the text counts its code units,
    /// an inline control counts 8 and a tab or a line break counts 1.
    ///
    /// - Parameters:
    ///   - paragraph: the paragraph to lay out.
    ///   - items: the items of the paragraph, in order.
    ///   - width: the width the text of the paragraph may take.
    ///   - shaper: the shaper the layout uses.
    /// - Returns: the laid out paragraph, or nothing when the segments do
    ///   not cover the content of the paragraph or a line does not fit.
    static func layout(
        paragraph: Paragraph,
        items: [ParagraphItem],
        width: Double,
        shaper: TextShaper
    ) -> LaidOutParagraph? {
        let measured = ParagraphOffsets.of(items)
        guard let result = layout(
            paragraph: paragraph,
            segments: paragraph.lineSegments,
            runs: measured.offsets,
            textLength: measured.end,
            width: width,
            shaper: shaper
        ) else { return nil }
        let properties = paragraph.properties.paraProps
        return LaidOutParagraph(
            lines: result.lines,
            alignment: properties.alignment,
            indentLeft: Double(properties.clampedIndents.left) / 100.0,
            indentRight: Double(properties.clampedIndents.right) / 100.0,
            indentFirstLine: Double(properties.clampedIndents.first) / 100.0,
            spaceBefore: Double(properties.spaceBefore) / 100.0,
            spaceAfter: Double(properties.spaceAfter) / 100.0,
            properties: properties,
            mode: .replay,
            fit: result.fit
        )
    }

    /// Lays a paragraph out in the replay mode.
    ///
    /// - Parameters:
    ///   - paragraph: the paragraph to lay out.
    ///   - segments: the cached line segments of the paragraph.
    ///   - runs: the runs of the paragraph, in order, with the offset of
    ///     each run in the text of the paragraph.
    ///   - textLength: the position of the end of the text of the
    ///     paragraph, in code units.
    ///   - width: the width the text of the paragraph may take.
    ///   - shaper: the shaper the layout uses.
    /// - Returns: the lines of the paragraph, or nothing when the segments
    ///   do not cover the content of the paragraph.
    static func layout(
        paragraph: Paragraph,
        segments: [LineSegment],
        runs: [(run: StyledRun, offset: Int, length: Int)],
        textLength: Int,
        width: Double,
        shaper: TextShaper
    ) -> Result? {
        guard !segments.isEmpty, !runs.isEmpty else { return nil }
        let properties = paragraph.properties.paraProps

        // The segments must cover the content of the paragraph: the first
        // one starts at the beginning and the last one ends at the end.
        let totalLength = textLength
        guard segments[0].textPos == 0 else { return nil }
        guard let last = segments.last, last.textPos <= totalLength else { return nil }

        // The frame of the paragraph decides the room of every line and
        // where every line starts. It is the same frame the reflow mode
        // uses, so the two modes agree about the lines of a paragraph.
        let frame = LineFrame.frame(properties: properties, width: width)
        let available = frame.boxWidth

        var lines: [LaidOutLine] = []
        var y = 0.0
        var fit = FitStep.natural

        for (index, segment) in segments.enumerated() {
            let start = segment.textPos
            let end = index + 1 < segments.count ? segments[index + 1].textPos : totalLength
            guard end >= start else { return nil }
            let lineRuns = runs
                .filter { $0.offset < end && ($0.offset + $0.length) > start }
                .map { slice($0, from: start, to: end) }
            guard !lineRuns.isEmpty else { return nil }

            let fitted = fitLine(
                lineRuns.map { $0.run },
                properties: properties,
                frame: frame,
                segment: segment,
                isFirst: index == 0,
                isLast: index == segments.count - 1,
                lineWidth: width,
                available: available,
                shaper: shaper
            )
            guard let fitted else { return nil }
            fit = worst(of: fit, and: fitted.step)

            lines.append(
                LaidOutLine(
                    runs: fitted.layout.runs,
                    origin: LayoutPoint(x: fitted.layout.originX, y: y),
                    width: fitted.layout.width,
                    height: fitted.layout.height,
                    baseline: fitted.layout.baseline,
                    lineIndex: index
                )
            )
            y += fitted.layout.height
        }

        return Result(lines: lines, fit: fit, failure: nil)
    }

    /// The runs of one line, cut at the bounds of the line.
    ///
    /// A run that reaches over the end of the line is cut, so the glyphs of
    /// the run on the line are the glyphs of the line.
    private static func slice(
        _ item: (run: StyledRun, offset: Int, length: Int),
        from start: Int,
        to end: Int
    ) -> (run: StyledRun, offset: Int, length: Int) {
        let lower = max(0, start - item.offset)
        let upper = min(item.length, end - item.offset)
        guard lower < upper else { return item }
        let text = String(item.run.text.dropFirst(lower).prefix(upper - lower))
        return (run: StyledRun(text: text, script: item.run.script, properties: item.run.properties),
                offset: item.offset + lower,
                length: upper - lower)
    }

    /// The step that is further down the chain of the two.
    private static func worst(of a: FitStep, and b: FitStep) -> FitStep {
        let order: [FitStep] = [.natural, .justified, .distributed, .tightened, .scaled, .reflowed]
        guard let first = order.firstIndex(of: a), let second = order.firstIndex(of: b) else { return a }
        return order[max(first, second)]
    }

    /// The result of the fitting of one line.
    struct FittedLine {
        var layout: LineLayout
        var step: FitStep
    }

    /// Fits one line to the width that is left over.
    ///
    /// The line is measured first. A line that fits takes its natural
    /// width, and a justified or a distributed line takes the width that is
    /// left over. A line that is too wide is tightened and then scaled
    /// down, and a line that still does not fit ends the replay.
    private static func fitLine(
        _ runs: [StyledRun],
        properties: ParaProps,
        frame: LineFrame,
        segment: LineSegment,
        isFirst: Bool,
        isLast: Bool,
        lineWidth: Double,
        available: Double,
        shaper: TextShaper
    ) -> FittedLine? {
        // The frame of the paragraph holds the rule: the room of the line
        // and the place the line starts at. The hanging indent moves the
        // lines after the first one to the right, so the room the text may
        // take is smaller for them.
        let index = isFirst ? 0 : 1
        let contentWidth = frame.room(for: index)
        let offset = max(0, available - contentWidth)

        // The height and the baseline of the line come from the segment, in
        // the units of the model: the pitch is `vertSize + spacing` and the
        // baseline is the `baseline` of the segment from the line top.
        let height = Double(segment.vertSize + segment.spacing) / 100.0
        let baseline = Double(segment.baseline) / 100.0

        let metrics = runs.map { shaper.measure($0) }
        let natural = metrics.reduce(0.0) { $0 + $1.advance }

        // The alignment of the paragraph decides how the room that is left
        // over is used. The last line of a justified paragraph keeps its
        // natural width.
        let stretches = properties.alignment == .justify || properties.alignment == .distribute
        let lastOfJustified = properties.alignment == .justify && isLast
        let originX = frame.originX(for: index, textWidth: natural)

        if natural <= contentWidth {
            guard stretches, !lastOfJustified else {
                return FittedLine(
                    layout: layout(
                        runs: runs,
                        metrics: metrics,
                        originX: originX,
                        height: height,
                        baseline: baseline
                    ),
                    step: .natural
                )
            }
            // The room that is left over is spread over the word spaces of
            // a justified line and over the character gaps of a distributed
            // line.
            let step: FitStep = properties.alignment == .justify ? .justified : .distributed
            return FittedLine(
                layout: layout(
                    runs: runs,
                    metrics: metrics,
                    originX: originX,
                    height: height,
                    baseline: baseline,
                    extra: contentWidth - natural,
                    spread: step
                ),
                step: step
            )
        }

        // The line is too wide. The letter spacing is tightened first, down
        // to minus 5 percent of the font size, and the width is scaled down
        // to 90 percent after that.
        let tightened = tighten(runs: runs, metrics: metrics, shaper: shaper)
        if tightened.width <= contentWidth {
            return FittedLine(
                layout: layout(
                    runs: tightened.runs,
                    metrics: tightened.metrics,
                    originX: originX,
                    height: height,
                    baseline: baseline
                ),
                step: .tightened
            )
        }

        // The tightened line is still too wide. The width of the line is
        // scaled down to 90 percent of what it is, so the line fits. A
        // line that still does not fit ends the replay: the paragraph is
        // reflowed and the report holds a warning.
        let target = tightened.width * scaledWidthPercent / 100.0
        guard target <= contentWidth else { return nil }
        let factor = target / tightened.width
        return FittedLine(
            layout: layout(
                runs: tightened.runs,
                metrics: tightened.metrics.map { scale($0, by: factor) },
                originX: originX,
                height: height,
                baseline: baseline
            ),
            step: .scaled
        )
    }

    /// The result of the tightening of a line.
    struct Tightened {
        var runs: [StyledRun]
        var metrics: [RunMetrics]
        var width: Double
    }

    /// Tightens the letter spacing of a line.
    ///
    /// The letter spacing of a run is a percent of the font size. The
    /// tightening takes it down to minus 5 percent of the font size, so the
    /// line loses the room the spacing takes.
    private static func tighten(
        runs: [StyledRun],
        metrics: [RunMetrics],
        shaper: TextShaper
    ) -> Tightened {
        var tightenedRuns: [StyledRun] = []
        var tightenedMetrics: [RunMetrics] = []
        for (index, run) in runs.enumerated() {
            let metric = metrics[index]
            let current = Double(run.properties.spacings[run.script] ?? 0)
            let lowest = minimumLetterSpacingPercent
            guard current > lowest else {
                tightenedRuns.append(run)
                tightenedMetrics.append(metric)
                continue
            }
            var properties = run.properties
            properties.spacings[run.script] = Int(lowest.rounded())
            let tightened = StyledRun(text: run.text, script: run.script, properties: properties)
            tightenedRuns.append(tightened)
            tightenedMetrics.append(shaper.measure(tightened))
        }
        let width = tightenedMetrics.reduce(0.0) { $0 + $1.advance }
        return Tightened(runs: tightenedRuns, metrics: tightenedMetrics, width: width)
    }

    /// The metrics of a run, scaled by a factor.
    private static func scale(_ metric: RunMetrics, by factor: Double) -> RunMetrics {
        RunMetrics(
            advance: metric.advance * factor,
            ascent: metric.ascent,
            descent: metric.descent
        )
    }

    /// The layout of a line, with the runs placed at their positions.
    private static func layout(
        runs: [StyledRun],
        metrics: [RunMetrics],
        originX: Double,
        height: Double,
        baseline: Double,
        extra: Double = 0,
        spread: FitStep? = nil
    ) -> LineLayout {
        var x = originX
        var positioned: [PositionedRun] = []

        // The room that is left over is spread over the word spaces of a
        // justified line and over the character gaps of a distributed one.
        let spaceCount = countSpaces(in: runs)
        let characterCount = runs.reduce(0) { $0 + $1.text.count }
        var wordExtra = 0.0
        var characterExtra = 0.0
        if let spread {
            switch spread {
            case .justified:
                if spaceCount > 0 { wordExtra = extra / Double(spaceCount) }
            case .distributed:
                if characterCount > 1 { characterExtra = extra / Double(characterCount - 1) }
            default:
                break
            }
        }

        for (index, run) in runs.enumerated() {
            let metric = metrics[index]
            if run.text == "\t" {
                continue
            }
            var width = metric.advance
            if spread == .justified {
                width += wordExtra * Double(run.text.filter { $0 == " " }.count)
            } else if spread == .distributed {
                width += characterExtra * Double(max(0, run.text.count - 1))
            }
            positioned.append(
                PositionedRun(
                    run: run,
                    origin: LayoutPoint(x: x, y: 0),
                    width: width
                )
            )
            x += width
        }

        // A space at the end of the line hangs at the end of it, the way it
        // hangs at the end of a line of text in Word: the space is not part
        // of the width of the line.
        var lineWidth = x - originX
        if let last = positioned.last, isSpace(last.run.text) {
            lineWidth = max(0, lineWidth - last.width)
        }

        return LineLayout(
            runs: positioned,
            originX: originX,
            width: lineWidth,
            height: height,
            baseline: baseline
        )
    }

    /// Whether a text is a space.
    private static func isSpace(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { ScriptClassifier.isSpace($0) }
    }

    /// The number of spaces in the runs of a line.
    private static func countSpaces(in runs: [StyledRun]) -> Int {
        runs.reduce(0) { $0 + $1.text.filter { $0 == " " }.count }
    }
}
