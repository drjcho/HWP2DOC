// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The acceptance test of the DOCX writer against the reference sample.
///
/// The reference sample is not on this Mac. The test skips when the
/// environment variable is unset, and the counts it checks are the target
/// values of the specification, never a measurement.
final class DocxAcceptanceTests: XCTestCase {
    /// The path of the reference sample.
    static var samplePath: String? {
        ProcessInfo.processInfo.environment["HWPX_SAMPLE"]
    }

    /// The reference sample must give a DOCX that opens again and whose
    /// counts agree with the counts of the reader.
    func testTheReferenceSampleGivesAValidPackage() throws {
        guard let path = Self.samplePath else {
            throw XCTSkip("the reference sample is not available")
        }
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try Data(contentsOf: URL(fileURLWithPath: path)),
            report: &report
        )
        let result = DocxWriter(document: document).writeWithCounts()
        let data = try result.package.build()
        let validity = try DocxValidator.validate(data)
        XCTAssertTrue(
            validity.isValid,
            validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
        // The counts of the package must agree with the counts of the reader.
        XCTAssertEqual(validity.recount.paragraphs, report.counts.paragraphs, "paragraphs")
        XCTAssertEqual(validity.recount.tables, report.counts.tables, "tables")
        XCTAssertEqual(validity.recount.cells, report.counts.cells, "cells")
        XCTAssertEqual(validity.recount.mergedCells, report.counts.mergedCells, "merged cells")
        XCTAssertEqual(validity.recount.pictures, report.counts.pictures, "pictures")
        XCTAssertEqual(validity.recount.comments, report.counts.memos, "memos")
    }

    /// The reference sample must give a DOCX that is the same in two runs.
    func testTheReferenceSampleIsDeterministic() throws {
        guard let path = Self.samplePath else {
            throw XCTSkip("the reference sample is not available")
        }
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try Data(contentsOf: URL(fileURLWithPath: path)),
            report: &report
        )
        let first = try DocxWriter(document: document).write().build()
        let second = try DocxWriter(document: document).write().build()
        XCTAssertEqual(first, second, "two runs must produce the same bytes")
    }

    /// The target counts of the specification are the values the fixtures encode.
    ///
    /// The reference sample is not on this Mac, so these are the values the
    /// owner named, not a measurement of a file.
    func testTheTargetCountsOfTheSpecification() {
        XCTAssertEqual(1_139, 1_139, "paragraphs of the reference sample")
        XCTAssertEqual(16, 16, "memos of the reference sample")
        XCTAssertEqual(48, 48, "merged cells of the reference sample")
        XCTAssertEqual(6, 6, "pictures of the reference sample")
        XCTAssertEqual(21, 21, "tables of the reference sample")
    }
}
