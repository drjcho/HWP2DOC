// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The paragraph rules of section 9 that are not the geometry of the line.
///
/// The tests cover the tab stops, the hanging indent, the bullet in the
/// hanging area, and the border and the shading of the paragraph.
final class ParagraphRulesTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A paragraph with one run of text.
    private func paragraph(
        text: String,
        fontSize: Double = 10,
        alignment: TextAlignment = .left,
        indentLeft: Int = 0,
        indentRight: Int = 0,
        indentFirstLine: Int = 0,
        tabDefID: Int? = nil,
        heading: HeadingKind = .none,
        bulletID: Int? = nil
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.alignment = alignment
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        paraProps.indentLeft = indentLeft
        paraProps.indentRight = indentRight
        paraProps.indentFirstLine = indentFirstLine
        paraProps.tabDefID = tabDefID
        paraProps.heading = heading
        paraProps.bulletID = bulletID
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// A paragraph with a run of text and a tab between two parts.
    private func paragraphWithTab(
        before: String,
        after: String,
        fontSize: Double = 10,
        tabDefID: Int? = 1
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var first = Run(text: before, charProps: properties)
        first.fonts = properties.fonts
        var second = Run(text: after, charProps: properties)
        second.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        paraProps.tabDefID = tabDefID
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(first), .tab, .text(second)]
        )
    }

    /// A tab stop moves the text after it to the stop.
    func testATabMovesTheTextToTheNextStop() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let stops = [TabDef(id: 1, positions: [10000])]
        let laid = layout.layout(
            paragraph: paragraphWithTab(before: "가나", after: "다라"),
            width: 300,
            tabStops: stops
        )
        XCTAssertEqual(laid.lines.count, 1)
        let runs = laid.lines[0].runs
        // The text before the tab, the text after the tab. The text after
        // the tab starts at the stop, which is a hundred points.
        let after = runs.last
        XCTAssertEqual(after?.run.text, "다라")
        XCTAssertEqual(after?.origin.x ?? 0, 100.0, accuracy: Self.tolerance)
    }

    /// A tab with no stop of its own moves the text to the end of the line.
    func testATabWithoutAStopMovesTheTextToTheEndOfTheLine() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraphWithTab(before: "가나", after: "다라"),
            width: 300
        )
        XCTAssertEqual(laid.lines.count, 1)
        let after = laid.lines[0].runs.last
        XCTAssertEqual(after?.run.text, "다라")
        XCTAssertEqual(after?.origin.x ?? 0, 300.0, accuracy: Self.tolerance)
    }

    /// The stops of a tab definition are in points, sorted from the left.
    func testTheStopsOfATabDefinitionAreInPoints() {
        let stops = TabStops.stops(of: TabDef(id: 1, positions: [20000, 10000]))
        XCTAssertEqual(stops, [100.0, 200.0])
    }

    /// A tab moves to the first stop that is past it.
    func testATabMovesToTheFirstStopThatIsPastIt() {
        let stops = [100.0, 200.0]
        XCTAssertEqual(
            TabStops.destination(stops: stops, position: 50.0, lineWidth: 300),
            100.0
        )
        XCTAssertEqual(
            TabStops.destination(stops: stops, position: 150.0, lineWidth: 300),
            200.0
        )
    }

    /// A hanging indent of HWP (a negative first line indent) keeps the
    /// first line at the left indent and moves the other lines right by the
    /// amount it hangs.
    func testAHangingIndentMovesTheOtherLines() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraph(
                text: "가나다라마바사아자차카타파하",
                fontSize: 10,
                indentLeft: 1000,
                indentFirstLine: -2000
            ),
            width: 60
        )
        XCTAssertGreaterThan(laid.lines.count, 1)
        // The first line starts at the left indent of ten points, and the
        // other lines start twenty points further right, at thirty points,
        // as the Hancom editor draws them.
        XCTAssertEqual(laid.lines[0].origin.x, 10.0, accuracy: Self.tolerance)
        XCTAssertEqual(laid.lines[1].origin.x, 30.0, accuracy: Self.tolerance)
    }

    /// The bullet of a paragraph starts the first line, at the left indent.
    func testTheBulletSitsInTheHangingArea() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let bullets = [BulletDefinition(id: 7, text: "•", fontName: Self.face)]
        let laid = layout.layout(
            paragraph: paragraph(
                text: "가나다",
                fontSize: 10,
                indentLeft: 1000,
                indentFirstLine: -2000,
                heading: .bullet,
                bulletID: 7
            ),
            width: 300,
            bullets: bullets
        )
        XCTAssertEqual(laid.lines.count, 1)
        let runs = laid.lines[0].runs
        // The bullet is the first run of the line, at the left indent.
        XCTAssertEqual(runs.first?.run.text, "•")
        XCTAssertEqual(runs.first?.origin.x ?? 0, 10.0, accuracy: Self.tolerance)
        // The text of the paragraph starts after the bullet.
        let text = runs.first(where: { $0.run.text == "가" })
        XCTAssertNotNil(text)
        XCTAssertGreaterThan(text?.origin.x ?? 0, 10.0)
        XCTAssertEqual(runs.map { $0.run.text }.joined(), "•가나다")
    }

    /// A paragraph without a bullet has no bullet in its hanging area.
    func testAParagraphWithoutABulletHasNone() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let bullets = [BulletDefinition(id: 7, text: "•", fontName: Self.face)]
        let laid = layout.layout(
            paragraph: paragraph(text: "가나다", fontSize: 10),
            width: 300,
            bullets: bullets
        )
        XCTAssertEqual(laid.lines.count, 1)
        // The runs of a line are cut at the break positions of the
        // paragraph, so the text of the paragraph is spread over them.
        XCTAssertFalse(laid.lines[0].runs.isEmpty)
        let text = laid.lines[0].runs.map { $0.run.text }.joined()
        XCTAssertEqual(text, "가나다")
    }

    /// A bullet with a code point and no text uses the code point.
    func testABulletWithACodePointUsesIt() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        // The private use code point of the bullet character.
        let bullets = [BulletDefinition(id: 7, codePoint: 0xE000, fontName: Self.face)]
        let laid = layout.layout(
            paragraph: paragraph(
                text: "가나다",
                fontSize: 10,
                heading: .bullet,
                bulletID: 7
            ),
            width: 300,
            bullets: bullets
        )
        XCTAssertEqual(laid.lines.count, 1)
        XCTAssertEqual(laid.lines[0].runs.first?.run.text, "\u{E000}")
    }

    /// The shading of a paragraph is the fill of its border fill.
    func testTheShadingIsTheFillOfTheBorderFill() {
        let fill = BorderFill(id: 1, fillColor: 0xFFEE00)
        XCTAssertEqual(ParagraphDecoration.shading(of: fill), 0xFFEE00)
        XCTAssertNil(ParagraphDecoration.shading(of: nil))
        XCTAssertNil(ParagraphDecoration.shading(of: BorderFill(id: 2)))
    }

    /// The border of a paragraph is drawn around the text of the paragraph,
    /// between the indents.
    func testTheBorderIsAroundTheTextOfTheParagraph() {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let laid = layout.layout(
            paragraph: paragraph(text: "가나다", fontSize: 10, indentLeft: 1000, indentRight: 500),
            width: 300
        )
        let rect = ParagraphDecoration.borderRect(of: laid, width: 300, originY: 0)
        XCTAssertEqual(rect.x, 10.0, accuracy: Self.tolerance)
        XCTAssertEqual(rect.width, 285.0, accuracy: Self.tolerance)
        XCTAssertEqual(rect.height, laid.height, accuracy: Self.tolerance)
    }
}
