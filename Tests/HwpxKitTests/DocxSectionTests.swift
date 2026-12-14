// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The sections of the DOCX writer. Section 7.
final class DocxSectionTests: XCTestCase {
    /// A document with two sections.
    func twoSections() -> Document {
        let first = Section(blocks: [
            .paragraph(Paragraph(inlines: [.text(Run(text: "first section"))])),
        ])
        let second = Section(blocks: [
            .paragraph(Paragraph(inlines: [.text(Run(text: "second section"))])),
        ])
        return Document(sections: [first, second])
    }

    /// The break of a section that is not the last one goes into the
    /// properties of the last paragraph of that section.
    func testTheSectionBreakIsInTheLastParagraphOfItsSection() throws {
        let package = DocxWriter(document: twoSections()).write()
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        // The first paragraph carries the section break.
        guard let firstParagraph = xml.range(of: "<w:p>") else {
            return XCTFail("the document has no paragraph")
        }
        let firstParagraphEnd = xml.range(of: "</w:p>", range: firstParagraph.upperBound..<xml.endIndex)
        guard let firstParagraphEnd else {
            return XCTFail("the first paragraph is not closed")
        }
        let first = String(xml[firstParagraph.lowerBound..<firstParagraphEnd.upperBound])
        XCTAssertTrue(first.contains("<w:sectPr>"), "the first paragraph carries the break")
        // The break is inside the properties of the paragraph.
        let propertiesStart = first.range(of: "<w:pPr>")
        XCTAssertNotNil(propertiesStart, "the paragraph has properties")
        if let propertiesStart {
            let properties = String(first[propertiesStart.lowerBound...])
            XCTAssertTrue(properties.contains("<w:sectPr>"), "the break is in the properties")
        }
        // The last section ends with a section properties that is the last
        // child of the body.
        guard let lastSectPr = xml.range(of: "<w:sectPr", options: .backwards) else {
            return XCTFail("the document has no section properties")
        }
        let tail = String(xml[lastSectPr.lowerBound...])
        XCTAssertTrue(tail.hasSuffix("</w:sectPr></w:body></w:document>"), "the last section ends the body")
    }

    /// The number of paragraphs of the document must not change because of
    /// the section break.
    func testTheSectionBreakAddsNoParagraph() throws {
        let document = twoSections()
        let result = DocxWriter(document: document).writeWithCounts()
        XCTAssertEqual(result.counts.paragraphs, 2, "two paragraphs, no paragraph for the break")
        let validity = try DocxValidator.validate(try result.package.build())
        XCTAssertEqual(validity.recount.paragraphs, 2, "the package holds two paragraphs")
    }

    /// The package must hold as many sections as the document.
    ///
    /// A reader that counts a section too many writes a page break that
    /// should not be there, and the count of the sections is what says so.
    func testThePackageHoldsAsManySectionsAsTheDocument() throws {
        let document = twoSections()
        let result = DocxWriter(document: document).writeWithCounts()
        let validity = try DocxValidator.validate(try result.package.build())
        XCTAssertEqual(validity.recount.sections, document.sections.count, "two sections")
    }
}
