// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// Edge cases of the section reader.
final class SectionReaderEdgeCaseTests: XCTestCase {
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

    private func text(of document: Document) -> String {
        document.sections.flatMap(\.blocks).compactMap { block -> String? in
            if case .paragraph(let paragraph) = block { return paragraph.plainText }
            return nil
        }.joined()
    }

    /// Finding 1: the paragraph namespace bound to another prefix.
    func testFinding1TheRenamedPrefixGivesTheSameCounts() throws {
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" xmlns:zz="http://www.hancom.co.kr/hwpml/2011/paragraph" xmlns:hh="http://www.hancom.co.kr/hwpml/2011/head">
          <zz:p paraPrIDRef="0" styleIDRef="0"><zz:run charPrIDRef="0"><zz:t>첫째</zz:t></zz:run></zz:p>
          <zz:p paraPrIDRef="0" styleIDRef="0"><zz:run charPrIDRef="0"><zz:t>둘째</zz:t></zz:run></zz:p>
          <zz:p paraPrIDRef="0" styleIDRef="0"><zz:run charPrIDRef="0"><zz:t>셋째</zz:t></zz:run></zz:p>
          <zz:p paraPrIDRef="0" styleIDRef="0"><zz:run charPrIDRef="0"><zz:t>넷째</zz:t></zz:run></zz:p>
        </hs:sec>
        """
        let (report, _) = try read(body)
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(report.entries(of: .warning).count, 0, "no unknown element")
    }

    /// Findings 6 and 7: an unknown attribute and an unknown subtree.
    func testFindings6And7TheUnknownAttributeAndSubtree() throws {
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph" xmlns:hh="http://www.hancom.co.kr/hwpml/2011/head">
          <hp:p paraPrIDRef="0" styleIDRef="0" madeUpAttr="1">
            <hp:run charPrIDRef="0" otherAttr="z">
              <hp:t>a</hp:t>
              <hp:madeUp><hp:t>inside</hp:t></hp:madeUp>
            </hp:run>
          </hp:p>
        </hs:sec>
        """
        let (report, document) = try read(body)
        // Finding 7: one run, no text from the subtree.
        XCTAssertEqual(report.counts.runs, 1)
        XCTAssertEqual(report.counts.characters, 1)
        XCTAssertEqual(text(of: document), "a")
        // Finding 6: an entry names each unknown attribute.
        let messages = report.entries(of: .warning).map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("madeUpAttr") })
        XCTAssertTrue(messages.contains { $0.contains("otherAttr") })
        // The unknown element is recorded once.
        let elements = report.entries(of: .warning).filter { $0.code == "unknown.element" }
        XCTAssertEqual(elements.count, 1)
    }
}
