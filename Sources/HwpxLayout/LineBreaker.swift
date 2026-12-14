// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The line breaking engine of the reflow mode. Section 9.
///
/// The breaker takes the runs of a paragraph and cuts them into lines.
///
/// The rules:
///
/// - the line is filled greedily;
/// - a word stays whole: the line breaks at the spaces, and a word that
///   does not fit on a line of its own is cut at a character, or the line
///   would never end;
/// - the `breakWord` setting cuts at any character.
///
/// The legal break positions and the Korean punctuation rules come from the
/// shaper: a character that may not open a line is not a break position, and
/// a character that may not close a line is not one either.
enum LineBreaker {
    /// The break setting of a paragraph.
    ///
    /// The setting of the document is a string; an unknown setting is the
    /// safe one, `KEEP_WORD`, because a word that stays whole is never
    /// wrong the way a word that is cut is.
    static func setting(of value: String) -> FitRule {
        switch value.uppercased() {
        case "BREAK_WORD":
            return .breakAnywhere
        default:
            return .breakAtLegalPositions
        }
    }

    /// Breaks the runs of a paragraph into lines.
    ///
    /// - Parameters:
    ///   - runs: the runs of the paragraph, in order.
    ///   - text: the text of the paragraph, for the legal break positions.
    ///   - width: the width a line may take.
    ///   - setting: the break setting of the paragraph.
    ///   - shaper: the shaper that measures the runs and names the legal
    ///     break positions.
    /// - Returns: the lines, each the runs that sit on it.
    static func breakLines(
        runs: [StyledRun],
        text: String,
        width: Double,
        setting: FitRule,
        shaper: TextShaper
    ) -> [[StyledRun]] {
        guard width > 0 else { return runs.isEmpty ? [[StyledRun]]() : [runs] }
        let breakAnywhere = setting == .breakAnywhere
        let candidates = shaper.breakCandidates(
            StyledText(
                text: text,
                breakSetting: breakAnywhere ? "BREAK_WORD" : ""
            )
        )

        // A paragraph whose text has no break position at all is cut at any
        // character. A paragraph of Korean without spaces has no space, and
        // a line that never breaks is a line that runs off the page.
        let positions = candidates.isEmpty
            ? Array(1..<max(1, text.count))
            : candidates

        var lines: [[StyledRun]] = []
        var current: [StyledRun] = []
        var currentWidth = 0.0
        var consumed = 0

        for run in runs {
            let runStart = consumed
            let runEnd = runStart + run.text.count
            consumed = runEnd

            // The offsets of the run where a line may break.
            let inside = positions.filter { $0 > runStart && $0 <= runEnd }
            let runWidth = measure(shaper, run)

            if inside.isEmpty {
                // The run has no break position in it: it is a whole word.
                if currentWidth + runWidth <= width {
                    current.append(run)
                    currentWidth += runWidth
                    continue
                }
                // A space that does not fit ends the line it is in: it
                // hangs at the end of the line, and the line starts over
                // with the word after it. The space belongs to the line it
                // closes, so it is never the first thing on a line.
                if isSpace(run), !current.isEmpty {
                    current.append(run)
                    lines.append(current)
                    current = []
                    currentWidth = 0
                    continue
                }
                if !current.isEmpty {
                    lines.append(current)
                    current = []
                    currentWidth = 0
                }
                for piece in cutToFit(run, width: width, shaper: shaper) {
                    let pieceWidth = measure(shaper, piece)
                    if currentWidth + pieceWidth <= width || current.isEmpty {
                        current.append(piece)
                        currentWidth += pieceWidth
                        continue
                    }
                    lines.append(current)
                    current = [piece]
                    currentWidth = pieceWidth
                }
                continue
            }

            // The run is cut at the break positions. Each part is a word,
            // and the words fill the line one by one.
            let parts = cut(run, at: inside.map { $0 - runStart })
            for part in parts {
                let partWidth = measure(shaper, part)
                if currentWidth + partWidth <= width {
                    current.append(part)
                    currentWidth += partWidth
                    continue
                }
                // A space that does not fit ends the line it is in: it
                // hangs at the end of the line, and the line starts over
                // with the word after it.
                if isSpace(part), !current.isEmpty {
                    current.append(part)
                    lines.append(current)
                    current = []
                    currentWidth = 0
                    continue
                }
                // The word does not fit on the line. The line is closed and
                // the word goes to the next line whole.
                if !current.isEmpty {
                    lines.append(current)
                    current = []
                    currentWidth = 0
                }
                if partWidth <= width {
                    current.append(part)
                    currentWidth = partWidth
                    continue
                }
                // The word is longer than a whole line: it is cut at the
                // character that fits, or the line would never end.
                for piece in cutToFit(part, width: width, shaper: shaper) {
                    if measure(shaper, piece) + currentWidth <= width || current.isEmpty {
                        current.append(piece)
                        currentWidth += measure(shaper, piece)
                        continue
                    }
                    lines.append(current)
                    current = [piece]
                    currentWidth = measure(shaper, piece)
                }
            }
        }

        if !current.isEmpty {
            lines.append(current)
        }
        return lines
    }

    /// Cuts a run at the offsets of the break positions.
    ///
    /// The parts keep the properties of the run, so every part is drawn with
    /// the same font, the same width ratio and the same letter spacing. A
    /// tab is never cut: it is one character and it moves the text after it
    /// to the next tab stop.
    static func cut(_ run: StyledRun, at offsets: [Int]) -> [StyledRun] {
        if run.text == "\t" {
            return [run]
        }
        let characters = Array(run.text)
        var result: [StyledRun] = []
        var start = 0
        for offset in offsets {
            guard offset > start, offset <= characters.count else { continue }
            let text = String(characters[start..<offset])
            if !text.isEmpty {
                result.append(StyledRun(text: text, script: run.script, properties: run.properties))
            }
            start = offset
        }
        let rest = String(characters[start...])
        if !rest.isEmpty {
            result.append(StyledRun(text: rest, script: run.script, properties: run.properties))
        }
        if result.isEmpty {
            result.append(run)
        }
        return result
    }

    /// The width of a run, measured by the shaper.
    private static func measure(_ shaper: TextShaper, _ run: StyledRun) -> Double {
        // A tab takes no width of its own: it moves the text after it to
        // the next tab stop.
        if run.text == "\t" { return 0 }
        return shaper.measure(run).advance
    }

    /// Whether a run is a space.
    ///
    /// A run of spaces is a space: the space between two words is one run
    /// of its own, because the text is split by script class and a space is
    /// not a letter.
    private static func isSpace(_ run: StyledRun) -> Bool {
        !run.text.isEmpty && run.text.allSatisfy { ScriptClassifier.isSpace($0) }
    }

    /// Cuts a run that is wider than a whole line into the pieces that fit.
    ///
    /// A word that is longer than the line it is on is cut at a character,
    /// or the line would never end. The pieces keep the properties of the
    /// run, so every piece is drawn with the same font.
    ///
    /// The width of a piece is measured with the shaper, so the piece that
    /// is measured is the piece that is drawn.
    private static func cutToFit(
        _ run: StyledRun,
        width: Double,
        shaper: TextShaper
    ) -> [StyledRun] {
        var result: [StyledRun] = []
        var rest = run
        while true {
            let restWidth = measure(shaper, rest)
            if restWidth <= width || rest.text.count <= 1 {
                result.append(rest)
                return result
            }
            let characters = Array(rest.text)
            var head = ""
            for character in characters {
                let candidate = head + String(character)
                let candidateWidth = measure(shaper, StyledRun(
                    text: candidate,
                    script: rest.script,
                    properties: rest.properties
                ))
                if candidateWidth > width, !head.isEmpty { break }
                head = candidate
            }
            if head.isEmpty {
                // Not even one character fits: the rest goes on the line as
                // it is, or the line would never end.
                result.append(rest)
                return result
            }
            result.append(
                StyledRun(text: head, script: rest.script, properties: rest.properties)
            )
            rest = StyledRun(
                text: String(characters[head.count...]),
                script: rest.script,
                properties: rest.properties
            )
        }
    }
}
