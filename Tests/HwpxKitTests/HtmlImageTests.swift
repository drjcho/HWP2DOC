// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The images of the HTML writer. Section 8.
final class HtmlImageTests: XCTestCase {
    /// A document with one picture that names a binary item.
    func documentWithPicture(binaryID: String, binaryKey: String) -> Document {
        var document = Document()
        document.binaries[binaryKey] = BinaryItem(
            id: binaryKey,
            path: "BinData/\(binaryKey)",
            mediaType: "image/png",
            data: FixtureLoader.pngBytes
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

    func testThePictureIsEmbeddedAsADataURI() throws {
        var report = ConversionReport()
        let document = documentWithPicture(binaryID: "image1", binaryKey: "image1.png")
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(
            output.html.contains("src=\"data:image/png;base64,"),
            "the picture must travel inside the file as a data URI"
        )
        XCTAssertTrue(output.html.contains("<img "), "the picture must be an image")
    }

    func testTheBinaryIsFoundWithOrWithoutItsExtension() throws {
        // The picture names the item as the manifest names it, without the
        // extension the file carries.
        for (binaryID, binaryKey) in [("image1", "image1.png"), ("image1.png", "image1")] {
            var report = ConversionReport()
            let document = documentWithPicture(binaryID: binaryID, binaryKey: binaryKey)
            var writer = HtmlWriter()
            let output = writer.write(document, report: &report)
            XCTAssertTrue(
                output.html.contains("src=\"data:image/png;base64,"),
                "the binary \(binaryKey) must be found for the picture \(binaryID)"
            )
        }
    }

    func testAMissingImageBecomesAPlaceholder() throws {
        var report = ConversionReport()
        var document = Document()
        var picture = Picture(binaryID: "image9", width: .hwp(7200), height: .hwp(7200))
        picture.isAnchored = false
        var paragraph = Paragraph()
        paragraph.inlines = [.picture(picture)]
        var section = Section()
        section.blocks = [.paragraph(paragraph)]
        document.sections = [section]

        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(
            output.html.contains("picture-missing"),
            "a picture without bytes must become a placeholder"
        )
        XCTAssertFalse(
            output.html.contains("src="),
            "a picture without bytes must not point at anything"
        )
    }

    func testTheBytesAreBase64() throws {
        var report = ConversionReport()
        let document = documentWithPicture(binaryID: "image1", binaryKey: "image1.png")
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        let expected = FixtureLoader.pngBytes.base64EncodedString()
        XCTAssertTrue(
            output.html.contains(expected),
            "the bytes must be base64 in the data URI"
        )
    }
}
