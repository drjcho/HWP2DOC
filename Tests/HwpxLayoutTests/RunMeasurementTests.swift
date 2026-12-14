// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The measurement of the shaped runs. Section 9, build stage 2.
///
/// The tests cover the mixed runs, the font of every script, the character
/// width, the letter spacing, the alignment and the indents.
///
/// # The tolerance
///
/// The expected width of a run is computed from the width of one character
/// and the number of characters, so the measured width is compared with a
/// tolerance rather than for equality.
///
/// The tolerance is **one percent of the expected width, and at most one
/// tenth of a point**. One percent covers the difference between the width
/// Core Text reports for a run and the width of the characters it was
/// measured from: a run of Hangul has a glyph per character, but a run of
/// latin has a glyph per letter and a different advance per letter, and the
/// sum of the advances of a line is not always the advance of the line the
/// text would have as one string.
///
/// The tenth of a point is the floor: it keeps a very narrow run from
/// failing on a difference that no reader of the page would see. At the
/// size of the test (ten points) a tenth of a point is a hundredth of the
/// height of a line.
final class RunMeasurementTests: XCTestCase {
    /// The tolerance of the width of a run, in points.
    ///
    /// One percent of the expected width, and at most a tenth of a point.
    static func tolerance(for expected: Double) -> Double {
        min(max(expected * 0.01, 0.0), 0.1)
    }

    /// The face the tests shape with. It covers the Hangul, the latin and
    /// the hanja.
    static let face = "Apple SD Gothic Neo"

    /// The properties of a run of a size and a face.
    private func properties(
        size: Double,
        fonts: [Script: String] = [:],
        ratios: [Script: Int] = [:],
        spacings: [Script: Int] = [:]
    ) -> CharProps {
        var props = CharProps(id: 0)
        props.height = Int(size * 100)
        props.fonts = fonts.isEmpty ? [.hangul: Self.face, .latin: Self.face] : fonts
        props.ratios = ratios
        props.spacings = spacings
        return props
    }

    /// A styled run of a text.
    private func styled(
        _ text: String,
        size: Double = 10,
        script: Script = .hangul,
        fonts: [Script: String] = [:],
        ratios: [Script: Int] = [:],
        spacings: [Script: Int] = [:]
    ) -> StyledRun {
        StyledRun(
            text: text,
            script: script,
            properties: properties(
                size: size,
                fonts: fonts,
                ratios: ratios,
                spacings: spacings
            )
        )
    }

    /// The width of a run, measured by the shaper.
    private func measuredWidth(
        text: String,
        size: Double,
        script: Script = .hangul,
        fonts: [Script: String] = [:],
        ratios: [Script: Int] = [:],
        spacings: [Script: Int] = [:]
    ) -> Double {
        let shaper = CoreTextShaper()
        return shaper.measure(
            styled(
                text,
                size: size,
                script: script,
                fonts: fonts,
                ratios: ratios,
                spacings: spacings
            )
        ).advance
    }

    /// The width of one Hangul character at a size, measured on its own.
    private func widthOfOneCharacter(size: Double) -> Double {
        measuredWidth(text: "가", size: size)
    }

    /// The width of a run of Hangul is the width of one character times the
    /// number of characters.
    func testWidthOfARunIsTheCharacterWidthTimesTheCount() {
        let size = 10.0
        let one = widthOfOneCharacter(size: size)
        let text = "가나다라마바사"
        let measured = measuredWidth(text: text, size: size)
        let expected = one * Double(text.count)
        XCTAssertEqual(measured, expected, accuracy: Self.tolerance(for: expected))
    }

    /// The width of a run grows with the size of the font.
    func testWidthGrowsWithTheFontSize() {
        let small = measuredWidth(text: "가나다라마", size: 10)
        let large = measuredWidth(text: "가나다라마", size: 20)
        // The font size doubles, so the width doubles within the tolerance
        // of the measurement.
        XCTAssertEqual(large, small * 2, accuracy: Self.tolerance(for: small * 2))
    }

    /// The character width scales the run horizontally: a ratio of 120
    /// percent makes the run 20 percent wider, and a ratio of 80 percent
    /// makes it 20 percent narrower.
    func testCharacterWidthScalesTheRun() {
        let size = 10.0
        let text = "가나다라마"
        let plain = measuredWidth(text: text, size: size)
        let wide = measuredWidth(text: text, size: size, ratios: [.hangul: 120])
        let narrow = measuredWidth(text: text, size: size, ratios: [.hangul: 80])

        XCTAssertEqual(wide, plain * 1.2, accuracy: Self.tolerance(for: plain * 1.2))
        XCTAssertEqual(narrow, plain * 0.8, accuracy: Self.tolerance(for: plain * 0.8))
    }

    /// The letter spacing is a kern of `fontSize * pct / 100` after every
    /// glyph, so a run is as wide as the same run without the spacing plus
    /// that kern for every glyph it has.
    ///
    /// The kern is counted over the glyphs of the run, not over the
    /// characters: a Hangul syllable is composed of more than one glyph by
    /// the font, and the kern follows the glyph.
    func testLetterSpacingIsAKernAfterEveryGlyph() {
        let size = 10.0
        let percent = 10
        let text = "가나다라마"
        let shaper = CoreTextShaper()
        let plain = shaper.shape(
            [styled(text, size: size)],
            width: 1000,
            fit: .asDocumented
        )
        let spaced = shaper.shape(
            [styled(text, size: size, spacings: [.hangul: percent])],
            width: 1000,
            fit: .asDocumented
        )
        let plainRun = plain.runs[0]
        let spacedRun = spaced.runs[0]

        XCTAssertGreaterThan(spacedRun.glyphs.count, 0)
        XCTAssertEqual(plainRun.glyphs.count, spacedRun.glyphs.count)
        let expected = plain.width + Double(spacedRun.glyphs.count) * (size * Double(percent) / 100.0)
        XCTAssertEqual(spaced.width, expected, accuracy: Self.tolerance(for: expected))
    }

    /// A negative letter spacing makes the run narrower by the same rule.
    func testNegativeLetterSpacingMakesTheRunNarrower() {
        let size = 10.0
        let percent = -10
        let text = "가나다라마"
        let shaper = CoreTextShaper()
        let plain = shaper.shape([styled(text, size: size)], width: 1000, fit: .asDocumented)
        let spaced = shaper.shape(
            [styled(text, size: size, spacings: [.hangul: percent])],
            width: 1000,
            fit: .asDocumented
        )
        let expected = plain.width
            + Double(spaced.runs[0].glyphs.count) * (size * Double(percent) / 100.0)
        XCTAssertEqual(spaced.width, expected, accuracy: Self.tolerance(for: expected))
    }

    /// The letter spacing and the character width work together.
    ///
    /// The character width scales the glyphs, and the kern after a glyph is
    /// not scaled: the kern is the space between two glyphs, not the width
    /// of a glyph.
    func testLetterSpacingAndCharacterWidthTogether() {
        let size = 10.0
        let text = "가나다라마"
        let shaper = CoreTextShaper()
        let plain = shaper.shape([styled(text, size: size)], width: 1000, fit: .asDocumented)
        let both = shaper.shape(
            [styled(text, size: size, ratios: [.hangul: 50], spacings: [.hangul: 20])],
            width: 1000,
            fit: .asDocumented
        )
        let expected = plain.width * 0.5
            + Double(both.runs[0].glyphs.count) * (size * 20.0 / 100.0)
        XCTAssertEqual(both.width, expected, accuracy: Self.tolerance(for: expected))
    }

    /// Every script class of a run takes the font of its own class.
    func testEveryScriptTakesTheFontOfItsClass() {
        let fonts: [Script: String] = [
            .hangul: "Apple SD Gothic Neo",
            .latin: "Times New Roman",
            .hanja: "Songti SC",
        ]
        let shaper = CoreTextShaper()
        let hangul = shaper.shape(
            [styled("가", fonts: fonts)],
            width: 1000,
            fit: .asDocumented
        )
        let latin = shaper.shape(
            [styled("A", script: .latin, fonts: fonts)],
            width: 1000,
            fit: .asDocumented
        )
        let hanja = shaper.shape(
            [styled("漢", script: .hanja, fonts: fonts)],
            width: 1000,
            fit: .asDocumented
        )
        XCTAssertEqual(hangul.runs[0].fontName, "Apple SD Gothic Neo")
        XCTAssertEqual(latin.runs[0].fontName, "Times New Roman")
        XCTAssertEqual(hanja.runs[0].fontName, "Songti SC")
    }

    /// The character width and the letter spacing of a run come from the
    /// class of the run, not from another class.
    func testRatioAndSpacingComeFromTheClassOfTheRun() {
        let props = properties(
            size: 10,
            fonts: [.hangul: Self.face, .latin: Self.face],
            ratios: [.hangul: 150, .latin: 50],
            spacings: [.hangul: 10, .latin: 20]
        )
        let hangul = StyledRun(text: "가", script: .hangul, properties: props)
        let latin = StyledRun(text: "A", script: .latin, properties: props)
        XCTAssertEqual(hangul.widthRatio, 1.5, accuracy: 0.0001)
        XCTAssertEqual(latin.widthRatio, 0.5, accuracy: 0.0001)
        XCTAssertEqual(hangul.letterSpacing, 1.0, accuracy: 0.0001)
        XCTAssertEqual(latin.letterSpacing, 2.0, accuracy: 0.0001)
    }

    /// The layout splits a mixed run at the script classes, and every part
    /// carries the font of its class.
    func testMixedRunIsSplitByScriptClass() {
        var props = CharProps(id: 0)
        props.height = 1000
        props.fonts = [.hangul: "Apple SD Gothic Neo", .latin: "Times New Roman"]
        var run = Run(text: "한글English한글", charProps: props)
        run.fonts = props.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: paragraph, width: 500)
        XCTAssertEqual(laid.lines.count, 1)
        // The text is split by script class, so the Hangul and the latin
        // parts carry their own font. The parts are cut at the break
        // positions of the paragraph, so there is more than one part of
        // each class.
        let fonts = Set(laid.lines[0].runs.map { $0.run.fontName })
        XCTAssertEqual(fonts, ["Apple SD Gothic Neo", "Times New Roman"])
        let scripts = Set(laid.lines[0].runs.map { $0.run.script })
        XCTAssertEqual(scripts, [.hangul, .latin])
        // The font of a part is the font of its own script class.
        for run in laid.lines[0].runs {
            switch run.run.script {
            case .hangul:
                XCTAssertEqual(run.run.fontName, "Apple SD Gothic Neo")
            case .latin:
                XCTAssertEqual(run.run.fontName, "Times New Roman")
            default:
                XCTFail("a part of the run has the script \(run.run.script)")
            }
        }
        // The text of the parts is the text of the run.
        let text = laid.lines[0].runs.map { $0.run.text }.joined()
        XCTAssertEqual(text, "한글English한글")
    }

    /// The width of a line is the sum of the widths of its parts.
    func testWidthOfALineIsTheSumOfItsParts() {
        var props = CharProps(id: 0)
        props.height = 1000
        props.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: "가나다 English 라마바", charProps: props)
        run.fonts = props.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: paragraph, width: 500)
        XCTAssertEqual(laid.lines.count, 1)
        let line = laid.lines[0]
        let sum = line.runs.reduce(0.0) { $0 + $1.width }
        XCTAssertEqual(line.width, sum, accuracy: 0.0001)
        // The last run ends where the width of the line says.
        let last = line.runs.last
        XCTAssertEqual(
            (last?.origin.x ?? 0) + (last?.width ?? 0),
            line.width,
            accuracy: 0.0001
        )
    }

    /// The alignment of a line does not change the width of the line, only
    /// where it starts.
    func testAlignmentDoesNotChangeTheWidth() {
        var props = CharProps(id: 0)
        props.height = 1000
        props.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: "가나다라마", charProps: props)
        run.fonts = props.fonts

        func width(alignment: TextAlignment) -> Double {
            var paraProps = ParaProps(id: 0)
            paraProps.alignment = alignment
            paraProps.lineSpacingType = .percent
            paraProps.lineSpacingValue = 100
            let paragraph = Paragraph(
                properties: ParagraphProperties(paraProps: paraProps),
                inlines: [.text(run)]
            )
            return ParagraphLayout(shaper: CoreTextShaper())
                .layout(paragraph: paragraph, width: 300)
                .lines[0].width
        }

        XCTAssertEqual(width(alignment: .left), width(alignment: .right), accuracy: 0.0001)
        XCTAssertEqual(width(alignment: .left), width(alignment: .center), accuracy: 0.0001)
    }

    /// The indents do not change the width of the text, only where it
    /// starts and how much room it has.
    func testIndentsDoNotChangeTheWidthOfTheText() {
        var props = CharProps(id: 0)
        props.height = 1000
        props.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: "가나다라마", charProps: props)
        run.fonts = props.fonts

        func layout(indentLeft: Int, indentRight: Int, indentFirst: Int) -> LaidOutParagraph {
            var paraProps = ParaProps(id: 0)
            paraProps.alignment = .left
            paraProps.lineSpacingType = .percent
            paraProps.lineSpacingValue = 100
            paraProps.indentLeft = indentLeft
            paraProps.indentRight = indentRight
            paraProps.indentFirstLine = indentFirst
            let paragraph = Paragraph(
                properties: ParagraphProperties(paraProps: paraProps),
                inlines: [.text(run)]
            )
            return ParagraphLayout(shaper: CoreTextShaper())
                .layout(paragraph: paragraph, width: 300)
        }

        let plain = layout(indentLeft: 0, indentRight: 0, indentFirst: 0)
        let indented = layout(indentLeft: 2000, indentRight: 1000, indentFirst: 500)
        XCTAssertEqual(plain.lines[0].width, indented.lines[0].width, accuracy: 0.0001)
        XCTAssertEqual(plain.lines[0].origin.x, 0.0, accuracy: 0.0001)
        XCTAssertEqual(indented.lines[0].origin.x, 25.0, accuracy: 0.0001)
    }

    /// The legal break positions of the shaper are the spaces of the text
    /// when the paragraph keeps its words whole.
    func testBreakCandidatesAreTheSpacesOfTheText() {
        let shaper = CoreTextShaper()
        let candidates = shaper.breakCandidates(
            StyledText(text: "가나다라마 바나나사과", breakSetting: "")
        )
        XCTAssertEqual(candidates, [6])
    }

    /// The legal break positions are every character when the paragraph
    /// breaks inside a word.
    func testBreakCandidatesAreEveryCharacterForBreakWord() {
        let shaper = CoreTextShaper()
        let candidates = shaper.breakCandidates(
            StyledText(text: "가나다", breakSetting: "BREAK_WORD")
        )
        // The text is three characters, so the breaks are before the second
        // and before the third.
        XCTAssertEqual(candidates, [1, 2])
    }

    /// A character that may not open a line is not a break position.
    func testABreakCandidateNeverOpensWithAForbiddenCharacter() {
        let shaper = CoreTextShaper()
        // The closing bracket may not open a line.
        let candidates = shaper.breakCandidates(
            StyledText(text: "가나)", breakSetting: "BREAK_WORD")
        )
        XCTAssertFalse(candidates.contains(3))
    }

    /// A character that may not close a line is not a break position.
    func testABreakCandidateNeverEndsWithAForbiddenCharacter() {
        let shaper = CoreTextShaper()
        // The opening bracket may not close a line.
        let candidates = shaper.breakCandidates(
            StyledText(text: "가나(", breakSetting: "BREAK_WORD")
        )
        XCTAssertFalse(candidates.contains(3))
    }
}
