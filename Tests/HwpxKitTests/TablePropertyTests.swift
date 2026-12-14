// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The table properties of section 7. The reader has to read them, and the
/// writer has to use them.
final class TablePropertyTests: XCTestCase {
    /// The table of the fixture with the given name.
    func table(_ name: String) throws -> Table {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: name),
            report: &report
        )
        var found: Table?
        for section in document.sections {
            for block in section.blocks {
                guard case .paragraph(let paragraph) = block else { continue }
                for inline in paragraph.inlines {
                    guard case .table(let table) = inline else { continue }
                    if found == nil { found = table }
                }
            }
        }
        return try XCTUnwrap(found, "the fixture must hold a table")
    }


    /// The XML of the body of the DOCX the writer produces for a fixture.
    func bodyXML(_ name: String) throws -> String {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: name),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        return String(decoding: body, as: UTF8.self)
    }

    // MARK: - The reader reads the four properties

    /// The header of a table is read from the file.
    func testTheHeaderOfTheTableIsRead() throws {
        let table = try table("table-properties.xml")
        XCTAssertTrue(table.repeatHeader, "the table repeats its header")
        XCTAssertTrue(table.cells.contains { $0.isHeader }, "the cells of the first row are header cells")
        XCTAssertTrue(
            table.cells.contains { !$0.isHeader },
            "a cell of a later row is not a header cell"
        )
    }

    /// The break mode of a table is read from the file.
    func testTheBreakModeOfTheTableIsRead() throws {
        let table = try table("table-properties.xml")
        XCTAssertEqual(table.pageBreak, .cell, "the table breaks inside a cell")
    }

    /// A file that names no break mode breaks between its rows, the mode
    /// that needs no rule in Word.
    func testATableWithoutABreakModeBreaksBetweenItsRows() throws {
        let table = try table("table-merged.xml")
        XCTAssertEqual(table.pageBreak, .table)
    }

    /// The margin of a table and the margin of a cell are read from the
    /// file.
    func testTheMarginsAreRead() throws {
        let table = try table("table-properties.xml")
        XCTAssertEqual(table.innerMargin.left, .hwp(1417), "the margin inside the cells")
        XCTAssertEqual(table.innerMargin.right, .hwp(1417))
        XCTAssertEqual(table.innerMargin.top, .hwp(567))
        XCTAssertEqual(table.innerMargin.bottom, .hwp(567))
        XCTAssertEqual(table.outerMargin.left, .hwp(850), "the margin outside the table")

        let withMargin = try XCTUnwrap(table.cells.first { $0.margin != nil })
        XCTAssertEqual(withMargin.margin?.left, .hwp(850), "the margin of the cell")
        XCTAssertEqual(withMargin.margin?.top, .hwp(283))
        XCTAssertNil(
            table.cells.first { $0.margin == nil }?.margin,
            "a cell without a margin of its own has none"
        )
    }

    /// The vertical alignment of a cell is read from the file.
    func testTheVerticalAlignmentIsRead() throws {
        let table = try table("table-properties.xml")
        let alignments = table.cells.map(\.verticalAlign)
        XCTAssertTrue(alignments.contains(.center), "a cell is centred")
        XCTAssertTrue(alignments.contains(.bottom), "a cell sits at the bottom")
        XCTAssertTrue(alignments.contains(.top), "a cell sits at the top")
    }

    /// The border fill of a table and of a cell is read from the file.
    func testTheBorderFillIsRead() throws {
        let table = try table("table-border.xml")
        XCTAssertEqual(table.borderFillID, 2, "the table names its border fill")
        XCTAssertEqual(table.cells.first?.borderFillID, 2, "the cell names its border fill")
    }

    /// A sublist of a cell that names no alignment leaves the alignment of
    /// the cell as it was.
    func testASublistWithoutAnAlignmentLeavesTheAlignment() throws {
        let table = try table("table-alignment.xml")
        XCTAssertEqual(table.cells.first?.verticalAlign, .center)
    }

    // MARK: - The writer uses the four properties

    /// The header of a table is written on the leading rows only.
    func testTheHeaderIsWrittenOnTheLeadingRowsOnly() throws {
        let xml = try bodyXML("table-properties.xml")
        XCTAssertTrue(xml.contains("<w:tblHeader/>"), "the first row repeats on every page")
        XCTAssertEqual(
            xml.components(separatedBy: "<w:tblHeader/>").count - 1,
            1,
            "only the leading row carries the header"
        )
    }

    /// A row further down the table does not carry the header, even when
    /// its cells say they are header cells.
    func testARowFurtherDownDoesNotCarryTheHeader() throws {
        let xml = try bodyXML("table-header-middle.xml")
        XCTAssertTrue(xml.contains("<w:tblHeader/>"), "the leading row repeats on every page")
        XCTAssertEqual(
            xml.components(separatedBy: "<w:tblHeader/>").count - 1,
            1,
            "the row in the middle does not carry the header"
        )
    }

    /// The margin of a cell is written.
    func testTheMarginOfTheCellIsWritten() throws {
        let xml = try bodyXML("table-properties.xml")
        XCTAssertTrue(xml.contains("<w:tcMar>"), "the cell has a margin of its own")
        XCTAssertTrue(xml.contains("<w:left w:w=\"170\" w:type=\"dxa\"/>"), "850 HWP units are 170 twips")
    }

    /// The vertical alignment of a cell is written.
    func testTheVerticalAlignmentIsWritten() throws {
        let xml = try bodyXML("table-properties.xml")
        XCTAssertTrue(xml.contains("<w:vAlign w:val=\"center\"/>"), "a cell is centred")
        XCTAssertTrue(xml.contains("<w:vAlign w:val=\"bottom\"/>"), "a cell sits at the bottom")
    }

    /// The break mode of a table decides the rules of the rows.
    func testTheBreakModeDecidesTheRulesOfTheRows() throws {
        let cell = try bodyXML("table-properties.xml")
        XCTAssertTrue(cell.contains("<w:cantSplit/>"), "the cell mode keeps a row whole")
        XCTAssertFalse(cell.contains("<w:keepNext/>"), "the cell mode keeps no paragraph")

        let table = try bodyXML("table-merged.xml")
        XCTAssertFalse(
            table.contains("<w:cantSplit/>"),
            "a table that breaks between its rows needs no rule"
        )
        XCTAssertFalse(table.contains("<w:keepNext/>"), "and keeps no paragraph")
    }

    /// A border side of kind NONE is written as `w:val="nil"`, so it turns
    /// off the border of a table style.
    func testANoneBorderSideIsWrittenAsNil() throws {
        let xml = try bodyXML("table-border.xml")
        XCTAssertTrue(xml.contains("w:val=\"nil\""), "a side without a line says nil")
        XCTAssertTrue(xml.contains("w:val=\"single\""), "the side with a line keeps it")
    }

    /// A border side of kind NONE is written as `w:val="nil"`, so it turns
    /// off the border of a table style.
    func testANoneBorderSideIsWrittenAsNilInOneElement() throws {
        let fill = BorderFill(
            id: 1,
            // Each side is named, as in a real file: the writer places a
            // border by its side, not by its place in the list.
            borders: [
                BorderStyle(side: .top, kind: .solid, width: 0.2, color: 0),
                BorderStyle(side: .left, kind: .none),
                BorderStyle(side: .bottom, kind: .none),
                BorderStyle(side: .right, kind: .none)
            ]
        )
        let xml = DocxTableWriter.borderElement(
            name: "w:tcBorders",
            order: DocxSchema.cellBorders,
            fill: fill
        )
        XCTAssertTrue(xml.contains("<w:top w:val=\"single\""), "the side with a line keeps it")
        XCTAssertTrue(xml.contains("w:val=\"nil\""), "a side without a line says nil")
        XCTAssertEqual(
            xml.components(separatedBy: "w:val=\"nil\"").count - 1,
            3,
            "the three sides without a line say nil"
        )
    }

    /// The caption above a table stays with the table.
    func testTheCaptionAboveTheTableStaysWithIt() throws {
        let xml = try bodyXML("caption.xml")
        let captionIndex = try XCTUnwrap(xml.range(of: "그림 1. 위쪽 캡션")).lowerBound
        let tableIndex = try XCTUnwrap(xml.range(of: "<w:tbl>")).lowerBound
        let keepNextIndex = try XCTUnwrap(xml.range(of: "<w:keepNext/>")).lowerBound
        XCTAssertLessThan(keepNextIndex, captionIndex, "the rule sits in the paragraph of the caption")
        XCTAssertLessThan(captionIndex, tableIndex, "the caption comes above the table")
    }

    /// The caption below a table stays with the table.
    ///
    /// Word keeps a caption under its object with the rule on the last row
    /// of the table, so the paragraphs of that row carry `w:keepNext`.
    func testTheCaptionBelowTheTableStaysWithIt() throws {
        let xml = try bodyXML("caption.xml")
        let lastRow = try XCTUnwrap(lastRow(of: xml), "the fixture must hold a table")
        XCTAssertTrue(
            lastRow.contains("<w:keepNext/>"),
            "the paragraphs of the last row keep the table with the caption below it"
        )
    }

    /// The caption above keeps its own paragraph, the caption below keeps the
    /// last row of the table.
    func testTheCaptionAboveKeepsItsOwnParagraph() throws {
        let xml = try bodyXML("caption.xml")
        let paragraph = try XCTUnwrap(paragraph(containing: "그림 1. 위쪽 캡션", in: xml))
        XCTAssertTrue(
            paragraph.contains("<w:keepNext/>"),
            "the caption above carries the rule in its own paragraph"
        )
    }

    /// The rule of the caption under a table sits on the last row of the
    /// table, and on no other row.
    ///
    /// The break mode and the caption are two rules. The break mode of the
    /// table gives the rule to every paragraph of the table or to none of
    /// them. The caption under a table gives the rule to the last row of the
    /// table, so the table stays with the caption that follows it.
    func testTheRuleOfTheCaptionSitsOnTheLastRowOnly() throws {
        let xml = try bodyXML("caption.xml")
        let table = try XCTUnwrap(tableRegion(of: xml), "the fixture must hold a table")
        XCTAssertFalse(
            table.contains("<w:cantSplit/>"),
            "the table breaks between its rows, so no row is kept whole"
        )
        let rows = table.components(separatedBy: "<w:tr>").dropFirst()
        XCTAssertEqual(rows.count, 1, "the fixture holds a table of one row")
        for (index, row) in rows.enumerated() {
            let keep = row.components(separatedBy: "<w:keepNext/>").count - 1
            XCTAssertEqual(keep, 1, "row \(index) carries the rule once")
        }
    }

    /// The region of the body XML that holds the table.
    private func tableRegion(of xml: String) -> String? {
        let whole = xml as NSString
        let start = whole.range(of: "<w:tbl>")
        guard start.location != NSNotFound else { return nil }
        let end = whole.range(
            of: "</w:tbl>",
            range: NSRange(location: start.location, length: whole.length - start.location)
        )
        guard end.location != NSNotFound else { return nil }
        return whole.substring(
            with: NSRange(
                location: start.location,
                length: end.location + end.length - start.location
            )
        )
    }

    /// The paragraph of the body XML that holds the given text.
    private func paragraph(containing text: String, in xml: String) -> String? {
        let whole = xml as NSString
        let textRange = whole.range(of: text)
        guard textRange.location != NSNotFound else { return nil }
        let openRange = whole.range(
            of: "<w:p>",
            options: .backwards,
            range: NSRange(location: 0, length: textRange.location)
        )
        guard openRange.location != NSNotFound else { return nil }
        let closeRange = whole.range(
            of: "</w:p>",
            range: NSRange(
                location: textRange.location + textRange.length,
                length: whole.length - textRange.location - textRange.length
            )
        )
        guard closeRange.location != NSNotFound else { return nil }
        return whole.substring(
            with: NSRange(
                location: openRange.location,
                length: closeRange.location + closeRange.length - openRange.location
            )
        )
    }

    /// The last row of the table in the XML.
    private func lastRow(of xml: String) -> String? {
        let whole = xml as NSString
        let tableRange = whole.range(of: "<w:tbl>")
        guard tableRange.location != NSNotFound else { return nil }
        let rowRange = whole.range(
            of: "<w:tr>",
            options: .backwards,
            range: NSRange(
                location: tableRange.location,
                length: whole.length - tableRange.location
            )
        )
        guard rowRange.location != NSNotFound else { return nil }
        let endRange = whole.range(
            of: "</w:tr>",
            range: NSRange(
                location: rowRange.location,
                length: whole.length - rowRange.location
            )
        )
        guard endRange.location != NSNotFound else { return nil }
        return whole.substring(
            with: NSRange(
                location: rowRange.location,
                length: endRange.location + endRange.length - rowRange.location
            )
        )
    }

    /// The package the writer produces for a fixture is valid.
    func testThePackagesAreValid() throws {
        for name in ["table-properties.xml", "table-header-middle.xml", "table-border.xml"] {
            var report = ConversionReport()
            let document = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: name),
                report: &report
            )
            let data = try DocxWriter(document: document).write().build()
            let validity = try DocxValidator.validate(data)
            XCTAssertTrue(validity.isValid, "the package of \(name) must be valid: \(validity.problems)")
        }
    }
}
