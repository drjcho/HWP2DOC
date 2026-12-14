// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The invariants of the reflow mode. Section 9.
///
/// The invariants hold for every text and every width:
////
/// - the text of the lines is the text of the paragraph: no character is
///   lost and none is added by the breaking;
/// - no line is wider than the line it is on;
/// - the lines of a paragraph stack on one another.
final class ReflowInvariantTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The texts the invariants are checked on.
    ///
    /// The texts cover Hangul without a space, Hangul with spaces, latin
    /// only, a mix of the two, and Korean text with the punctuation of the
    /// Korean typography.
    static let texts = [
        "가나다라마바사아자차카타파하",
        "가나다 라마바 사아자차 카타파하",
        "English text only",
        "한글English한글mixed",
        "가나다, 라마바. 사아자차! 카타파하?",
    ]

    /// The widths the invariants are checked on.
    static let widths = [20.0, 50.0, 120.0, 300.0]

    /// A paragraph with one run of text.
    private func paragraph(_ text: String, size: Double = 10) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(size * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// The text of the lines of a laid out paragraph.
    private func text(of laid: LaidOutParagraph) -> String {
        laid.lines
            .flatMap { $0.runs }
            .map { $0.run.text }
            .joined()
    }

    /// The text of the lines is the text of the paragraph.
    func testNoCharacterIsLostByTheBreaking() {
        for text in Self.texts {
            for width in Self.widths {
                let laid = ParagraphLayout(shaper: CoreTextShaper())
                    .layout(paragraph: paragraph(text), width: width)
                XCTAssertEqual(
                    self.text(of: laid),
                    text,
                    "the text of the lines is not the text of the paragraph at width \(width)"
                )
            }
        }
    }

    /// No line is wider than the line it is on.
    func testNoLineIsWiderThanTheWidth() {
        for text in Self.texts {
            for width in Self.widths {
                let laid = ParagraphLayout(shaper: CoreTextShaper())
                    .layout(paragraph: paragraph(text), width: width)
                for line in laid.lines {
                    XCTAssertLessThanOrEqual(
                        line.width,
                        width + 0.5,
                        "a line of \(line.width) is wider than the width \(width)"
                    )
                }
            }
        }
    }

    /// The lines of a paragraph stack on one another: the top of a line is
    /// the height of the line before it.
    func testTheLinesStackOnOneAnother() {
        for text in Self.texts {
            for width in Self.widths {
                let laid = ParagraphLayout(shaper: CoreTextShaper())
                    .layout(paragraph: paragraph(text), width: width)
                var y = 0.0
                for line in laid.lines {
                    XCTAssertEqual(line.origin.y, y, accuracy: 0.001)
                    y += line.height
                }
            }
        }
    }

    /// An empty paragraph gives no lines and no height.
    func testAnEmptyParagraphGivesNoLines() {
        let laid = ParagraphLayout(shaper: CoreTextShaper())
            .layout(paragraph: paragraph(""), width: 300)
        XCTAssertEqual(laid.lines.count, 0)
        XCTAssertEqual(laid.height, 0)
    }

    /// A width of zero does not hang and does not divide by zero.
    func testAWidthOfZeroGivesALine() {
        let laid = ParagraphLayout(shaper: CoreTextShaper())
            .layout(paragraph: paragraph("가나다라마바사아자차카타파하"), width: 0)
        XCTAssertGreaterThanOrEqual(laid.lines.count, 1)
        for line in laid.lines {
            XCTAssertTrue(line.width.isFinite)
        }
    }

    /// A font the Mac does not have does not stop the layout: the text
    /// still has a width and the lines still stack.
    func testAFontTheMacDoesNotHaveStillLaysOut() {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: "No Such Font On This Mac 12345"]
        var run = Run(text: "가나다라마", charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(paragraph: paragraph, width: 300)
        XCTAssertGreaterThanOrEqual(laid.lines.count, 1)
        XCTAssertGreaterThan(laid.lines[0].width, 0)
    }

    /// A font size of zero gives a line of no height and no division by
    /// zero.
    func testAFontSizeOfZeroGivesALineOfNoHeight() {
        let laid = ParagraphLayout(shaper: CoreTextShaper())
            .layout(paragraph: paragraph("가나다", size: 0), width: 300)
        XCTAssertGreaterThanOrEqual(laid.lines.count, 1)
        XCTAssertEqual(laid.lines[0].height, 0)
        XCTAssertTrue(laid.lines[0].baseline.isFinite)
    }

    /// A long paragraph lays out in a moment.
    func testALongParagraphLaysOutQuickly() {
        let text = String(repeating: "가", count: 2000)
        let start = Date()
        let laid = ParagraphLayout(shaper: CoreTextShaper())
            .layout(paragraph: paragraph(text), width: 200)
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertGreaterThan(laid.lines.count, 1)
        XCTAssertLessThan(elapsed, 30, "the layout of 2000 characters took \(elapsed) seconds")
    }
}
