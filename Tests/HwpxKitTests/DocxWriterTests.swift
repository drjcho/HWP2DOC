// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The DOCX writer against the fixtures of the reader. Section 15.
///
/// Every fixture goes through the reader and the writer, the package is
/// reopened with the project's own ZIP reader and XML parser, and the counts
/// of the package are compared with the counts of the reader. A mismatch is
/// a loss entry and the test fails on it.
final class DocxWriterTests: XCTestCase {
    /// The parts every fixture is built from.
    static let fixtureNames = [
        "basic", "bullet", "caption", "empty-runs", "footer0",
        "header-part", "header0", "highlight-inside-text", "highlight",
        "hyperlink", "landscape", "line-spacing", "memo", "notes-and-header-footer",
        "page-break", "picture-equation", "switch-default-only", "table-merged",
        "table-nested", "table-pagebreak", "table-wide", "unknown-element",
    ]

    /// Every fixture must produce a package that opens again and whose
    /// counts match the counts of the reader.
    func testEveryFixtureProducesAValidPackage() throws {
        for name in Self.fixtureNames {
            var report = ConversionReport()
            let document = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: "\(name).xml"),
                report: &report
            )
            let package = DocxWriter(document: document).write()
            let data = try package.build()
            let validity = try DocxValidator.validate(data)
            XCTAssertTrue(
                validity.isValid,
                "\(name): \(validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", "))"
            )
        }
    }

    /// The counts of the reader and the counts of the writer must agree.
    ///
    /// A count the writer does not reach must have a loss entry, so nothing
    /// is lost quietly. The test fails on a difference no loss entry
    /// explains.
    func testTheCountsOfTheReaderAndThePackageAgree() throws {
        for name in Self.fixtureNames {
            var report = ConversionReport()
            let document = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: "\(name).xml"),
                report: &report
            )
            let result = DocxWriter(document: document).writeWithCounts()
            let validity = try DocxValidator.validate(try result.package.build())
            XCTAssertEqual(validity.recount.paragraphs, report.counts.paragraphs, "\(name): paragraphs")
            XCTAssertEqual(validity.recount.tables, report.counts.tables, "\(name): tables")
            XCTAssertEqual(validity.recount.cells, report.counts.cells, "\(name): cells")
            XCTAssertEqual(validity.recount.mergedCells, report.counts.mergedCells, "\(name): merged cells")
            XCTAssertEqual(validity.recount.comments, report.counts.memos, "\(name): memos")
            // The sections of the document are the sections of the package.
            // A reader that counts a section too many writes a page break
            // that should not be there, and the count is what says so.
            XCTAssertEqual(validity.recount.sections, document.sections.count, "\(name): sections")
            // The pictures the writer could not write must be a loss.
            if validity.recount.pictures != report.counts.pictures {
                XCTAssertFalse(
                    result.losses.isEmpty,
                    "\(name): the picture count differs and no loss entry explains it"
                )
            }
        }
    }

    /// Two runs of the writer must produce the same bytes.
    func testTwoRunsProduceTheSameBytes() throws {
        for name in Self.fixtureNames {
            var report = ConversionReport()
            let document = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: "\(name).xml"),
                report: &report
            )
            let first = try DocxWriter(document: document).write().build()
            let second = try DocxWriter(document: document).write().build()
            XCTAssertEqual(first, second, "\(name): two runs must produce the same bytes")
        }
    }

    /// The package must hold the parts of section 7.
    func testThePackageHoldsThePartsOfSectionSeven() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        XCTAssertEqual(package.names.first, DocxPartNames.contentTypes, "the content types come first")
        XCTAssertEqual(package.names[1], DocxPartNames.rootRels, "the root relationships come second")
        XCTAssertTrue(package.names.contains(DocxPartNames.coreProperties))
        XCTAssertTrue(package.names.contains(DocxPartNames.appProperties))
        XCTAssertTrue(package.names.contains(DocxPartNames.document))
        XCTAssertTrue(package.names.contains(DocxPartNames.styles))
        XCTAssertTrue(package.names.contains(DocxPartNames.settings))
        XCTAssertTrue(package.names.contains(DocxPartNames.fontTable))
        XCTAssertTrue(package.names.contains(DocxPartNames.documentRels))
    }

    /// The numbering part exists only when the document has a list, and the
    /// comments part only when the document has a memo.
    func testTheOptionalPartsExistOnlyWhenTheyAreNeeded() throws {
        var report = ConversionReport()
        let basic = try HwpxPackage.read(data: try FixtureLoader.package(bodyPart: "basic.xml"), report: &report)
        let basicPackage = DocxWriter(document: basic).write()
        XCTAssertFalse(basicPackage.names.contains(DocxPartNames.numbering), "no list, no numbering part")
        XCTAssertFalse(basicPackage.names.contains(DocxPartNames.comments), "no memo, no comments part")

        var memoReport = ConversionReport()
        let memo = try HwpxPackage.read(data: try FixtureLoader.package(bodyPart: "memo.xml"), report: &memoReport)
        let memoPackage = DocxWriter(document: memo).write()
        XCTAssertTrue(memoPackage.names.contains(DocxPartNames.comments), "a memo needs the comments part")
    }

    /// A table in the format nests in a paragraph, WordprocessingML does
    /// not, so the paragraph is split around the table.
    func testATableSplitsTheParagraphAroundIt() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-merged.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        let tableIndex = try XCTUnwrap(xml.range(of: "<w:tbl>")).lowerBound
        let paragraphIndex = try XCTUnwrap(xml.range(of: "<w:p>")).lowerBound
        XCTAssertLessThan(paragraphIndex, tableIndex, "the paragraph comes before the table")
        XCTAssertTrue(xml.contains("</w:tbl>"), "the table is closed")
    }

    /// A cell that merges over columns spans them in the grid, and a cell
    /// that merges down rows gets the empty cells of the merge.
    func testTheMergesAreWritten() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-merged.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(xml.contains("<w:gridSpan"), "a horizontal merge spans the grid")
        XCTAssertTrue(xml.contains("<w:vMerge w:val=\"restart\""), "a vertical merge starts")
        XCTAssertTrue(xml.contains("<w:vMerge/>"), "a vertical merge continues")
    }

    /// Every cell holds at least one paragraph, because Word rejects a cell
    /// without one.
    func testEveryCellHoldsAParagraph() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-wide.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        let parser = FoundationXMLParser()
        var cells = 0
        var paragraphsInCell = 0
        var inCell = false
        try parser.parse(body, maximumDepth: 256) { event in
            switch event {
            case .start(let element):
                if element.name == "w:tc" {
                    cells += 1
                    inCell = true
                } else if element.name == "w:p", inCell {
                    paragraphsInCell += 1
                }
            case .end(let element):
                if element.name == "w:tc" { inCell = false }
            case .text:
                break
            }
        }
        XCTAssertGreaterThan(cells, 0, "the fixture has cells")
        XCTAssertEqual(cells, paragraphsInCell, "every cell holds at least one paragraph")
    }

    /// The shade of a character is a fill, never a highlight, because a
    /// highlight in Word paints the page.
    func testTheShadeIsAFillAndNeverAHighlight() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "highlight.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        XCTAssertFalse(xml.contains("<w:highlight"), "a highlight must never be written")
        if xml.contains("<w:shd") {
            XCTAssertTrue(xml.contains("w:fill="), "the shade is a fill")
        }
    }

    /// A private use code point bullet becomes the plain bullet character
    /// Word reads.
    ///
    /// The format stores the bullet of a list as a code point of the private
    /// use area, which Word has no glyph for. The writer maps the two code
    /// points the format uses to the plain bullet characters.
    func testThePrivateUseBulletsMapToThePlainCharacters() {
        XCTAssertEqual(DocxBullets.character(for: 0xF0A7), "\u{25AA}", "the square bullet")
        XCTAssertEqual(DocxBullets.character(for: 0xF09F), "\u{2022}", "the round bullet")
        XCTAssertEqual(DocxBullets.character(for: 0x25CF), "", "an ordinary bullet keeps its own character")
    }

    /// The numbering part of a document with a list names the list the
    /// paragraphs of the document use.
    func testTheNumberingPartNamesTheListOfTheDocument() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "bullet.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let numbering = try XCTUnwrap(package.part(named: DocxPartNames.numbering)?.data)
        let xml = String(decoding: numbering, as: UTF8.self)
        XCTAssertTrue(xml.contains("<w:num w:numId=\"1\""), "the list of the document is numbered")
        XCTAssertTrue(xml.contains("<w:abstractNumId w:val=\"1\""), "the list points at its definition")
        XCTAssertTrue(xml.contains("<w:numFmt w:val=\"bullet\""), "the list is a bullet list")
    }

    /// The core properties carry the dates of the source metadata, never
    /// the date of the clock.
    ///
    /// The reader of this project does not read the dates of the source yet,
    /// so the source gives none and the writer writes none. A date of the
    /// clock in the part would break the rule that two runs produce the
    /// same bytes, and it would be a claim the source does not support.
    func testTheCorePropertiesCarryNoDateOfTheClock() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let core = try XCTUnwrap(package.part(named: DocxPartNames.coreProperties)?.data)
        let xml = String(decoding: core, as: UTF8.self)
        XCTAssertTrue(xml.contains("<dc:title"), "the title of the source is written")
        if document.metadata.created.isEmpty {
            XCTAssertFalse(xml.contains("dcterms:created"), "no date of the clock")
            XCTAssertFalse(xml.contains("dcterms:modified"), "no date of the clock")
        } else {
            XCTAssertTrue(xml.contains(document.metadata.created), "the created date of the source")
            XCTAssertTrue(xml.contains(document.metadata.modified), "the modified date of the source")
        }
    }
}


/// The table break modes of the DOCX writer. Section 7.
final class DocxBreakModeTests: XCTestCase {
    /// The XML of the table of a model with the given break mode.
    func tableXML(mode: TableBreak) throws -> String {
        let cell = TableCell(
            row: 0,
            column: 0,
            rowSpan: 1,
            columnSpan: 1,
            width: .hwp(10000),
            paragraphs: [Paragraph(inlines: [.text(Run(text: "cell"))])]
        )
        let table = Table(
            rowCount: 1,
            columnCount: 1,
            width: .hwp(10000),
            pageBreak: mode,
            cells: [cell]
        )
        let section = Section(blocks: [.paragraph(Paragraph(inlines: [.table(table)]))])
        let document = Document(sections: [section])
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        return String(decoding: body, as: UTF8.self)
    }

    /// The cell break mode keeps a row whole on a page.
    func testTheCellModeKeepsARowWhole() throws {
        let xml = try tableXML(mode: .cell)
        XCTAssertTrue(xml.contains("<w:cantSplit/>"), "a row stays whole")
        XCTAssertFalse(xml.contains("<w:keepNext/>"), "the paragraphs are not kept")
    }

    /// The none break mode keeps a row whole and keeps the paragraphs of the
    /// table with it.
    func testTheNoneModeKeepsTheTableWhole() throws {
        let xml = try tableXML(mode: .none)
        XCTAssertTrue(xml.contains("<w:cantSplit/>"), "a row stays whole")
        XCTAssertTrue(xml.contains("<w:keepNext/>"), "the paragraphs stay with the table")
    }

    /// The table break mode breaks the table between its rows, so Word needs
    /// no rule.
    func testTheTableModeNeedsNoRule() throws {
        let xml = try tableXML(mode: .table)
        XCTAssertFalse(xml.contains("<w:cantSplit/>"), "a row may break")
        XCTAssertFalse(xml.contains("<w:keepNext/>"), "the paragraphs are not kept")
    }
}


final class DocxHeaderFooterTests: XCTestCase {
    /// A document with a header and a footer must give the header and the
    /// footer parts and the references to them.
    func testTheHeaderAndTheFooterBecomePartsAndReferences() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.packageWithHeaderAndFooter(bodyPart: "notes-and-header-footer.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        XCTAssertTrue(package.names.contains(DocxPartNames.header(1)), "the header part is there")
        XCTAssertTrue(package.names.contains(DocxPartNames.footer(1)), "the footer part is there")
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(xml.contains("<w:headerReference"), "the section names the header")
        XCTAssertFalse(xml.contains("r:id=\"\""), "the reference must name a relationship")
        XCTAssertTrue(xml.contains("r:id=\"rId"), "the reference names a relationship of the document part")
        XCTAssertTrue(xml.contains("<w:footerReference"), "the section names the footer")
        // The references come first in the section properties, because the
        // schema puts them there.
        guard let sectPr = xml.range(of: "<w:sectPr") else {
            return XCTFail("the document has no section properties")
        }
        let head = String(xml[sectPr.lowerBound...].prefix(400))
        let headerIndex = head.range(of: "<w:headerReference")
        let footerIndex = head.range(of: "<w:footerReference")
        let sizeIndex = head.range(of: "<w:pgSz")
        XCTAssertNotNil(headerIndex, "the header reference is there")
        XCTAssertNotNil(footerIndex, "the footer reference is there")
        XCTAssertNotNil(sizeIndex, "the page size is there")
        if let headerIndex, let sizeIndex {
            XCTAssertLessThan(
                headerIndex.lowerBound,
                sizeIndex.lowerBound,
                "the header reference comes before the page size"
            )
        }
        // The relationship of the document part must point at the parts.
        let rels: Data = try XCTUnwrap(package.part(named: DocxPartNames.documentRels)?.data)
        let relsXML = String(decoding: rels, as: UTF8.self)
        XCTAssertTrue(relsXML.contains("header1.xml"), "the header has a relationship")
        XCTAssertTrue(relsXML.contains("footer1.xml"), "the footer has a relationship")
        // The package must be valid.
        let validity = try DocxValidator.validate(try package.build())
        let codes = validity.problems.map { $0.code }.joined(separator: ", ")
        XCTAssertTrue(validity.isValid, codes)
    }

    /// The `r:` prefix of a part carries the officeDocument relationships
    /// namespace, and not the namespace of the root of the `.rels` file.
    ///
    /// The two are different namespaces and Word refuses a package whose
    /// `r:id` carries the wrong one: the file the reference points at is not
    /// found, and Word shows "Word experienced an error trying to open the
    /// file." Every part that names a relationship must carry the right one.
    func testTheRelationshipPrefixCarriesTheOfficeDocumentNamespace() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.packageWithHeaderAndFooter(bodyPart: "notes-and-header-footer.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let right = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let wrong = "http://schemas.openxmlformats.org/package/2006/relationships"

        // The parts that carry an `r:` prefix.
        for name in [DocxPartNames.document, DocxPartNames.header(1), DocxPartNames.footer(1)] {
            let data: Data = try XCTUnwrap(package.part(named: name)?.data, "\(name) is there")
            let xml = String(decoding: data, as: UTF8.self)
            XCTAssertTrue(
                xml.contains("xmlns:r=\"\(right)\""),
                "\(name) must bind the r prefix to the officeDocument relationships namespace"
            )
            XCTAssertFalse(
                xml.contains("xmlns:r=\"\(wrong)\""),
                "\(name) must not bind the r prefix to the namespace of the root of the .rels file"
            )
        }

        // The root of a `.rels` file carries the package namespace, which is
        // the other one and is right there.
        let rels: Data = try XCTUnwrap(package.part(named: DocxPartNames.documentRels)?.data)
        let relsXML = String(decoding: rels, as: UTF8.self)
        XCTAssertTrue(
            relsXML.contains("xmlns=\"\(wrong)\""),
            "the root of the relationships file carries the package namespace"
        )
    }
}

/// The pictures of the DOCX writer. Section 7.
final class DocxPictureTests: XCTestCase {
    /// A small PNG, built in the test. Section 15: the fixtures are
    /// synthetic, and never a picture from anywhere.
    static func png() -> Data {
        var bytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        func chunk(_ type: [UInt8], _ payload: [UInt8]) {
            var length = UInt32(payload.count).bigEndian
            withUnsafeBytes(of: &length) { bytes.append(contentsOf: $0) }
            bytes.append(contentsOf: type)
            bytes.append(contentsOf: payload)
            var crc = UInt32(0x9A73_9C71)
            for byte in type + payload {
                crc ^= UInt32(byte)
                for _ in 0..<8 {
                    crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
                }
            }
            var value = crc.bigEndian
            withUnsafeBytes(of: &value) { bytes.append(contentsOf: $0) }
        }
        var header = [UInt8]()
        header.append(contentsOf: [0, 0, 0, 2, 0, 0, 0, 2, 8, 2, 0, 0, 0])
        chunk([0x49, 0x48, 0x44, 0x52], header)
        // The pixels of a red square, with the filter byte of each row.
        chunk([0x49, 0x44, 0x41, 0x54], [0x78, 0x9C, 0x63, 0x60, 0x00, 0x00, 0x00, 0x02, 0x00, 0x01])
        chunk([0x49, 0x45, 0x4E, 0x44], [])
        return bytes
    }

    /// A document with a picture must give the image part, the relationship
    /// and the drawing.
    func testAPictureBecomesAPartAndADrawing() throws {
        let picture = Picture(binaryID: "image1", width: .hwp(5102), height: .hwp(5102))
        let document = Document(
            sections: [Section(blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))])],
            binaries: ["image1": BinaryItem(id: "image1", path: "BinData/image1.bin", mediaType: "image/png", data: Self.png())]
        )
        let package = DocxWriter(document: document).write()
        XCTAssertTrue(package.names.contains("word/media/image1.png"), "the image part is there")
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(xml.contains("<w:drawing>"), "the picture is a drawing")
        XCTAssertTrue(xml.contains("<wp:inline"), "the picture is inline")
        XCTAssertTrue(xml.contains("<pic:pic>"), "the picture is a picture")
        XCTAssertTrue(xml.contains("cx=\"647954\""), "the width is in EMU, the HWP units times 127")
        let rels: Data = try XCTUnwrap(package.part(named: DocxPartNames.documentRels)?.data)
        let relsXML = String(decoding: rels, as: UTF8.self)
        XCTAssertTrue(relsXML.contains("media/image1.png"), "the image has a relationship")
        let validity = try DocxValidator.validate(try package.build())
        let codes = validity.problems.map { $0.code }.joined(separator: ", ")
        XCTAssertTrue(validity.isValid, codes)
    }

    /// A picture the package cannot hold becomes a placeholder, and the
    /// loss says so.
    func testAPictureWithoutBytesBecomesAPlaceholder() throws {
        let picture = Picture(binaryID: "image1", width: .hwp(5102), height: .hwp(5102))
        let document = Document(
            sections: [Section(blocks: [.paragraph(Paragraph(inlines: [.picture(picture)]))])]
        )
        let result = DocxWriter(document: document).writeWithCounts()
        XCTAssertFalse(result.losses.isEmpty, "the loss of the picture is recorded")
        XCTAssertEqual(result.counts.pictures, 1, "the picture is still counted")
    }
}

/// The validity check against an element that is not closed.
final class DocxBalanceTests: XCTestCase {
    /// A part whose element is not closed must be reported, because no
    /// reader can read it.
    func testAnElementThatIsNotClosedIsReported() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let text = String(decoding: body, as: UTF8.self)
        // Drop the closing tag of the body, so the root is not closed.
        let damaged = text.replacingOccurrences(of: "</w:body>", with: "")
        var parts = package.parts
        parts[parts.firstIndex { $0.name == DocxPartNames.document }!].data = Data(damaged.utf8)
        let validity = try DocxValidator.validate(try DocxPackage(parts: parts).build())
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "xml.notWellFormed" || $0.code == "xml.elementNotClosed" },
            "the part that is not well formed must be named"
        )
    }

    /// An element whose prefix is written twice must be reported.
    ///
    /// The XML of such a name is well formed, because `w:w` is a prefix and
    /// `top` is a name, but Word does not know it and opens the file with a
    /// repair prompt.
    func testAnElementWithADoubledPrefixIsReported() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let text = String(decoding: body, as: UTF8.self)
        let damaged = text
            .replacingOccurrences(of: "<w:body>", with: "<w:w:body>")
            .replacingOccurrences(of: "</w:body>", with: "</w:w:body>")
        var parts = package.parts
        parts[parts.firstIndex { $0.name == DocxPartNames.document }!].data = Data(damaged.utf8)
        let validity = try DocxValidator.validate(try DocxPackage(parts: parts).build())
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "xml.malformedElementName" },
            "the element whose prefix is doubled must be named"
        )
    }
}

