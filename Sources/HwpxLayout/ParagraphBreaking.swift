// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The line breaking of a paragraph whose lines have their own widths.
///
/// The breaker of the layer takes one width at a time, so a paragraph
/// whose lines do not all have the same width is broken here: the first
/// line is broken on its own, and the lines after it are broken on their
/// own.
enum ParagraphBreaking {
    /// Breaks the runs of a paragraph into lines, and gives every line the
    /// width it is drawn in.
    ///
    /// The first line of a paragraph may be narrower than the other lines:
    /// a first line indent moves the first line to the right, so the room
    /// the text of the first line may take is that much smaller. The lines
    /// after the first are broken to the width they are drawn in.
    ///
    /// - Parameters:
    ///   - runs: the runs of the paragraph, in order.
    ///   - text: the text of the paragraph, for the legal break positions.
    ///   - firstWidth: the width the first line may take.
    ///   - otherWidth: the width the lines after the first may take.
    ///   - setting: the break setting of the paragraph.
    ///   - shaper: the shaper that measures the runs and names the legal
    ///     break positions.
    /// - Returns: the lines, each the runs that sit on it.
    static func breakLines(
        runs: [StyledRun],
        text: String,
        firstWidth: Double,
        otherWidth: Double,
        setting: FitRule,
        shaper: TextShaper
    ) -> [[StyledRun]] {
        guard firstWidth != otherWidth else {
            return LineBreaker.breakLines(
                runs: runs,
                text: text,
                width: otherWidth,
                setting: setting,
                shaper: shaper
            )
        }

        // The first line is broken with the text of the whole paragraph, so
        // the legal break positions are the ones of the whole paragraph.
        let narrow = LineBreaker.breakLines(
            runs: runs,
            text: text,
            width: firstWidth,
            setting: setting,
            shaper: shaper
        )
        guard let first = narrow.first, !first.isEmpty else { return narrow }

        // The lines after the first are broken with the text that is left
        // over.
        let taken = first.reduce(0) { $0 + $1.text.count }
        let rest = ParagraphBreaking.runs(after: taken, of: runs)
        let restLines = LineBreaker.breakLines(
            runs: rest,
            text: String(text.dropFirst(taken)),
            width: otherWidth,
            setting: setting,
            shaper: shaper
        )
        return [first] + restLines
    }

    /// The runs of a paragraph after the given number of characters.
    ///
    /// The run that holds the characters is cut, and the parts keep the
    /// properties of the run, so the text is drawn the way it was.
    private static func runs(after count: Int, of runs: [StyledRun]) -> [StyledRun] {
        var left = count
        var result: [StyledRun] = []
        for run in runs {
            guard left > 0 else {
                result.append(run)
                continue
            }
            let characters = Array(run.text)
            if left >= characters.count {
                left -= characters.count
                continue
            }
            result.append(
                StyledRun(
                    text: String(characters[left...]),
                    script: run.script,
                    properties: run.properties
                )
            )
            left = 0
        }
        return result
    }
}
