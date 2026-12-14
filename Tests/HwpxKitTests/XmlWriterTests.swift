// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The XML writer of the DOCX writer. Section 7.
final class XmlWriterTests: XCTestCase {
    func testEscapesTheFiveCharacters() {
        XCTAssertEqual(XmlWriter.escapeText("a & b < c > d"), "a &amp; b &lt; c &gt; d")
        XCTAssertEqual(XmlWriter.escapeAttribute("a \" b ' c"), "a &quot; b &apos; c")
    }

    func testStripsCharactersNotLegalInXML() {
        // A control character below space is not legal in XML 1.0.
        let text = "a\u{0}b\u{8}c"
        XCTAssertEqual(XmlWriter.escapeText(text), "abc")
    }

    func testKeepsThePrivateUseCodePoints() {
        // The private use area is legal in XML 1.0, so the bullet code point
        // survives the escape.
        let text = "\u{F0A7}"
        XCTAssertEqual(XmlWriter.escapeText(text), "\u{F0A7}")
    }

    func testTextElementKeepsLeadingAndTrailingSpaces() {
        var writer = XmlWriter()
        writer.textElement(" hello ")
        XCTAssertEqual(writer.text, "<w:t xml:space=\"preserve\"> hello </w:t>")

        var plain = XmlWriter()
        plain.textElement("hello")
        XCTAssertEqual(plain.text, "<w:t>hello</w:t>")
    }

    func testAnElementWithoutChildrenIsEmpty() {
        var writer = XmlWriter()
        writer.begin("w:pPr")
        writer.end()
        XCTAssertEqual(writer.text, "<w:pPr/>")
    }

    func testAnElementWithChildrenKeepsThem() {
        var writer = XmlWriter()
        writer.begin("w:pPr")
        writer.begin("w:jc", [("w:val", "both")])
        writer.end()
        writer.end()
        XCTAssertEqual(writer.text, "<w:pPr><w:jc w:val=\"both\"/></w:pPr>")
    }

    func testWrapRootWritesTheDeclarationAndNamespaces() {
        var writer = XmlWriter()
        writer.element("w:body", "")
        writer.wrapRoot("w:document", [("w", "http://example.invalid/word")])
        XCTAssertEqual(
            writer.text,
            "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
                + "<w:document xmlns:w=\"http://example.invalid/word\">"
                + "<w:body/></w:document>"
        )
    }

    /// The schema order must be the order of the table, with the children
    /// that are not in the table written last.
    func testPropertiesChildrenAreWrittenInSchemaOrder() {
        var properties = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
        properties.add("w:jc", "<w:jc w:val=\"both\"/>")
        properties.add("w:pStyle", "<w:pStyle w:val=\"s1\"/>")
        properties.add("w:spacing", "<w:spacing w:before=\"0\"/>")
        properties.add("w:unknown", "<w:unknown/>")
        XCTAssertEqual(
            properties.xml,
            "<w:pPr>"
                + "<w:pStyle w:val=\"s1\"/>"
                + "<w:spacing w:before=\"0\"/>"
                + "<w:jc w:val=\"both\"/>"
                + "<w:unknown/>"
                + "</w:pPr>"
        )
    }

    /// Every schema table must name its children in the order of the
    /// WordprocessingML schema, with no repeats.
    func testSchemaTablesHaveNoRepeats() {
        let tables: [(String, [String])] = [
            ("paragraphProperties", DocxSchema.paragraphProperties),
            ("runProperties", DocxSchema.runProperties),
            ("tableProperties", DocxSchema.tableProperties),
            ("cellProperties", DocxSchema.cellProperties),
            ("sectionProperties", DocxSchema.sectionProperties),
            ("rowProperties", DocxSchema.rowProperties),
            ("cellBorders", DocxSchema.cellBorders),
            ("tableBorders", DocxSchema.tableBorders),
            ("settings", DocxSchema.settings),
            ("compatibility", DocxSchema.compatibility),
            ("styles", DocxSchema.styles),
            ("style", DocxSchema.style),
            ("listLevel", DocxSchema.listLevel),
        ]
        for (name, table) in tables {
            XCTAssertEqual(Set(table).count, table.count, "\(name) names a child twice")
        }
    }

    /// The section 7 conversions, checked against the table of the specification.
    func testUnitConversions() {
        XCTAssertEqual(DocxUnits.twips(fromHwp: 1000), 200, "hwp / 5")
        XCTAssertEqual(DocxUnits.emu(fromHwp: 1000), 127000, "hwp * 127")
        XCTAssertEqual(DocxUnits.halfPoints(fromHeight: 1000), 20, "height / 50")
        XCTAssertEqual(DocxUnits.widthPercent(fromRatio: 0), 1, "clamped to 1")
        XCTAssertEqual(DocxUnits.widthPercent(fromRatio: 100), 100)
        XCTAssertEqual(DocxUnits.widthPercent(fromRatio: 900), 600, "clamped to 600")
        XCTAssertEqual(DocxUnits.letterSpacingTwips(height: 1000, percent: 50), 100, "height * pct / 500")
        XCTAssertEqual(DocxUnits.borderEighthPoints(millimeters: 0.5), 11, "mm * 2.83465 * 8")
        XCTAssertEqual(DocxUnits.borderEighthPoints(millimeters: 0), 2, "the minimum is 2")
        XCTAssertEqual(DocxUnits.lineSpacingTwips(maxHeight: 1000, percent: 130), 260, "maxHeight * pct / 500")
    }
}
