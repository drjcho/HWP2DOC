// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The validity check of the DOCX writer against a damaged package.
final class DocxValidatorTests: XCTestCase {
    /// A package whose row does not reach every column of the grid must be
    /// reported.
    func testARowThatDoesNotReachTheGridIsReported() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-wide.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        // Take the first row of the table and cut one cell out of it.
        let text = String(decoding: body, as: UTF8.self)
        guard let rowStart = text.range(of: "<w:tr>") else {
            return XCTFail("the fixture has no row")
        }
        guard let cellStart = text.range(of: "<w:tc>", range: rowStart.upperBound..<text.endIndex) else {
            return XCTFail("the fixture has no cell")
        }
        guard let cellEnd = text.range(of: "</w:tc>", range: cellStart.upperBound..<text.endIndex) else {
            return XCTFail("the fixture has no closed cell")
        }
        let damaged = String(text[..<cellStart.lowerBound]) + String(text[cellEnd.upperBound...])
        var parts = package.parts
        parts[parts.firstIndex { $0.name == DocxPartNames.document }!].data = Data(damaged.utf8)
        let validity = try DocxValidator.validate(try DocxPackage(parts: parts).build())
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "table.rowDoesNotReachTheGrid" },
            "the row that does not reach the grid must be named"
        )
    }

    /// A cell without a paragraph must be reported, because Word rejects
    /// such a cell.
    func testACellWithoutAParagraphIsReported() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-merged.xml"),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        let body = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let text = String(decoding: body, as: UTF8.self)
        // Take the paragraph out of the first cell, so the cell holds
        // nothing and Word would reject it.
        guard let cellStart = text.range(of: "<w:tc>"),
              let cellEnd = text.range(of: "</w:tc>", range: cellStart.upperBound..<text.endIndex) else {
            return XCTFail("the fixture has no cell")
        }
        let cell = String(text[cellStart.lowerBound..<cellEnd.upperBound])
        // The cell may hold more than one paragraph, so every one of them
        // goes.
        var withoutParagraph = cell
        while let paragraphStart = withoutParagraph.range(of: "<w:p>"),
              let paragraphEnd = withoutParagraph.range(of: "</w:p>", range: paragraphStart.upperBound..<withoutParagraph.endIndex) {
            withoutParagraph = String(withoutParagraph[..<paragraphStart.lowerBound])
                + String(withoutParagraph[paragraphEnd.upperBound...])
        }
        guard withoutParagraph != cell else {
            return XCTFail("the cell has no paragraph")
        }
        let damaged = String(text[..<cellStart.lowerBound]) + withoutParagraph
            + String(text[cellEnd.upperBound...])
        var parts = package.parts
        parts[parts.firstIndex { $0.name == DocxPartNames.document }!].data = Data(damaged.utf8)
        let validity = try DocxValidator.validate(try DocxPackage(parts: parts).build())
        XCTAssertTrue(
            validity.problems.contains { $0.code == "table.cellWithoutParagraph" },
            "the cell without a paragraph must be named"
        )
    }
}

/// The headers and the footers of the DOCX writer. Section 7.
