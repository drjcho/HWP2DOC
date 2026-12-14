// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The geometry of the paragraph layout. Section 9, build stage 1.
///
/// One paragraph, one font, the reflow mode, one page. The line pitch is the
/// font size times the line spacing percent, and the baseline sits at 85
/// percent of the text height from the line top.
final class ParagraphGeometryTests: XCTestCase {
    /// The tolerance of the geometry assertions, in points.
    ///
    /// The layout multiplies and divides a few times, so the numbers are
    /// compared with a tolerance rather than for equality. A tolerance of
    /// one hundredth of a point is a hundredth of a millimetre on the page:
    /// far below anything a reader can see, and far above the noise of the
    /// floating point arithmetic.
    static let tolerance = 0.01

    /// The face the tests lay out with. The face covers the Korean, the
    /// latin and the hanja, so one font can shape every script of a test.
    static let face = "Apple SD Gothic Neo"

    /// A paragraph with one run of text.
    private func paragraph(
        text: String,
        fontSize: Double,
        lineSpacingPercent: Int = 100,
        alignment: TextAlignment = .left,
        indentLeft: Int = 0,
        indentRight: Int = 0,
        indentFirstLine: Int = 0,
        spaceBefore: Int = 0,
        spaceAfter: Int = 0
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face, .hanja: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = [.hangul: Self.face, .latin: Self.face, .hanja: Self.face]
        var paraProps = ParaProps(id: 0)
        paraProps.alignment = alignment
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = lineSpacingPercent
        paraProps.indentLeft = indentLeft
        paraProps.indentRight = indentRight
        paraProps.indentFirstLine = indentFirstLine
        paraProps.spaceBefore = spaceBefore
        paraProps.spaceAfter = spaceAfter
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// The line height of a line of a paragraph, and the baseline.
    func testLineHeightIsFontSizeTimesLineSpacingPercent() {
        let fontSize = 10.0
        let spacing = 150
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph(text: "하나", fontSize: fontSize, lineSpacingPercent: spacing),
            width: 400
        )
        XCTAssertEqual(laid.lines.count, 1)
        let line = laid.lines[0]
        XCTAssertEqual(line.height, fontSize * Double(spacing) / 100.0, accuracy: Self.tolerance)
    }

    /// The baseline sits at 85 percent of the text height from the line top.
    func testBaselineIsAtEightyFivePercentOfTextHeight() {
        let fontSize = 10.0
        let spacing = 150
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph(text: "하나", fontSize: fontSize, lineSpacingPercent: spacing),
            width: 400
        )
        let line = laid.lines[0]
        let textHeight = fontSize * Double(spacing) / 100.0
        XCTAssertEqual(line.baseline, textHeight * 0.85, accuracy: Self.tolerance)
    }

    /// The lines of a paragraph stack on one another: the top of the second
    /// line is the height of the first line below the top of the first.
    func testLinesStackByTheirHeight() {
        let fontSize = 10.0
        let spacing = 120
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraph(
                text: "가나다라마바사아자차카타파하",
                fontSize: fontSize,
                lineSpacingPercent: spacing
            ),
            width: 40
        )
        XCTAssertGreaterThan(laid.lines.count, 1)
        let lineHeight = fontSize * Double(spacing) / 100.0
        for (index, line) in laid.lines.enumerated() {
            XCTAssertEqual(line.height, lineHeight, accuracy: Self.tolerance)
            XCTAssertEqual(line.origin.y, lineHeight * Double(index), accuracy: Self.tolerance)
        }
        XCTAssertEqual(laid.height, lineHeight * Double(laid.lines.count), accuracy: Self.tolerance)
    }

    /// The space above and below the paragraph is not part of the height of
    /// the lines, but it is part of the height of the paragraph.
    func testSpaceBeforeAndAfterSurroundTheLines() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraph(
                text: "하나",
                fontSize: 10,
                lineSpacingPercent: 100,
                spaceBefore: 500,
                spaceAfter: 300
            ),
            width: 400
        )
        XCTAssertEqual(laid.spaceBefore, 5.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.spaceAfter, 3.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.height, 10.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.totalHeight, 18.0, accuracy: Self.tolerance)
    }

    /// The left indent moves the text of every line, and the first line
    /// indent moves the text of the first line only.
    func testIndentsMoveTheText() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraph(
                text: "가나다라마바사아자차카타파하",
                fontSize: 10,
                lineSpacingPercent: 100,
                indentLeft: 2000,
                indentRight: 1000,
                indentFirstLine: 500
            ),
            width: 40
        )
        XCTAssertGreaterThan(laid.lines.count, 1)
        XCTAssertEqual(laid.lines[0].origin.x, 25.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.lines[1].origin.x, 20.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.indentLeft, 20.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.indentRight, 10.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.indentFirstLine, 5.0, accuracy: Self.tolerance)
    }

    /// The right indent takes the width away from the text of a line.
    func testRightIndentShortensTheLine() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let wide = layout.layout(
            paragraph: paragraph(text: "가나다라마바사아자차카타파하", fontSize: 10),
            width: 400
        )
        let narrow = layout.layout(
            paragraph: paragraph(
                text: "가나다라마바사아자차카타파하",
                fontSize: 10,
                indentRight: 1000
            ),
            width: 400
        )
        XCTAssertEqual(wide.lines.count, 1)
        // The text takes about 121 points, so a right indent of ten points
        // is not enough to push it to a second line.
        XCTAssertEqual(narrow.lines.count, 1)
        XCTAssertEqual(narrow.indentRight, 10.0, accuracy: Self.tolerance)

        // A right indent that takes more than the width of the text leaves
        // room for less of it, so the text breaks into more lines.
        let cramped = layout.layout(
            paragraph: paragraph(
                text: "가나다라마바사아자차카타파하",
                fontSize: 10,
                indentRight: 30000
            ),
            width: 400
        )
        XCTAssertGreaterThan(cramped.lines.count, 1)
    }

    /// A line of the reflow mode breaks at a space, so a word stays whole.
    func testReflowBreaksAtASpace() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraph(text: "가나다라마 바나나사과", fontSize: 10),
            width: 60
        )
        XCTAssertEqual(laid.lines.count, 2)
        // The word stays whole: the first line holds the first word and the
        // space after it, the second line holds the second word.
        XCTAssertEqual(laid.lines[0].runs.map { $0.run.text }, ["가나다라마", " "])
        XCTAssertEqual(laid.lines[1].runs.map { $0.run.text }, ["바나나사과"])
    }

    /// The `breakWord` setting breaks at any character.
    func testBreakWordBreaksAtAnyCharacter() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        var properties = ParaProps(id: 0)
        properties.lineSpacingType = .percent
        properties.lineSpacingValue = 100
        properties.breakSetting = "BREAK_WORD"
        var charProps = CharProps(id: 0)
        charProps.height = 1000
        charProps.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: "가나다라마바나나사과", charProps: charProps)
        run.fonts = charProps.fonts
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: properties),
            inlines: [.text(run)]
        )
        let laid = layout.layout(paragraph: paragraph, width: 30)
        XCTAssertGreaterThan(laid.lines.count, 1)
        // The text of the lines together is the text of the paragraph: no
        // character is lost and none is added.
        let text = laid.lines
            .flatMap { $0.runs }
            .map { $0.run.text }
            .joined()
        XCTAssertEqual(text, "가나다라마바나나사과")
    }

    /// The alignment puts the line where the alignment says: at the left, at
    /// the right, or in the middle.
    func testAlignmentPlacesTheLine() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let width = 200.0

        let left = layout.layout(
            paragraph: paragraph(text: "가나", fontSize: 10, alignment: .left),
            width: width
        )
        XCTAssertEqual(left.lines[0].origin.x, 0.0, accuracy: Self.tolerance)

        let right = layout.layout(
            paragraph: paragraph(text: "가나", fontSize: 10, alignment: .right),
            width: width
        )
        XCTAssertEqual(
            right.lines[0].origin.x + right.lines[0].width,
            width,
            accuracy: Self.tolerance
        )

        let center = layout.layout(
            paragraph: paragraph(text: "가나", fontSize: 10, alignment: .center),
            width: width
        )
        let leftGap = center.lines[0].origin.x
        let rightGap = width - (center.lines[0].origin.x + center.lines[0].width)
        XCTAssertEqual(leftGap, rightGap, accuracy: Self.tolerance)
    }
}
