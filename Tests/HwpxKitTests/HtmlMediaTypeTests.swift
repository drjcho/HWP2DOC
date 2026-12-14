// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The media type of an embedded image, and the character width and the
/// letter spacing of a run. Section 8.
final class HtmlMediaTypeTests: XCTestCase {
    // MARK: - The media type of the bytes

    /// The bytes of a PNG.
    ///
    /// The bytes are the ones of a real image, because the transcoder reads
    /// the type of an image from its bytes. A file of only a signature is
    /// not an image the system can read, so a test on it would prove
    /// nothing.
    static let pngBytes = FixtureLoader.pngBytes

    /// The bytes of a JPEG.
    static func jpegBytes() throws -> Data {
        try XCTUnwrap(FixtureLoader.jpegBytes(), "the JPEG could not be made")
    }

    /// A document with one picture that names a binary item.
    func documentWithPicture(binaryID: String, binaryKey: String, mediaType: String, data: Data) -> Document {
        var document = Document()
        document.binaries[binaryKey] = BinaryItem(
            id: binaryKey,
            path: "BinData/\(binaryKey)",
            mediaType: mediaType,
            data: data
        )
        var picture = Picture(binaryID: binaryID, width: .hwp(7200), height: .hwp(7200))
        picture.isAnchored = false
        var paragraph = Paragraph()
        paragraph.inlines = [.picture(picture)]
        var section = Section()
        section.blocks = [.paragraph(paragraph)]
        document.sections = [section]
        return document
    }

    func testAJPEGIsLabelledAsAJPEG() throws {
        var report = ConversionReport()
        let document = documentWithPicture(
            binaryID: "image1",
            binaryKey: "image1.jpg",
            mediaType: "image/jpeg",
            data: try Self.jpegBytes()
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(
            output.html.contains("src=\"data:image/jpeg;base64,"),
            "the bytes of a JPEG must be labelled image/jpeg"
        )
        XCTAssertFalse(
            output.html.contains("data:image/png"),
            "the bytes of a JPEG must not be labelled image/png"
        )
    }

    func testAPNGIsLabelledAsAPNG() throws {
        var report = ConversionReport()
        let document = documentWithPicture(
            binaryID: "image1",
            binaryKey: "image1.png",
            mediaType: "image/png",
            data: Self.pngBytes
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(
            output.html.contains("src=\"data:image/png;base64,"),
            "the bytes of a PNG must be labelled image/png"
        )
    }

    func testTheMediaTypeFollowsTheBytesAndNotTheName() throws {
        // The name of the file says PNG, the bytes say JPEG. The bytes are
        // what the file carries, so the label follows them.
        var report = ConversionReport()
        let document = documentWithPicture(
            binaryID: "image1",
            binaryKey: "image1.png",
            mediaType: "image/jpeg",
            data: try Self.jpegBytes()
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(
            output.html.contains("data:image/jpeg;base64,"),
            "the label must follow the bytes, not the name of the file"
        )
    }

    // MARK: - The character width and the letter spacing

    func testAJPEGInAPackageKeepsItsMediaType() throws {
        // The whole path: the reader reads the binary item, the writer
        // embeds it.
        let body = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph">
          <hp:p paraPrIDRef="0" styleIDRef="0">
            <hp:run charPrIDRef="0"><hp:t>사진</hp:t></hp:run>
            <hp:linesegarray>
              <hp:lineseg textPos="0" vertPos="0" vertSize="1000" textHeight="1000" baseline="850" spacing="0" horzPos="0" horzSize="0" flags="0"/>
            </hp:linesegarray>
          </hp:p>
          <hp:p paraPrIDRef="0" styleIDRef="0">
            <hp:pic img="image1.jpg" width="5102" height="5102" textWrap="around" relativeHeight="10"/>
          </hp:p>
        </hs:sec>
        """
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(body: body, images: ["image1.jpg": try Self.jpegBytes()]),
            report: &report
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(
            output.html.contains("src=\"data:image/jpeg;base64,"),
            "a JPEG read from a package must be labelled image/jpeg"
        )
    }

    func testTheCharacterWidthAndTheLetterSpacingReachTheHTML() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "character-width.xml"),
            report: &report
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)

        // The character properties of the fixture give the hangul script a
        // width of 110 percent and a spacing of 5 percent.
        XCTAssertTrue(
            output.html.contains("transform: scaleX(1.1)"),
            "a character width other than 100 percent must become a scale"
        )
        XCTAssertTrue(
            output.html.contains("letter-spacing: 0.05em"),
            "a letter spacing other than zero must become a letter spacing"
        )
        XCTAssertTrue(
            output.html.contains("display: inline-block"),
            "a scaled run must be an inline block"
        )
    }

    func testARunWithoutAWidthOrASpacingCarriesNeither() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "character-width.xml"),
            report: &report
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)

        // The second run of the fixture uses the character properties of
        // width 100 percent and no spacing, so it carries neither.
        let plain = "보통 글자"
        guard let range = output.html.range(of: plain) else {
            XCTFail("the fixture must be written")
            return
        }
        let element = output.html[output.html.startIndex..<range.lowerBound]
        let tag = element.split(separator: "<").last.map(String.init) ?? ""
        XCTAssertFalse(tag.contains("scaleX"), "a width of 100 percent must not be scaled")
        XCTAssertFalse(tag.contains("letter-spacing"), "no spacing must mean no letter spacing")
    }

    func testTheHighlightAndTheScaleShareOneStyleAttribute() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "character-width.xml"),
            report: &report
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)

        // The character properties of the fixture carry a shade colour, so
        // the run has a background colour and a scale. They belong in one
        // style attribute, not in two.
        let text = "넓은 글자"
        guard let range = output.html.range(of: text) else {
            XCTFail("the fixture must be written")
            return
        }
        let tag = output.html[output.html.startIndex..<range.lowerBound]
            .split(separator: "<")
            .last
            .map(String.init) ?? ""
        XCTAssertTrue(tag.hasPrefix("span "), "the run must be a span")
        XCTAssertEqual(
            tag.components(separatedBy: "style=").count,
            2,
            "an element carries one style attribute, not one per style"
        )
        XCTAssertTrue(
            tag.contains("background-color"),
            "the highlight keeps its background colour"
        )
        XCTAssertTrue(
            tag.contains("scaleX"),
            "a highlighted run keeps its character width"
        )
        XCTAssertTrue(
            tag.contains("letter-spacing"),
            "a highlighted run keeps its letter spacing"
        )
    }
}
