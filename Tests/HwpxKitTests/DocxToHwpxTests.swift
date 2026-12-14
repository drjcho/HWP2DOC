// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// A Word document read into the model and written as an HWPX file, which
/// the HWPX reader of the app then reads back.
final class DocxToHwpxTests: XCTestCase {
    static let wordNamespace = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

    /// A small Word document: a bold title, a numbered list, a table with a
    /// cell merged over two columns, and a page of A4 with one inch margins.
    static func wordDocument(body: String, styles: String? = nil, numbering: String? = nil) throws -> Data {
        let zip = ZipWriter()
        try zip.addEntry(name: "[Content_Types].xml", data: Data("""
        <?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="xml" ContentType="application/xml"/><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
        """.utf8))
        try zip.addEntry(name: "_rels/.rels", data: Data("""
        <?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """.utf8))
        try zip.addEntry(name: "word/document.xml", data: Data("""
        <?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="\(wordNamespace)"><w:body>\(body)<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>
        """.utf8))
        if let styles {
            try zip.addEntry(name: "word/styles.xml", data: Data("""
            <?xml version="1.0" encoding="UTF-8"?><w:styles xmlns:w="\(wordNamespace)">\(styles)</w:styles>
            """.utf8))
        }
        if let numbering {
            try zip.addEntry(name: "word/numbering.xml", data: Data("""
            <?xml version="1.0" encoding="UTF-8"?><w:numbering xmlns:w="\(wordNamespace)">\(numbering)</w:numbering>
            """.utf8))
        }
        return zip.build()
    }

    static let sample = """
    <w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:rPr><w:b/><w:sz w:val="32"/><w:rFonts w:ascii="Arial" w:eastAsia="맑은 고딕"/></w:rPr><w:t>보고서 Title</w:t></w:r></w:p>
    <w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>first</w:t></w:r></w:p>
    <w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr><w:r><w:t>second</w:t></w:r></w:p>
    <w:tbl><w:tblPr><w:tblBorders><w:top w:val="single" w:sz="4"/><w:left w:val="single" w:sz="4"/><w:bottom w:val="single" w:sz="4"/><w:right w:val="single" w:sz="4"/><w:insideH w:val="single" w:sz="4"/><w:insideV w:val="single" w:sz="4"/></w:tblBorders></w:tblPr>
    <w:tblGrid><w:gridCol w:w="2000"/><w:gridCol w:w="3000"/></w:tblGrid>
    <w:tr><w:tc><w:tcPr><w:gridSpan w:val="2"/><w:shd w:fill="D9D9D9"/></w:tcPr><w:p><w:r><w:t>merged</w:t></w:r></w:p></w:tc></w:tr>
    <w:tr><w:tc><w:p><w:r><w:t>a</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:rPr><w:i/></w:rPr><w:t>b</w:t></w:r></w:p></w:tc></w:tr>
    </w:tbl>
    <w:p><w:r><w:t>end</w:t></w:r><w:r><w:br w:type="page"/></w:r></w:p>
    <w:p><w:r><w:t>next page</w:t></w:r></w:p>
    """

    static let numbering = """
    <w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
    """

    func convert(_ body: String = sample) throws -> (hwpx: Data, document: Document) {
        var report = ConversionReport()
        let word = try DocxReader.read(data: try Self.wordDocument(body: body, numbering: Self.numbering), report: &report)
        let hwpx = try HwpxWriter(document: word).write()
        var back = ConversionReport()
        let document = try HwpxPackage.read(data: hwpx, report: &back)
        return (hwpx, document)
    }

    func paragraphs(_ document: Document) -> [Paragraph] {
        document.sections.flatMap { $0.blocks }.compactMap {
            if case .paragraph(let paragraph) = $0 { return paragraph }
            return nil
        }
    }

    func testThePackageStartsWithTheStoredMimeType() throws {
        let (hwpx, _) = try convert()
        let zip = try ZipReader(data: hwpx)
        XCTAssertEqual(zip.entryNames.first, "mimetype")
        XCTAssertEqual(zip.entries.first?.method, 0, "the mimetype entry is stored")
        XCTAssertEqual(String(decoding: try zip.data(forEntry: "mimetype"), as: UTF8.self), "application/hwp+zip")
        for name in ["version.xml", "Contents/header.xml", "Contents/section0.xml", "Contents/content.hpf",
                     "META-INF/container.xml", "settings.xml"] {
            XCTAssertTrue(zip.entryNames.contains(name), name)
        }
    }

    func testEveryPartIsWellFormedXML() throws {
        let (hwpx, _) = try convert()
        let zip = try ZipReader(data: hwpx)
        for name in zip.entryNames where name.hasSuffix(".xml") || name.hasSuffix(".hpf") || name.hasSuffix(".rdf") {
            let parser = XMLParser(data: try zip.data(forEntry: name))
            XCTAssertTrue(parser.parse(), "\(name): \(parser.parserError.map { "\($0)" } ?? "")")
        }
    }

    func testTheTextAndTheNumbersComeBack() throws {
        let (_, document) = try convert()
        let texts = paragraphs(document).map(\.plainText)
        XCTAssertEqual(texts.first, "보고서 Title")
        XCTAssertTrue(texts.contains("1.\tfirst"), "\(texts)")
        XCTAssertTrue(texts.contains("2.\tsecond"), "\(texts)")
        XCTAssertTrue(texts.contains("next page"))
    }

    func testTheCharacterAndParagraphFormatsComeBack() throws {
        let (_, document) = try convert()
        let title = try XCTUnwrap(paragraphs(document).first)
        XCTAssertEqual(title.properties.paraProps.alignment, .center)
        guard case .text(let run)? = title.inlines.first else { return XCTFail("no run") }
        XCTAssertTrue(run.charProps.bold)
        XCTAssertEqual(run.charProps.height, 1600, "16 points")
        let item = try XCTUnwrap(paragraphs(document).first { $0.plainText.hasSuffix("first") })
        // A hanging indent of a quarter inch at half an inch: HWP keeps the
        // first line at the left indent and moves the others.
        XCTAssertEqual(item.properties.paraProps.indentLeft, 1800)
        XCTAssertEqual(item.properties.paraProps.indentFirstLine, -1800)
        let next = try XCTUnwrap(paragraphs(document).first { $0.plainText == "next page" })
        XCTAssertTrue(next.properties.paraProps.pageBreakBefore, "the page break moves to the next paragraph")
    }

    func testTheTableComesBackWithItsMergeAndFill() throws {
        let (_, document) = try convert()
        var table: Table?
        for paragraph in paragraphs(document) {
            for inline in paragraph.inlines { if case .table(let found) = inline { table = found } }
        }
        let found = try XCTUnwrap(table)
        XCTAssertEqual(found.rowCount, 2)
        XCTAssertEqual(found.columnCount, 2)
        let merged = try XCTUnwrap(found.cells.first { $0.row == 0 })
        XCTAssertEqual(merged.columnSpan, 2)
        XCTAssertEqual(merged.width.hwpUnits, 25000)
        let fill = try XCTUnwrap(document.borderFills[merged.borderFillID ?? -1])
        XCTAssertEqual(fill.fillColor, 0xD9D9D9)
        XCTAssertEqual(fill.borders.first { $0.side == .top }?.kind, .solid)
        let italic = try XCTUnwrap(found.cells.first { $0.row == 1 && $0.column == 1 })
        guard case .text(let run)? = italic.paragraphs.first?.inlines.first else { return XCTFail("no run") }
        XCTAssertTrue(run.charProps.italic)
    }

    func testThePageKeepsItsSizeAndBodyArea() throws {
        let (_, document) = try convert()
        let page = try XCTUnwrap(document.sections.first?.page)
        XCTAssertEqual(page.width.hwpUnits, 59530)
        XCTAssertEqual(page.height.hwpUnits, 84190)
        // The body starts one inch down: the top margin and the header area.
        XCTAssertEqual(page.marginTop.hwpUnits + page.headerMargin.hwpUnits, 7200)
        XCTAssertEqual(page.marginLeft.hwpUnits, 7200)
    }

    /// A Word document written with data descriptors leaves the checksum of
    /// the local header at zero; the reader takes the directory's.
    func testAnEntryWithADataDescriptorIsRead() throws {
        var archive = try Self.wordDocument(body: "<w:p><w:r><w:t>x</w:t></w:r></w:p>")
        // Set bit 3 and zero the checksum of every local header.
        var offset = 0
        while offset + 30 < archive.count {
            guard archive[offset] == 0x50, archive[offset + 1] == 0x4B, archive[offset + 2] == 0x03, archive[offset + 3] == 0x04 else { break }
            archive[offset + 6] |= 0x08
            for index in 14..<18 { archive[offset + index] = 0 }
            let compressed = Int(archive[offset + 18]) | Int(archive[offset + 19]) << 8 | Int(archive[offset + 20]) << 16 | Int(archive[offset + 21]) << 24
            let name = Int(archive[offset + 26]) | Int(archive[offset + 27]) << 8
            let extra = Int(archive[offset + 28]) | Int(archive[offset + 29]) << 8
            offset += 30 + name + extra + compressed
        }
        var report = ConversionReport()
        let document = try DocxReader.read(data: archive, report: &report)
        XCTAssertEqual(paragraphs(document).first?.plainText, "x")
    }
}
