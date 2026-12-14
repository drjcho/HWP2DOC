// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The header of a package is not a body section, however the spine names
/// it. Section 5, rule 5.
final class ManifestHeaderTests: XCTestCase {
    /// The spine of the fixture manifest names the header with a relative
    /// href, `header.xml`. The reader resolves it against `Contents/`, so
    /// the header is the header and not a body part.
    func testTheFixtureManifestDoesNotReadTheHeaderAsABodySection() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(bodyText("REL0").utf8))
        try writer.addEntry(name: "Contents/section1.xml", data: Data(bodyText("REL1").utf8))
        try writer.addEntry(name: "BinData/image1.bmp", data: Data([0x42, 0x4d]))
        try writer.addEntry(name: PackageManifest.partPath, data: try FixtureLoader.part("content.hpf"))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 2)
        XCTAssertEqual(sectionTexts(document), ["REL0", "REL1"])
        XCTAssertFalse(
            report.entries.contains { $0.code == "unknown.element" && $0.part == "Contents/header.xml" },
            "the header is not read as a body part: \(report.entries.map(\.message))"
        )
        XCTAssertFalse(document.fonts.isEmpty, "the header is still read as the header")
    }

    /// The same package, but the spine names the header with a path that is
    /// relative to the root of the package. It is the same header, so the
    /// read is the same.
    func testTheHeaderIsNotABodySectionWhateverTheHrefSays() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(bodyText("REL0").utf8))
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                """
                <opf:item id="header" href="Contents/header.xml" media-type="application/xml"/>
                <opf:item id="section0" href="section0.xml" media-type="application/xml"/>
                """,
                """
                <opf:itemref idref="header"/>
                <opf:itemref idref="section0"/>
                """
            ).utf8)
        )
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 1)
        XCTAssertEqual(sectionTexts(document), ["REL0"])
    }

    /// A spine that names the header under an identifier of its own, and a
    /// part that is not the header, keeps its body part.
    func testASpineThatNamesTheHeaderByItsIdentifierKeepsTheBodyParts() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(bodyText("REL0").utf8))
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                """
                <opf:item id="head0" href="Contents/header.xml" media-type="application/xml"/>
                <opf:item id="body" href="section0.xml" media-type="application/xml"/>
                """,
                """
                <opf:itemref idref="head0"/>
                <opf:itemref idref="body"/>
                """
            ).utf8)
        )
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 1)
        XCTAssertEqual(sectionTexts(document), ["REL0"])
    }

    // MARK: - Helpers

    /// A body part with one paragraph that carries `text`.
    private func bodyText(_ text: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" \
        xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph">
          <hp:p paraPrIDRef="0" styleIDRef="0">
            <hp:run charPrIDRef="0"><hp:t>\(text)</hp:t></hp:run>
          </hp:p>
        </hs:sec>
        """
    }

    /// A manifest part with the given items and spine.
    private func manifest(_ items: String, _ spine: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <opf:package xmlns:opf="http://www.idpf.org/2007/opf/" version="" unique-identifier="">
          <opf:manifest>\(items)</opf:manifest>
          <opf:spine>\(spine)</opf:spine>
        </opf:package>
        """
    }

    /// The text of every paragraph of every section.
    private func sectionTexts(_ document: Document) -> [String] {
        var result: [String] = []
        for section in document.sections {
            for block in section.blocks {
                guard case .paragraph(let paragraph) = block else { continue }
                var text = ""
                for inline in paragraph.inlines {
                    if case .text(let run) = inline { text += run.text }
                }
                result.append(text)
            }
        }
        return result
    }
}
