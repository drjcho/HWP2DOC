// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The conversion report of section 6.4.
final class ReportTests: XCTestCase {
    func testCountsAreFilledByTheReader() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 4)
        XCTAssertEqual(report.counts.runs, 6)
        XCTAssertEqual(report.counts.characters, 38)
        XCTAssertEqual(report.counts.tables, 0)
        XCTAssertEqual(report.counts.cells, 0)
        XCTAssertEqual(report.counts.mergedCells, 0)
        XCTAssertEqual(report.counts.pictures, 0)
        XCTAssertEqual(report.counts.memos, 0)
        XCTAssertEqual(report.counts.highlights, 0)
    }

    /// The self check: the reader counts and the writer counts must match, and
    /// a mismatch is itself a loss entry.
    func testMatchingCountsProduceNoLoss() {
        var report = ConversionReport(
            counts: ConversionReport.Counts(paragraphs: 4, runs: 6, characters: 38),
            writtenCounts: ConversionReport.Counts(paragraphs: 4, runs: 6, characters: 38)
        )
        let losses = report.checkCounts()
        XCTAssertTrue(losses.isEmpty)
        XCTAssertTrue(report.isClean)
    }

    func testMismatchedCountsAreALoss() {
        var report = ConversionReport(
            counts: ConversionReport.Counts(paragraphs: 4, characters: 38),
            writtenCounts: ConversionReport.Counts(paragraphs: 4, characters: 30)
        )
        let losses = report.checkCounts()
        XCTAssertEqual(losses.count, 1)
        XCTAssertEqual(losses[0].severity, .loss)
        XCTAssertEqual(losses[0].code, "counts.mismatch.characters")
        XCTAssertEqual(losses[0].count, 8)
        XCTAssertFalse(report.isClean)
    }

    func testNoWriterCountsMeansNoCheck() {
        var report = ConversionReport(counts: ConversionReport.Counts(paragraphs: 4))
        XCTAssertTrue(report.checkCounts().isEmpty)
    }

    func testSeverityOrdering() {
        XCTAssertLessThan(ConversionReport.Severity.info, ConversionReport.Severity.warning)
        XCTAssertLessThan(ConversionReport.Severity.warning, ConversionReport.Severity.loss)
    }

    func testPlainTextHasTheCountsAndTheEntries() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-element.xml"),
            report: &report
        )
        let text = report.plainText(details: true)
        XCTAssertTrue(text.contains("paragraphs: 2"))
        XCTAssertTrue(text.contains("[warning] unknown.element"))
        XCTAssertTrue(text.contains("Contents/section0.xml"))
    }

    /// The app shows the skipped markup as one line, not one line per kind.
    func testPlainTextSumsUpTheSkippedMarkup() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-element.xml"),
            report: &report
        )
        let text = report.plainText()
        XCTAssertTrue(text.contains("paragraphs: 2"))
        XCTAssertFalse(text.contains("unknown.element"), text)
        XCTAssertTrue(text.contains("kinds of markup"), text)
    }

    func testJSONHasTheCountsAndTheEntries() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-element.xml"),
            report: &report
        )
        let json = try report.json()
        XCTAssertTrue(json.contains("\"paragraphs\""))
        XCTAssertTrue(json.contains("\"unknown.element\""))
        XCTAssertTrue(json.contains("\"severity\" : \"warning\""))
    }
}
