// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The line spacing rule that adds to the pitch of the font. Section 7.
///
/// The rule `BETWEEN_FONT_LINES_WITH_EXTRA` gives the pitch of the font
/// lines plus the value of the paragraph. The PDF engine gives that pitch in
/// points, and the DOCX writer must give the same pitch in twips, or one
/// document has two line pitches.
final class DocxLineSpacingWithExtraTests: XCTestCase {
    /// A paragraph with the rule and the value, on a run of the height.
    private func document(
        rule: LineSpacingType,
        value: Int,
        height: Int
    ) -> Document {
        let character = CharProps(id: 1, height: height)
        let props = ParaProps(
            id: 0,
            lineSpacingType: rule,
            lineSpacingValue: value
        )
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: props),
            inlines: [.text(Run(text: "line", charProps: character))]
        )
        return Document(
            charProps: [1: character],
            paraProps: [0: props],
            sections: [Section(blocks: [.paragraph(paragraph)])]
        )
    }

    /// The XML of a part of the package of a document.
    private func xml(_ document: Document, part: String) throws -> String {
        let package = DocxWriter(document: document).write()
        let data: Data = try XCTUnwrap(package.part(named: part)?.data)
        return String(decoding: data, as: UTF8.self)
    }

    /// The rule adds the value to the pitch of the font lines, and the pitch
    /// of a ten point run plus five points is fifteen points, which is three
    /// hundred twips.
    func testTheRuleAddsTheValueToThePitchOfTheFont() throws {
        let document = self.document(
            rule: .betweenFontLinesWithExtra,
            value: 500,
            height: 1000
        )
        let body = try xml(document, part: DocxPartNames.document)
        XCTAssertTrue(
            body.contains("<w:spacing w:line=\"300\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>"),
            "the pitch of the run plus the value is three hundred twips: \(body)"
        )
    }

    /// The same pitch goes into the styles part, because the styles part
    /// writes the paragraph properties of a style with the same code.
    func testTheStylePartCarriesTheSamePitch() throws {
        let character = CharProps(id: 1, height: 1000)
        let props = ParaProps(
            id: 0,
            lineSpacingType: .betweenFontLinesWithExtra,
            lineSpacingValue: 500
        )
        let document = Document(
            charProps: [1: character],
            paraProps: [0: props],
            styles: [1: Style(id: 1, name: "Body", kind: "PARAGRAPH", charPropsID: 1, paraPropsID: 0)]
        )
        let styles = try xml(document, part: DocxPartNames.styles)
        XCTAssertTrue(
            styles.contains("<w:spacing w:line=\"300\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>"),
            "the pitch of the run plus the value is three hundred twips: \(styles)"
        )
    }

    /// A value of zero is the pitch of the font lines and nothing more.
    func testAValueOfZeroIsThePitchOfTheFont() throws {
        let document = self.document(
            rule: .betweenFontLinesWithExtra,
            value: 0,
            height: 1000
        )
        let body = try xml(document, part: DocxPartNames.document)
        XCTAssertTrue(
            body.contains("<w:spacing w:line=\"200\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>"),
            "the pitch of the run alone is two hundred twips, not twenty thousand: \(body)"
        )
    }

    /// The other four rules keep the twips they wrote before the fix.
    func testTheOtherRulesKeepTheirTwips() throws {
        let cases: [(LineSpacingType, Int, Int, String)] = [
            (.percent, 100, 1000, "<w:spacing w:line=\"200\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>"),
            (.fixed, 500, 1000, "<w:spacing w:line=\"100\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>"),
            (.betweenFontLines, 500, 1000, "<w:spacing w:line=\"100\" w:lineRule=\"atLeast\" w:before=\"0\" w:after=\"0\"/>"),
            (.betweenFontLinesAtLeast, 500, 1000, "<w:spacing w:line=\"100\" w:lineRule=\"atLeast\" w:before=\"0\" w:after=\"0\"/>"),
        ]
        for (rule, value, height, expected) in cases {
            let document = self.document(rule: rule, value: value, height: height)
            let body = try xml(document, part: DocxPartNames.document)
            XCTAssertTrue(
                body.contains(expected),
                "\(rule.rawValue) writes \(expected): \(body)"
            )
        }
    }
}
