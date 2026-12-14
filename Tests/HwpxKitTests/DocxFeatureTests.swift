// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The line spacing of a paragraph. Section 7.
final class DocxLineSpacingTests: XCTestCase {
    /// The spacing of a paragraph is a percent of the tallest character of
    /// that paragraph, not of the whole document.
    func testTheSpacingUsesTheTallestCharacterOfTheParagraph() throws {
        let small = CharProps(id: 1, height: 1000)
        let large = CharProps(id: 2, height: 2000)
        let props = ParaProps(id: 0, lineSpacingType: .percent, lineSpacingValue: 100)
        // The paragraph holds a small character, so its spacing is the
        // height of that character times the percent, divided by 500.
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: props),
            inlines: [.text(Run(text: "small", charProps: small))]
        )
        let document = Document(
            charProps: [1: small, 2: large],
            paraProps: [0: props],
            sections: [Section(blocks: [.paragraph(paragraph)])]
        )
        let package = DocxWriter(document: document).write()
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        // 1000 * 100 / 500 = 200 twips. With the height of the whole
        // document it would be 400.
        XCTAssertTrue(xml.contains("w:line=\"200\""), "the spacing is of the paragraph")
        XCTAssertFalse(xml.contains("w:line=\"400\""), "the spacing is not of the document")
    }
}

/// The features of the model the DOCX writer carries over. Section 7.
final class DocxFeatureTests: XCTestCase {
    /// The XML of the document of a model.
    func documentXML(_ document: Document) throws -> String {
        let package = DocxWriter(document: document).write()
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        return String(decoding: body, as: UTF8.self)
    }

    /// The space above and below the paragraph must be written.
    func testTheSpaceAroundTheParagraphIsWritten() throws {
        let props = ParaProps(id: 0, spaceBefore: 100, spaceAfter: 200)
        let document = Document(
            paraProps: [0: props],
            sections: [Section(blocks: [.paragraph(Paragraph(properties: ParagraphProperties(paraProps: props), inlines: [.text(Run(text: "a"))]))])]
        )
        let xml = try documentXML(document)
        // The length of the format is in 1/100 mm and the length of
        // WordprocessingML is in twips, so the value is the length divided
        // by 5, the rule of section 7.
        XCTAssertTrue(xml.contains("w:before=\"20\""), "the space above")
        XCTAssertTrue(xml.contains("w:after=\"40\""), "the space below")
    }

    /// The spacing of a paragraph is one element.
    func testTheSpacingIsOneElement() throws {
        let props = ParaProps(id: 0, spaceBefore: 100, lineSpacingType: .percent, lineSpacingValue: 100)
        let document = Document(
            paraProps: [0: props],
            sections: [Section(blocks: [.paragraph(Paragraph(properties: ParagraphProperties(paraProps: props), inlines: [.text(Run(text: "a"))]))])]
        )
        let xml = try documentXML(document)
        XCTAssertEqual(xml.components(separatedBy: "<w:spacing").count - 1, 1, "one spacing element")
    }

    /// The tab stops of the paragraph must be written.
    func testTheTabStopsAreWritten() throws {
        let props = ParaProps(id: 0, tabDefID: 1)
        let document = Document(
            paraProps: [0: props],
            tabDefs: [1: TabDef(id: 1, positions: [7200, 14400])],
            sections: [Section(blocks: [.paragraph(Paragraph(properties: ParagraphProperties(paraProps: props), inlines: [.text(Run(text: "a"))]))])]
        )
        let xml = try documentXML(document)
        XCTAssertTrue(xml.contains("<w:tabs>"), "the tab stops are there")
        XCTAssertTrue(xml.contains("w:pos=\"1440\""), "the first tab stop")
        XCTAssertTrue(xml.contains("w:pos=\"2880\""), "the second tab stop")
    }

    /// The columns of the section must be written.
    func testTheColumnsOfTheSectionAreWritten() throws {
        let section = Section(columns: ColumnSetup(count: 3, gap: .hwp(1000), isEqualWidth: true))
        let document = Document(sections: [section])
        let xml = try documentXML(document)
        XCTAssertTrue(xml.contains("<w:cols w:num=\"3\""), "the number of columns")
        XCTAssertTrue(xml.contains("w:space=\"200\""), "the gap between the columns")
    }

    /// The start page of the section must be written.
    func testTheStartPageOfTheSectionIsWritten() throws {
        let section = Section(startPageNumber: 5)
        let document = Document(sections: [section])
        let xml = try documentXML(document)
        XCTAssertTrue(xml.contains("<w:pgNumType w:start=\"5\"/>"), "the start page")
    }

    /// The header row of a table that repeats its header must be marked.
    func testTheHeaderRowOfATableIsMarked() throws {
        let header = TableCell(row: 0, column: 0, isHeader: true, paragraphs: [
            Paragraph(inlines: [.text(Run(text: "head"))])
        ])
        let body = TableCell(row: 1, column: 0, paragraphs: [
            Paragraph(inlines: [.text(Run(text: "body"))])
        ])
        let table = Table(
            rowCount: 2,
            columnCount: 1,
            width: .hwp(10000),
            repeatHeader: true,
            cells: [header, body]
        )
        let document = Document(sections: [Section(blocks: [.paragraph(Paragraph(inlines: [.table(table)]))])])
        let xml = try documentXML(document)
        XCTAssertTrue(xml.contains("<w:tblHeader/>"), "the header row repeats")
        XCTAssertEqual(xml.components(separatedBy: "<w:tblHeader/>").count - 1, 1, "only the header row repeats")
    }

    /// The value of the hangul script wins when the scripts differ.
    ///
    /// Section 7: the character width and the letter spacing are per
    /// script, and Word has one value for each. The hangul value is the one
    /// of a Korean document, so it is the one that is written.
    func testTheHangulValueWinsWhenTheScriptsDiffer() throws {
        let props = CharProps(
            id: 1,
            height: 1000,
            ratios: [.hangul: 110, .latin: 105],
            spacings: [.hangul: 5, .latin: 4]
        )
        let document = Document(
            charProps: [1: props],
            sections: [Section(blocks: [
                .paragraph(Paragraph(inlines: [.text(Run(text: "a", charProps: props))]))
            ])]
        )
        let xml = try documentXML(document)
        // The width of the hangul script is 110, the latin one is 105.
        XCTAssertTrue(xml.contains("<w:w w:val=\"110\"/>"), "the width of the hangul script")
        XCTAssertFalse(xml.contains("<w:w w:val=\"105\"/>"), "not the width of the latin script")
    }

    /// The scripts that differ leave a warning entry.
    ///
    /// The conversion keeps the content, so it is a warning and not a loss.
    func testTheScriptsThatDifferLeaveAWarning() throws {
        let props = CharProps(id: 1, height: 1000, ratios: [.hangul: 110, .latin: 105])
        let document = Document(
            charProps: [1: props],
            sections: [Section(blocks: [
                .paragraph(Paragraph(inlines: [.text(Run(text: "a", charProps: props))]))
            ])]
        )
        let result = DocxWriter(document: document).writeWithCounts()
        XCTAssertFalse(result.warnings.isEmpty, "the warning of the scripts is recorded")
        XCTAssertTrue(
            result.warnings.contains { $0.contains("character width") },
            "the warning names the character width: \(result.warnings)"
        )
        XCTAssertTrue(result.losses.isEmpty, "a warning is not a loss")
    }

    /// The scripts that agree leave no warning.
    func testTheScriptsThatAgreeLeaveNoWarning() throws {
        let props = CharProps(id: 1, height: 1000, ratios: [.hangul: 110, .latin: 110])
        let document = Document(
            charProps: [1: props],
            sections: [Section(blocks: [
                .paragraph(Paragraph(inlines: [.text(Run(text: "a", charProps: props))]))
            ])]
        )
        let result = DocxWriter(document: document).writeWithCounts()
        XCTAssertTrue(result.warnings.isEmpty, "no warning: \(result.warnings)")
    }

    /// A picture that floats on the page is written inline, and a warning
    /// says so.
    ///
    /// Section 7: a floating picture is written inline at its anchor
    /// paragraph, with a warning entry. The picture keeps its place in the
    /// text, so nothing is lost.
    func testAFloatingPictureIsWrittenInlineWithAWarning() throws {
        let picture = Picture(
            binaryID: "image1",
            width: .hwp(5102),
            height: .hwp(5102),
            frame: Frame(x: .hwp(1000), y: .hwp(1000), width: .hwp(5102), height: .hwp(5102))
        )
        let document = Document(
            sections: [Section(blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))])],
            binaries: ["image1": BinaryItem(id: "image1", path: "BinData/image1.bin", mediaType: "image/png", data: DocxPictureTests.png())]
        )
        let result = DocxWriter(document: document).writeWithCounts()
        XCTAssertTrue(
            result.warnings.contains { $0.contains("floats on the page") },
            "the float of the picture is a warning: \(result.warnings)"
        )
        XCTAssertTrue(result.losses.isEmpty, "the float is not a loss: \(result.losses)")
    }

    /// A table that floats on the page is written inline, and a warning
    /// says so.
    func testAFloatingTableIsWrittenInlineWithAWarning() throws {
        let cell = TableCell(row: 0, column: 0, paragraphs: [
            Paragraph(inlines: [.text(Run(text: "a"))])
        ])
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            anchor: Anchor(isInline: false),
            cells: [cell]
        )
        let document = Document(
            sections: [Section(blocks: [.paragraph(Paragraph(inlines: [.table(table)]))])]
        )
        let result = DocxWriter(document: document).writeWithCounts()
        XCTAssertTrue(
            result.warnings.contains { $0.contains("floats on the page") },
            "the float of the table is a warning: \(result.warnings)"
        )
        XCTAssertTrue(result.losses.isEmpty, "the float is not a loss: \(result.losses)")
    }
}
