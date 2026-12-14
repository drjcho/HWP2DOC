// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import ImageIO
import XCTest
@testable import HwpxKit

/// Loads the synthetic fixtures and reads them. Section 15.
enum FixtureLoader {
    /// The bytes of a PNG of one pixel, so a writer that decodes an image
    /// has bytes it can decode.
    ///
    /// The picture of the fixture `picture-equation.xml` names the binary
    /// item `image1`, so a test that reads that fixture gives the package
    /// that item, or the reader reports the picture as a loss.
    static let pngBytes = Data([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53,
        0xDE, 0x00, 0x00, 0x00, 0x0C, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
        0x00, 0x03, 0x01, 0x01, 0x00, 0xC9, 0xFE, 0x92,
        0xEF, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E,
        0x44, 0xAE, 0x42, 0x60, 0x82,
    ])

    /// The bytes of a JPEG of one pixel.
    ///
    /// The bytes are made from the PNG above, because the transcoder reads
    /// the type of an image from its bytes and a name of a file is not a
    /// type. A JPEG that is only a signature is not an image the system
    /// can read, so the test would prove nothing.
    static func jpegBytes() -> Data? {
        guard let source = CGImageSourceCreateWithData(pngBytes as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            out as CFMutableData,
            "public.jpeg" as CFString,
            1,
            nil
        ) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }

    /// The folder the fixture parts live in.
    static var partsFolder: URL {
        // The tests run from the package root, so the folder is one level
        // below it.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
        return root.appendingPathComponent("Tests/Fixtures/parts")
    }

    /// The bytes of a fixture part.
    static func part(_ name: String) throws -> Data {
        try Data(contentsOf: partsFolder.appendingPathComponent(name))
    }

    /// The text of a fixture part.
    static func text(_ name: String) throws -> String {
        String(decoding: try part(name), as: UTF8.self)
    }

    /// The root of the package.
    static var root: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .path
    }

    /// Builds a package from the header fixture and one body fixture.
    static func package(body: String, images: [String: Data] = [:]) throws -> Data {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(body.utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        for (name, data) in images {
            try writer.addEntry(name: "BinData/\(name).bin", data: data)
        }
        return writer.build()
    }

    /// Builds a package from the header fixture and one body fixture on disk.
    static func package(bodyPart name: String, images: [String: Data] = [:]) throws -> Data {
        try package(body: try text(name), images: images)
    }

    /// Builds a package from the header fixture, one body fixture and the
    /// header and the footer the body names.
    ///
    /// The fixture that names a header and a footer needs the parts it
    /// names, or the reader reports the missing part and the section has no
    /// header.
    static func packageWithHeaderAndFooter(bodyPart name: String) throws -> Data {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try part(name))
        try writer.addEntry(name: "Contents/header0.xml", data: try part("header0.xml"))
        try writer.addEntry(name: "Contents/footer0.xml", data: try part("footer0.xml"))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        return writer.build()
    }
}

final class ReaderTests: XCTestCase {
    // MARK: - Basic reading

    func testReadsTheBasicFixture() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(report.counts.runs, 6)
        XCTAssertEqual(report.counts.characters, 38)
        XCTAssertEqual(report.counts.tables, 0)
        XCTAssertEqual(report.counts.pictures, 0)
        XCTAssertEqual(report.entries(of: .warning).count, 0, "the fixture has no unknown element")
        XCTAssertEqual(document.sections.count, 1)
    }

    func testEmptyRunKeepsItsParagraph() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        // The fourth paragraph holds a run with a single space.
        let paragraphs = document.sections[0].blocks.compactMap { block -> Paragraph? in
            if case .paragraph(let paragraph) = block { return paragraph }
            return nil
        }
        XCTAssertEqual(paragraphs.count, 4)
        XCTAssertEqual(paragraphs[3].inlines.count, 1)
    }

    func testTabAndLineBreakAreRead() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let paragraphs = document.sections[0].blocks.compactMap { block -> Paragraph? in
            if case .paragraph(let paragraph) = block { return paragraph }
            return nil
        }
        XCTAssertTrue(paragraphs[1].inlines.contains(.tab))
        XCTAssertTrue(paragraphs[2].inlines.contains(.lineBreak))
    }

    func testLineSegmentsAreRead() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let paragraphs = document.sections[0].blocks.compactMap { block -> Paragraph? in
            if case .paragraph(let paragraph) = block { return paragraph }
            return nil
        }
        XCTAssertEqual(paragraphs[0].lineSegments.count, 1)
        XCTAssertEqual(paragraphs[1].lineSegments.count, 2)
        XCTAssertEqual(paragraphs[1].lineSegments[1].textPos, 9)
    }

    // MARK: - Highlights and character properties

    func testHighlightIsRead() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "highlight.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.highlights, 2, "the mark pen and the shaded character properties")
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(report.counts.runs, 6)
        XCTAssertEqual(report.counts.characters, 40)
    }

    func testBoldAndItalicComeFromTheCharacterProperties() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "highlight.xml"),
            report: &report
        )
        let boldRun = document.sections[0].blocks
            .compactMap { block -> Run? in
                guard case .paragraph(let paragraph) = block else { return nil }
                for inline in paragraph.inlines {
                    if case .text(let run) = inline, run.charProps.bold { return run }
                }
                return nil
            }
            .first
        XCTAssertNotNil(boldRun, "the bold run must carry the bold flag")
        XCTAssertEqual(boldRun?.charProps.textColor, 0xFF0000)
    }

    // MARK: - Tables

    func testMergedCellsInBothDirections() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-merged.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.tables, 1)
        XCTAssertEqual(report.counts.cells, 4)
        XCTAssertEqual(report.counts.mergedCells, 2, "one horizontal merge and one vertical merge")
        XCTAssertEqual(report.counts.paragraphs, 6)
        XCTAssertEqual(report.counts.characters, 20)
    }

    func testTableWiderThanTwentyColumns() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-wide.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.tables, 1)
        XCTAssertEqual(report.counts.cells, 63, "three rows of twenty one columns")
        XCTAssertEqual(report.counts.mergedCells, 0)
        XCTAssertEqual(report.counts.paragraphs, 64)
        XCTAssertEqual(report.counts.characters, 285)
    }

    func testTableSpanningPages() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-pagebreak.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.tables, 1)
        XCTAssertEqual(report.counts.cells, 2)
        XCTAssertEqual(report.counts.paragraphs, 3)
    }

    func testNestedTable() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-nested.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.tables, 2, "the inner table and the outer one")
        XCTAssertEqual(report.counts.cells, 2)
        XCTAssertEqual(report.counts.characters, 2, "the two nested cells")
        XCTAssertEqual(report.counts.paragraphs, 3)
    }

    // MARK: - Captions

    func testCaptionsTopAndBottom() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "caption.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.tables, 1)
        XCTAssertEqual(report.counts.characters, 24, "both captions and the cell text")
        let table = document.sections[0].blocks.compactMap { block -> Table? in
            if case .paragraph(let paragraph) = block {
                for inline in paragraph.inlines {
                    if case .table(let table) = inline { return table }
                }
            }
            return nil
        }.first
        XCTAssertNotNil(table?.caption)
        XCTAssertEqual(table?.caption?.position, .bottom)
        XCTAssertEqual(table?.captions.count, 2, "a caption above and a caption below")
        XCTAssertEqual(table?.captions[.top]?.count, 1)
        XCTAssertEqual(table?.captions[.bottom]?.count, 1)
    }

    // MARK: - Memo, hyperlink, picture, equation

    func testMemoField() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "memo.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.memos, 1)
        XCTAssertEqual(report.counts.paragraphs, 2, "the paragraph and the paragraph of the memo")
        XCTAssertEqual(report.counts.characters, 18)
        let memo = document.sections[0].blocks.compactMap { block -> Memo? in
            guard case .paragraph(let paragraph) = block else { return nil }
            for inline in paragraph.inlines {
                if case .memo(let memo) = inline { return memo }
            }
            return nil
        }.first
        XCTAssertEqual(memo?.author, "작성자")
        XCTAssertEqual(memo?.date, "2026-01-01")
        XCTAssertEqual(memo?.time, "09:00")
    }

    func testHyperlink() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "hyperlink.xml"),
            report: &report
        )
        let link = document.sections[0].blocks.compactMap { block -> Hyperlink? in
            guard case .paragraph(let paragraph) = block else { return nil }
            for inline in paragraph.inlines {
                if case .hyperlink(let link) = inline { return link }
            }
            return nil
        }.first
        XCTAssertEqual(link?.url, "https://example.invalid/report")
        XCTAssertEqual(link?.text, "예시 링크")
    }

    func testPictureAndEquation() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(
                bodyPart: "picture-equation.xml",
                images: ["image1": Data([0x42, 0x4D, 0x00, 0x00])]
            ),
            report: &report
        )
        XCTAssertEqual(report.counts.pictures, 1)
        XCTAssertEqual(report.counts.paragraphs, 2, "the picture paragraph and the equation paragraph")
        XCTAssertEqual(document.binaries.count, 1)
        XCTAssertEqual(document.binaries["image1"]?.mediaType, "application/octet-stream")
    }

    /// A mark pen can sit inside a text element and split its text. The
    /// highlight must cover only the text between the mark and the end mark.
    /// Confirmed on highlight-inside-text.xml.
    func testHighlightInsideTextSplitsTheRun() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "highlight-inside-text.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 2)
        XCTAssertEqual(report.counts.highlights, 2, "one mark pen in each paragraph")
        XCTAssertEqual(report.counts.characters, 10, "강조가운데바깥 is seven and 앞한뒤 is three")

        let runs = document.sections[0].blocks.compactMap { block -> [Run]? in
            guard case .paragraph(let paragraph) = block else { return nil }
            return paragraph.inlines.compactMap { inline in
                if case .text(let run) = inline { return run }
                return nil
            }
        }
        XCTAssertEqual(runs[0].count, 3, "the text is split at the mark pen")
        XCTAssertEqual(runs[0][0].text, "강조")
        XCTAssertNil(runs[0][0].charProps.shadeColor)
        XCTAssertEqual(runs[0][1].text, "가운데")
        XCTAssertEqual(runs[0][1].charProps.shadeColor, 0xFFFF00)
        XCTAssertEqual(runs[0][2].text, "바깥")
        XCTAssertNil(runs[0][2].charProps.shadeColor)
    }

    /// An empty run and an empty text are common. The paragraph must survive.
    /// Confirmed on empty-runs.xml.
    func testEmptyRunsKeepTheirParagraph() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "empty-runs.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 3, "every paragraph survives")
        XCTAssertEqual(report.counts.runs, 1, "only the run with the spaces has text")
        XCTAssertEqual(report.counts.characters, 3)
    }

    /// The header and the footer of a section live in their own parts, which
    /// the section properties name. Confirmed on notes-and-header-footer.xml.
    func testHeaderAndFooterAreRead() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(
            name: "Contents/section0.xml",
            data: try FixtureLoader.part("notes-and-header-footer.xml")
        )
        try writer.addEntry(name: "Contents/header0.xml", data: try FixtureLoader.part("header0.xml"))
        try writer.addEntry(name: "Contents/footer0.xml", data: try FixtureLoader.part("footer0.xml"))

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        let section = document.sections[0]
        XCTAssertEqual(section.headers.count, 1)
        XCTAssertEqual(section.footers.count, 1)
        XCTAssertEqual(section.headers[0].paragraphs.first?.plainText, "머리말 부분입니다.")
        XCTAssertEqual(section.footers[0].paragraphs.first?.plainText, "꼬리말 부분입니다.")
    }

    /// A footnote and an endnote are inlines of a paragraph. Confirmed on
    /// notes-and-header-footer.xml.
    func testFootnoteAndEndnoteAreRead() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(
            name: "Contents/section0.xml",
            data: try FixtureLoader.part("notes-and-header-footer.xml")
        )
        try writer.addEntry(name: "Contents/header0.xml", data: try FixtureLoader.part("header0.xml"))
        try writer.addEntry(name: "Contents/footer0.xml", data: try FixtureLoader.part("footer0.xml"))

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        let paragraph = document.sections[0].blocks.compactMap { block -> Paragraph? in
            if case .paragraph(let paragraph) = block { return paragraph }
            return nil
        }.first
        let footnote = paragraph?.inlines.compactMap { inline -> Footnote? in
            if case .footnote(let footnote) = inline { return footnote }
            return nil
        }.first
        let endnote = paragraph?.inlines.compactMap { inline -> Endnote? in
            if case .endnote(let endnote) = inline { return endnote }
            return nil
        }.first
        XCTAssertEqual(footnote?.number, 1)
        XCTAssertEqual(footnote?.text, "각주 내용입니다.")
        XCTAssertEqual(endnote?.number, 1)
        XCTAssertEqual(endnote?.text, "미주 내용입니다.")
    }

    /// Two sections are two body parts. Confirmed on two-sections.xml.
    func testTwoSectionsAreRead() throws {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try FixtureLoader.part("header.xml"))
        try writer.addEntry(name: "Contents/section0.xml", data: try FixtureLoader.part("basic.xml"))
        try writer.addEntry(
            name: "Contents/section1.xml",
            data: try FixtureLoader.part("notes-and-header-footer.xml")
        )
        try writer.addEntry(name: "Contents/header0.xml", data: try FixtureLoader.part("header0.xml"))
        try writer.addEntry(name: "Contents/footer0.xml", data: try FixtureLoader.part("footer0.xml"))

        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        XCTAssertEqual(document.sections.count, 2)
        XCTAssertEqual(document.sections[0].blocks.count, 4)
        XCTAssertEqual(document.sections[1].headers.count, 1)
    }

    /// The character properties carry seven values for each script: the font,
    /// the character width, the letter spacing, the relative size and the
    /// offset. Confirmed on header.xml, whose character property 1 names
    /// different fonts and different ratios for the scripts.
    func testCharacterPropertiesArePerScript() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let props = document.charProps[1]
        XCTAssertNotNil(props)
        XCTAssertEqual(props?.fonts[.hangul], "1", "the hangul font reference")
        XCTAssertEqual(props?.fonts[.latin], "2", "the latin font reference")
        XCTAssertEqual(props?.fonts[.other], "3", "the other font reference")
        XCTAssertEqual(props?.ratios[.hangul], 110, "the character width")
        XCTAssertEqual(props?.spacings[.hangul], 5, "the letter spacing")
        XCTAssertEqual(props?.relativeSizes[.hangul], 100)
        XCTAssertTrue(props?.bold ?? false)
        XCTAssertEqual(props?.underlineType, "BOTTOM")
        XCTAssertEqual(props?.textColor, 0xFF0000)
        XCTAssertEqual(props?.shadeColor, 0xFFFF00)
    }

    /// The fonts of the header are looked up per script. Confirmed on
    /// header.xml, which names a Hangul face, a Latin face and a face for the
    /// other scripts.
    func testFontsAreReadPerScript() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        XCTAssertEqual(document.fonts[.hangul]?[1]?.name, "함초롬")
        XCTAssertEqual(document.fonts[.latin]?[2]?.name, "Arial")
        XCTAssertEqual(document.fonts[.other]?[3]?.name, "Times New Roman")
    }

}
