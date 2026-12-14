// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The manifest of the package drives the section order and the image paths.
/// Section 5, rule 5, and section 6.2, step 5.
final class ManifestTests: XCTestCase {
    // MARK: - The spine gives the section order

    /// The reader reads the sections in the order the spine gives them, not
    /// in the order their file names sort.
    func testTheSpineGivesTheSectionOrder() throws {
        let count = 11
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        var manifestItems = ""
        var spineItems = ""
        for index in 0..<count {
            // The parts are named so that the file names sort in another
            // order than the spine: section0, section1, section10, section2.
            let name = index == 10 ? "Contents/section10.xml" : "Contents/section\(index).xml"
            try writer.addEntry(name: name, data: Data(bodyText("S\(index)").utf8))
            manifestItems += "<opf:item id=\"s\(index)\" href=\"section\(index).xml\" media-type=\"application/xml\"/>"
            spineItems += "<opf:itemref idref=\"s\(index)\"/>"
        }
        try writer.addEntry(name: PackageManifest.partPath, data: Data(manifest(manifestItems, spineItems).utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 11)
        XCTAssertEqual(sectionTexts(document), (0..<count).map { "S\($0)" })
    }

    /// A part the spine names is read, whatever the file is called.
    func testASpineNamedPartIsRead() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/chapter_b.xml", data: Data(bodyText("from b").utf8))
        try writer.addEntry(name: "Contents/chapter_a.xml", data: Data(bodyText("from a").utf8))
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                "<opf:item id=\"b\" href=\"chapter_b.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"a\" href=\"chapter_a.xml\" media-type=\"application/xml\"/>",
                "<opf:itemref idref=\"b\"/>"
            ).utf8)
        )
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(document.sections.count, 1)
        XCTAssertEqual(sectionTexts(document), ["from b"])
    }

    /// A package with no body part is a fatal error, not an empty document.
    func testAPackageWithNoSectionFails() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        XCTAssertThrowsError(try HwpxPackage.read(data: writer.build(), report: &report)) { error in
            XCTAssertEqual(error as? HwpxError, .missingSection)
        }
    }

    // MARK: - The manifest gives the image paths

    /// A picture names its image with `hc:img@binaryItemIDRef`. The reader
    /// resolves the identifier through the manifest and keeps it.
    func testTheBinaryItemRefResolvesThroughTheManifest() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(
            name: "Contents/section0.xml",
            data: try FixtureLoader.part("picture-ref.xml")
        )
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                "<opf:item id=\"section0\" href=\"section0.xml\" media-type=\"application/xml\"/>"
                    + "<opf:item id=\"image1\" href=\"BinData/image1.bmp\" media-type=\"image/bmp\" isEmbeded=\"1\"/>",
                "<opf:itemref idref=\"section0\"/>"
            ).utf8)
        )
        try writer.addEntry(name: "BinData/image1.bmp", data: Data([0x42, 0x4D, 0x00, 0x00]))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)

        XCTAssertEqual(report.counts.pictures, 1)
        XCTAssertEqual(document.binaries["image1"]?.path, "BinData/image1.bmp")
        XCTAssertEqual(document.binaries["image1"]?.mediaType, "image/bmp")
        XCTAssertEqual(pictureBinaryIDs(document), ["image1"])
        XCTAssertFalse(
            report.entries.contains { $0.code == "unknown.element" },
            "the hc:img element is known"
        )
        XCTAssertFalse(
            report.entries.contains { $0.code == "unknown.attribute" },
            "the binaryItemIDRef attribute of hc:img is known"
        )
    }

    /// A picture whose image the package does not hold is named in the
    /// report.
    func testAMissingImageIsNamedInTheReport() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(
            name: "Contents/section0.xml",
            data: try FixtureLoader.part("picture-ref.xml")
        )
        try writer.addEntry(
            name: PackageManifest.partPath,
            data: Data(manifest(
                "<opf:item id=\"section0\" href=\"section0.xml\" media-type=\"application/xml\"/>",
                "<opf:itemref idref=\"section0\"/>"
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
        XCTAssertTrue(
            entry?.message.contains("image1") == true,
            "the entry names the image: \(entry?.message ?? "")"
        )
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

    /// The identifiers of the images the pictures of the document name.
    private func pictureBinaryIDs(_ document: Document) -> [String] {
        var result: [String] = []
        for section in document.sections {
            for block in section.blocks {
                guard case .paragraph(let paragraph) = block else { continue }
                for inline in paragraph.inlines {
                    guard case .picture(let picture) = inline else { continue }
                    result.append(picture.binaryID)
                }
            }
        }
        return result
    }
}
