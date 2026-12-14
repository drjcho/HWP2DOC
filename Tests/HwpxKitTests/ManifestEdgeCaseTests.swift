// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// Edge cases of the package manifest.
///
/// Each test builds a package with one edge case.
final class ManifestEdgeCaseTests: XCTestCase {
    /// The package `elevensections.hwpx`: eleven body parts, the spine in the
    /// order 0 to 10. The pre-fix tree read them in the order their file
    /// names sort: S0, S1, S10, S2, and so on.
    func testTheProbeReadsTheSectionsInSpineOrder() throws {
        var writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        var items = ""
        var spine = ""
        for index in 0..<11 {
            let name = index == 10 ? "Contents/section10.xml" : "Contents/section\(index).xml"
            try writer.addEntry(name: name, data: Data(body("S\(index)").utf8))
            items += "<opf:item id=\"s\(index)\" href=\"Contents/section\(index).xml\" media-type=\"application/xml\"/>"
            spine += "<opf:itemref idref=\"s\(index)\"/>"
        }
        try writer.addEntry(name: PackageManifest.partPath, data: Data(manifest(items, spine).utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 11)
        XCTAssertEqual(texts(document), (0..<11).map { "S\($0)" })
    }

    /// The package `spinenames.hwpx`: the spine names `chapter_b.xml` and
    /// `chapter_a.xml`. The pre-fix tree read `sections=0` with no error.
    func testTheProbeReadsTheSpineNamedParts() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/chapter_b.xml", data: Data(body("FIRST").utf8))
        try writer.addEntry(name: "Contents/chapter_a.xml", data: Data(body("SECOND").utf8))
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                "<opf:item id=\"s0\" href=\"Contents/chapter_b.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"s1\" href=\"Contents/chapter_a.xml\" media-type=\"application/xml\"/>",
                "<opf:itemref idref=\"s0\"/><opf:itemref idref=\"s1\"/>"
            ).utf8)
        )
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 2)
        XCTAssertEqual(texts(document), ["FIRST", "SECOND"])
    }

    /// The package `realimg.hwpx`: the package holds `hp:pic/hc:img` with
    /// `binaryItemIDRef="image1"`, and `BinData/image1.bmp` is listed in the
    /// manifest. The pre-fix tree gave `binaries=[]` and a warning that the
    /// `hc:img` element is unknown.
    func testTheProbeResolvesTheBinaryItemRef() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: try realImagePackage(), report: &report)

        XCTAssertEqual(report.counts.pictures, 1)
        XCTAssertEqual(document.binaries.keys.sorted(), ["image1"])
        XCTAssertEqual(document.binaries["image1"]?.path, "BinData/image1.bmp")
        XCTAssertEqual(document.binaries["image1"]?.mediaType, "image/bmp")
        XCTAssertEqual(
            report.entries.filter { $0.code == "unknown.element" }.count, 0,
            "the hc:img element is known"
        )
        XCTAssertEqual(
            report.entries.filter { $0.code == "unknown.attribute" }.count, 0,
            "the binaryItemIDRef attribute of hc:img is known"
        )
    }

    /// The package `missingimg.hwpx`: a picture names an image the package does not
    /// hold. The pre-fix tree gave only the warning that the `hc:img`
    /// element is unknown, and no entry for the missing image.
    func testTheProbeNamesTheMissingImage() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(pictureBody.utf8))
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                "<opf:item id=\"header\" href=\"Contents/header.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"section0\" href=\"Contents/section0.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"image1\" href=\"BinData/image1.bmp\" media-type=\"image/bmp\" isEmbeded=\"1\"/>",
                "<opf:itemref idref=\"header\"/><opf:itemref idref=\"section0\"/>"
            ).utf8)
        )
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(report.counts.pictures, 1)
        XCTAssertTrue(document.binaries.isEmpty)
        let entry = report.entries.first { $0.code == "image.missing" }
        XCTAssertNotNil(entry, "the report names the missing image")
        XCTAssertEqual(entry?.part, "image1")
        XCTAssertEqual(entry?.severity, .loss)
    }

    // MARK: - Helpers

    /// A body part with one paragraph that carries `text`.
    private func body(_ text: String) -> String {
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

    /// A body part with a picture that names the image `image1`.
    private var pictureBody: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" \
        xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph" \
        xmlns:hc="http://www.hancom.co.kr/hwpml/2011/core">
          <hp:p paraPrIDRef="0" styleIDRef="0">
            <hp:run charPrIDRef="0"><hp:pic><hc:img binaryItemIDRef="image1"/></hp:pic></hp:run>
          </hp:p>
        </hs:sec>
        """
    }

    /// A package that holds the image the picture names.
    private func realImagePackage() throws -> Data {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(pictureBody.utf8))
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                "<opf:item id=\"header\" href=\"Contents/header.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"section0\" href=\"Contents/section0.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"image1\" href=\"BinData/image1.bmp\" media-type=\"image/bmp\" isEmbeded=\"1\"/>",
                "<opf:itemref idref=\"header\"/><opf:itemref idref=\"section0\"/>"
            ).utf8)
        )
        try writer.addEntry(name: "BinData/image1.bmp", data: Data([0x42, 0x4D]) + Data(count: 60))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        return writer.build()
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
    private func texts(_ document: Document) -> [String] {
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
