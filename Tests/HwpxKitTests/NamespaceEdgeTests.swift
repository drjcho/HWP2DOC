// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// The edges of the namespace matching.
final class NamespaceEdgeTests: XCTestCase {
    private var header: String {
        let parts = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Tests/Fixtures/parts")
        return try! String(
            decoding: Data(contentsOf: parts.appendingPathComponent("header.xml")),
            as: UTF8.self
        )
    }

    private func read(_ body: String) throws -> (ConversionReport, Document) {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: Data(header.utf8))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(body.utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        return (report, document)
    }

    /// An element in the right namespace under the default namespace is the
    /// same element.
    func testDefaultNamespaceIsTheSameNamespace() throws {
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <sec xmlns="http://www.hancom.co.kr/hwpml/2011/section"
             xmlns:p="http://www.hancom.co.kr/hwpml/2011/paragraph">
          <p:p paraPrIDRef="0" styleIDRef="0"><p:run charPrIDRef="0"><p:t>가나다</p:t></p:run></p:p>
        </sec>
        """
        let (report, _) = try read(body)
        XCTAssertEqual(report.counts.paragraphs, 1, "the default namespace is the section namespace")
        XCTAssertEqual(report.counts.characters, 3)
        XCTAssertEqual(report.entries(of: .warning).count, 0)
    }

    /// An element whose local name is right but whose namespace is not is
    /// unknown.
    func testTheWrongNamespaceIsUnknown() throws {
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section"
                xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph"
                xmlns:xx="http://example.invalid/other">
          <hp:p paraPrIDRef="0" styleIDRef="0"><hp:run charPrIDRef="0"><hp:t>가나다</hp:t></hp:run></hp:p>
          <xx:p paraPrIDRef="0" styleIDRef="0"><xx:run charPrIDRef="0"><xx:t>라마바</xx:t></xx:run></xx:p>
        </hs:sec>
        """
        let (report, _) = try read(body)
        XCTAssertEqual(report.counts.paragraphs, 1, "only the paragraph of the known namespace")
        let unknown = report.entries(of: .warning).filter { $0.code == "unknown.element" }
        XCTAssertEqual(unknown.count, 1)
        XCTAssertTrue(unknown[0].message.contains("xx:p"))
    }

    /// An unknown element at the root of the part does not break the read.
    func testAnUnknownElementAtTheRootIsSkipped() throws {
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section"
                xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph">
          <hs:madeUp><hp:p paraPrIDRef="0" styleIDRef="0"><hp:run charPrIDRef="0"><hp:t>가나다</hp:t></hp:run></hp:p></hs:madeUp>
          <hp:p paraPrIDRef="0" styleIDRef="0"><hp:run charPrIDRef="0"><hp:t>라마바</hp:t></hp:run></hp:p>
        </hs:sec>
        """
        let (report, _) = try read(body)
        XCTAssertEqual(report.counts.paragraphs, 1, "the subtree of the unknown element is skipped")
        XCTAssertEqual(report.counts.characters, 3)
    }

    /// An unknown element that holds a known element leaves the reader able
    /// to read the elements after it.
    func testTheElementsAfterAnUnknownElementAreRead() throws {
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section"
                xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph">
          <hp:p paraPrIDRef="0" styleIDRef="0"><hp:run charPrIDRef="0"><hp:t>하나</hp:t></hp:run></hp:p>
          <hp:madeUp><hp:deeper><hp:t>둘</hp:t></hp:deeper></hp:madeUp>
          <hp:p paraPrIDRef="0" styleIDRef="0"><hp:run charPrIDRef="0"><hp:t>셋</hp:t></hp:run></hp:p>
        </hs:sec>
        """
        let (report, _) = try read(body)
        XCTAssertEqual(report.counts.paragraphs, 2)
        XCTAssertEqual(report.counts.characters, 3, "the text of the skipped subtree is not read")
        let unknown = report.entries(of: .warning).filter { $0.code == "unknown.element" }
        XCTAssertEqual(unknown.count, 1, "only the outer unknown element is recorded")
    }

    /// The header part is read with the header namespace, and the switch of
    /// the header is read from the paragraph namespace.
    func testTheHeaderPartIsRead() throws {
        let parts = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Tests/Fixtures/parts")
        let headerData = try Data(contentsOf: parts.appendingPathComponent("header.xml"))
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: headerData)
        try writer.addEntry(
            name: "Contents/section0.xml",
            data: Data("<hs:sec xmlns:hs=\"http://www.hancom.co.kr/hwpml/2011/section\" xmlns:hp=\"http://www.hancom.co.kr/hwpml/2011/paragraph\"/>".utf8)
        )
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        XCTAssertEqual(
            report.entries(of: .warning).count,
            0,
            "the header part carries no unknown element"
        )
        XCTAssertFalse(document.fonts.isEmpty, "the fonts of the header are read")
    }
}
