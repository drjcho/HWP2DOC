// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The shapes of a paragraph that the replay mode must hold. Section 9.
///
/// Every test states a rule of the specification and checks the replay
/// against it. The tests came out of an adversarial pass over the replay
/// mode.
final class ReplayShapeTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A run of text.
    private func run(_ text: String, size: Double = 10) -> Run {
        var properties = CharProps(id: 0)
        properties.height = Int(size * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        return run
    }

    /// A paragraph with the given runs and segments.
    private func paragraph(
        _ runs: [Run],
        segments: [LineSegment],
        alignment: TextAlignment = .left
    ) -> Paragraph {
        var paraProps = ParaProps(id: 0)
        paraProps.alignment = alignment
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 160
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: runs.map { Inline.text($0) },
            lineSegments: segments
        )
    }

    /// A segment of a line.
    private func segment(_ textPos: Int, vertSize: Int = 1000) -> LineSegment {
        LineSegment(
            textPos: textPos,
            vertSize: vertSize,
            textHeight: vertSize,
            baseline: vertSize * 85 / 100,
            spacing: 600
        )
    }

    /// Lays a paragraph out.
    private func layout(_ paragraph: Paragraph, width: Double = 400) -> LaidOutParagraph {
        ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: paragraph, width: width)
    }

    /// The text of the lines of a paragraph.
    private func lines(of laid: LaidOutParagraph) -> [String] {
        laid.lines.map { $0.runs.map { $0.run.text }.joined() }
    }

    /// A paragraph whose runs mix the scripts keeps the offsets of the
    /// segments: the line breaks fall where the segments say.
    func testTheRunsThatMixScriptsKeepTheirOffsets() {
        let p = paragraph(
            [run("가나다 "), run("ABC 123"), run(" 마바")],
            segments: [segment(0), segment(4), segment(11)]
        )
        let laid = layout(p)
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(lines(of: laid), ["가나다 ", "ABC 123", " 마바"])
    }

    /// A paragraph with a tab keeps its text whole, and the tab stays in
    /// the order of the text.
    func testAParagraphWithATabKeepsItsTextWhole() {
        let p = Paragraph(
            properties: paragraph([run("x")], segments: []).properties,
            inlines: [.text(run("둘째 문단에 ")), .tab, .text(run("탭이 있습니다."))],
            lineSegments: [segment(0), segment(9)]
        )
        let laid = layout(p)
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(lines(of: laid).joined(), "둘째 문단에 탭이 있습니다.", "no text is lost")
    }

    /// A paragraph with a line break keeps its text whole.
    func testAParagraphWithALineBreakKeepsItsTextWhole() {
        let p = Paragraph(
            properties: paragraph([run("x")], segments: []).properties,
            inlines: [.text(run("줄바꿈")), .lineBreak, .text(run("이 있는 문단."))],
            lineSegments: [segment(0), segment(4)]
        )
        let laid = layout(p)
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(lines(of: laid), ["줄바꿈", "이 있는 문단."])
    }

    /// A segment that starts past the end of the text is stale, so the
    /// paragraph is reflowed.
    func testASegmentPastTheEndOfTheTextIsReflowed() {
        let p = paragraph([run("가나다")], segments: [segment(0), segment(99)])
        XCTAssertEqual(layout(p).mode, .reflow)
    }

    /// An empty paragraph with a segment is reflowed.
    func testAnEmptyParagraphWithASegmentIsReflowed() {
        let p = paragraph([run("")], segments: [segment(0)])
        XCTAssertEqual(layout(p).mode, .reflow)
    }

    /// The only line of a justified paragraph is the last one, so it keeps
    /// its natural width.
    func testTheOnlyLineOfAJustifiedParagraphKeepsItsNaturalWidth() {
        let p = paragraph(
            [run("가나다라마바 사아자차카타파하")],
            segments: [segment(0)],
            alignment: .justify
        )
        let laid = layout(p, width: 400)
        XCTAssertEqual(laid.mode, .replay)
        XCTAssertEqual(laid.fit, .natural)
    }

    /// A replayed line is never wider than the width it may take.
    func testAReplayedLineIsNeverWiderThanTheWidth() {
        for width in stride(from: 40.0, through: 400.0, by: 5.0) {
            let p = paragraph(
                [run("가나다라마바 사아자차카타파하")],
                segments: [segment(0)]
            )
            let laid = layout(p, width: width)
            guard laid.mode == .replay, let line = laid.lines.first else { continue }
            XCTAssertLessThanOrEqual(
                line.width,
                width + Self.tolerance,
                "the line fits the width at \(width)"
            )
        }
    }
}
