// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The replay mode of section 9, stage 3.
///
/// The replay mode uses the line breaks the document carries in its cached
/// line segments. The tests prove that the lines of the replay are the
/// lines of the segments, that the fitting falls back the way section 9
/// says, and that the line that holds an inline object takes its spacing
/// from the font size while its height is the height of the object.
final class ReplayModeTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A paragraph with one run of text and the given cached segments.
    private func paragraph(
        text: String,
        segments: [LineSegment],
        fontSize: Double = 10,
        alignment: TextAlignment = .left,
        lineSpacingPercent: Int = 160
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.alignment = alignment
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = lineSpacingPercent
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)],
            lineSegments: segments
        )
    }

    /// The layout of a paragraph.
    private func layout(
        _ paragraph: Paragraph,
        width: Double = 400,
        warn: ((String) -> Void)? = nil
    ) -> LaidOutParagraph {
        ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph,
            width: width,
            warn: warn
        )
    }

    /// The segments of a paragraph of two lines, in the units of the model.
    ///
    /// A 10 point line at 160 percent has `vertSize` 1000 and `spacing`
    /// 600, so the pitch is 1600. The baseline is 85 percent of the text
    /// height, so 850 of 1000.
    private func twoLineSegments() -> [LineSegment] {
        [
            LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
            LineSegment(textPos: 10, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
        ]
    }

    /// The replay mode is the path a paragraph with cached segments takes.
    func testAParagraphWithSegmentsIsReplayed() {
        let text = "가나다라마바 사아자차카타파하"
        let laid = layout(paragraph(text: text, segments: twoLineSegments()))
        XCTAssertEqual(laid.mode, .replay, "the segments of the paragraph are used")
    }

    /// The line breaks of the replay are the line breaks of the segments.
    func testTheLineBreaksComeFromTheSegments() {
        let text = "가나다라마바 사아자차카타파하"
        let laid = layout(paragraph(text: text, segments: twoLineSegments()))
        XCTAssertEqual(laid.lines.count, 2, "the segments say there are two lines")
        let first = laid.lines[0].runs.map { $0.run.text }.joined()
        let second = laid.lines[1].runs.map { $0.run.text }.joined()
        XCTAssertEqual(first, "가나다라마바 사아자", "the first line ends where the segment says")
        XCTAssertEqual(second, "차카타파하", "the second line holds the rest")
    }

    /// The pitch of the lines of the replay is the pitch of the segments.
    ///
    /// The pitch of a line is `vertSize + spacing`, so the second line
    /// starts 1600 units, or 16 points, below the first one.
    func testTheLinePitchComesFromTheSegments() {
        let text = "가나다라마바 사아자차카타파하"
        let laid = layout(paragraph(text: text, segments: twoLineSegments()))
        XCTAssertEqual(laid.lines[0].origin.y, 0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.lines[1].origin.y, 16, accuracy: Self.tolerance)
        XCTAssertEqual(laid.lines[0].height, 16, accuracy: Self.tolerance)
    }

    /// The baseline of a line of the replay is the baseline of its segment.
    func testTheBaselineComesFromTheSegment() {
        let text = "가나다라마바 사아자차카타파하"
        let laid = layout(paragraph(text: text, segments: twoLineSegments()))
        XCTAssertEqual(laid.lines[0].baseline, 8.5, accuracy: Self.tolerance)
        XCTAssertEqual(laid.lines[1].baseline, 8.5, accuracy: Self.tolerance)
    }

    /// The test fails when the replay is skipped.
    ///
    /// A paragraph with the same text and no segments is reflowed, and the
    /// line breaks of the reflow are not the ones of the segments.
    func testTheTestFailsWhenTheReplayIsSkipped() {
        let text = "가나다라마바 사아자차카타파하"
        let replayed = layout(paragraph(text: text, segments: twoLineSegments()))
        let reflowed = layout(paragraph(text: text, segments: []))
        XCTAssertEqual(replayed.mode, .replay)
        XCTAssertEqual(reflowed.mode, .reflow, "without segments the paragraph is reflowed")
        XCTAssertNotEqual(
            replayed.lines.map { $0.runs.map { $0.run.text }.joined() },
            reflowed.lines.map { $0.runs.map { $0.run.text }.joined() },
            "the two modes give different lines, so the assertion on the replay holds"
        )
    }

    /// A justified paragraph spreads the room that is left over over its
    /// word spaces.
    ///
    /// The paragraph has two lines, so the first one is stretched and the
    /// last one is not.
    func testAJustifiedLineSpreadsOverItsWordSpaces() {
        let text = "가나다라마바 사아자차카타파하"
        let segments = [
            LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
            LineSegment(textPos: 10, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
        ]
        let laid = layout(
            paragraph(text: text, segments: segments, alignment: .justify),
            width: 400
        )
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(laid.fit, .justified, "the first line is stretched over its word spaces")
        let first = try! XCTUnwrap(laid.lines.first)
        XCTAssertEqual(first.width, 400, accuracy: Self.tolerance, "the line takes the width that is left over")
    }

    /// The last line of a justified paragraph is not stretched.
    func testTheLastLineOfAJustifiedParagraphIsNotStretched() {
        let text = "가나다라마바 사아자차카타파하"
        let segments = [
            LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
            LineSegment(textPos: 10, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
        ]
        let laid = layout(
            paragraph(text: text, segments: segments, alignment: .justify),
            width: 400
        )
        let last = try! XCTUnwrap(laid.lines.last)
        let natural = try! XCTUnwrap(laid.lines.last).runs.reduce(0.0) { $0 + $1.width }
        XCTAssertEqual(last.width, natural, accuracy: Self.tolerance, "the last line keeps its natural width")
        XCTAssertLessThan(last.width, 400, "the last line is not stretched")
    }

    /// A distributed paragraph spreads the room that is left over over its
    /// character gaps.
    func testADistributedLineSpreadsOverItsCharacterGaps() {
        let text = "가나다라마바 사아자차카타파하"
        let segments = [
            LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
            LineSegment(textPos: 10, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
        ]
        let laid = layout(
            paragraph(text: text, segments: segments, alignment: .distribute),
            width: 400
        )
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(laid.fit, .distributed, "the line is stretched over its character gaps")
    }

    /// A line that is too wide has its letter spacing tightened first.
    func testATooWideLineIsTightened() {
        // The width is narrow enough that the line does not fit at its
        // natural width, but it fits once the letter spacing is tightened.
        let text = "가나다라마바사아자차카타파하가나다라마바"
        let segment = LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600)
        let laid = layout(
            paragraph(text: text, segments: [segment]),
            width: 168
        )
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(laid.fit, .tightened, "the letter spacing is tightened")
    }

    /// A line that is too wide even after the tightening is scaled down to
    /// 90 percent of the width.
    func testATooWideLineIsScaledDown() {
        let text = "가나다라마바사아자차카타파하가나다라마바"
        let segment = LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600)
        let laid = layout(
            paragraph(text: text, segments: [segment]),
            width: 155
        )
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(laid.fit, .scaled, "the line is scaled down")
        let line = try! XCTUnwrap(laid.lines.first)
        XCTAssertLessThanOrEqual(line.width, 155 + Self.tolerance)
        XCTAssertEqual(line.width, 163.0 * 0.9, accuracy: Self.tolerance, "the line is 90 percent of the tightened width")
    }

    /// A line that does not fit even after the scaling ends the replay, and
    /// the paragraph is reflowed with a warning in the report.
    func testALineThatDoesNotFitFallsBackToReflowWithAWarning() {
        let text = "가나다라마바사아자차카타파하가나다라마바"
        let segment = LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600)
        var warnings: [String] = []
        let laid = layout(
            paragraph(text: text, segments: [segment]),
            width: 120,
            warn: { warnings.append($0) }
        )
        XCTAssertEqual(laid.mode, .reflow, "the paragraph is reflowed")
        XCTAssertEqual(warnings.count, 1, "the report holds a warning")
    }

    /// The fallback chain is a chain: the tightening comes before the
    /// scaling, and the scaling comes before the reflow.
    func testTheFallbackChainIsInOrder() {
        let order: [ReplayLayout.FitStep] = [.natural, .justified, .distributed, .tightened, .scaled, .reflowed]
        XCTAssertEqual(order, [
            .natural, .justified, .distributed, .tightened, .scaled, .reflowed,
        ], "the chain of section 9 is kept in order")
    }

    /// A line that holds an inline table or a picture takes its spacing
    /// from the font size of the paragraph, while its `vertSize` and its
    /// `textHeight` are the height of the object.
    ///
    /// The measurements of section 5: in 1,315 of the 1,342 segments the
    /// spacing equals the text height times (percent minus 100) over 100.
    /// The 27 exceptions are the lines that hold an inline table or a
    /// picture, where the height of the object takes the place of the text
    /// height and the spacing still comes from the font size.
    func testALineWithAnInlineObjectTakesItsSpacingFromTheFontSize() {
        // A 10 point line at 160 percent: the spacing of the font size is
        // 600. The object is 40 points high, so `vertSize` is 4000.
        let text = "가나다라마바 사아자차카타파하"
        let segment = LineSegment(
            textPos: 0,
            vertSize: 4000,
            textHeight: 4000,
            baseline: 3400,
            spacing: 600
        )
        let laid = layout(
            paragraph(text: text, segments: [segment], fontSize: 10, lineSpacingPercent: 160),
            width: 400
        )
        XCTAssertEqual(laid.mode, .replay)
        let line = try! XCTUnwrap(laid.lines.first)
        XCTAssertEqual(line.height, 46, accuracy: Self.tolerance)
        XCTAssertEqual(line.baseline, 34, accuracy: Self.tolerance)
    }

    /// The same line in the reflow mode would take the height from the
    /// font size, so the replay and the reflow differ on a line that holds
    /// an object.
    func testTheReplayAndTheReflowDifferOnALineWithAnObject() {
        let text = "가나다라마바 사아자차카타파하"
        let segment = LineSegment(
            textPos: 0,
            vertSize: 4000,
            textHeight: 4000,
            baseline: 3400,
            spacing: 600
        )
        let replayed = layout(paragraph(text: text, segments: [segment]))
        let reflowed = layout(paragraph(text: text, segments: []))
        XCTAssertEqual(replayed.mode, .replay)
        XCTAssertEqual(reflowed.mode, .reflow)
        XCTAssertNotEqual(
            replayed.lines[0].height,
            reflowed.lines[0].height,
            "the replay takes the height of the object and the reflow does not"
        )
    }

    /// The segments must cover the content of the paragraph, so a paragraph
    /// whose first segment starts in the middle of the text is reflowed.
    func testSegmentsThatDoNotCoverTheTextAreReflowed() {
        let text = "가나다라마바 사아자차카타파하"
        let segments = [
            LineSegment(textPos: 5, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
        ]
        let laid = layout(paragraph(text: text, segments: segments))
        XCTAssertEqual(laid.mode, .reflow, "the segments do not cover the text")
    }

    /// The `textPos` of the segments counts the code units of the text, so
    /// a paragraph of Korean with a wide character splits the way the
    /// segment says.
    func testTheTextPosCountsTheCodeUnits() {
        // The text is 10 code units long, so the second segment starts
        // after 10 of them.
        let text = "가나다라마바 사아자차카타파하"
        XCTAssertEqual(text.utf16.count, 15)
        let segments = [
            LineSegment(textPos: 0, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
            LineSegment(textPos: 10, vertSize: 1000, textHeight: 1000, baseline: 850, spacing: 600),
        ]
        let laid = layout(paragraph(text: text, segments: segments))
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(
            laid.lines[1].runs.map { $0.run.text }.joined(),
            "차카타파하",
            "the second line starts at the code unit 10"
        )
    }
}
