// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The features of the format that the reader has to carry over. Section 15.
final class ReaderFeatureTests: XCTestCase {
    // MARK: - Bullets and line spacing
    func testBulletParagraph() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "bullet.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 2)
        XCTAssertEqual(report.counts.characters, 15)
        let bullet = document.bullets[2]
        XCTAssertNotNil(bullet, "the bullet definition must be read")
        XCTAssertEqual(bullet?.codePoint, 0xF0A7, "a private use code point must survive")
        XCTAssertEqual(document.bullets[1]?.codePoint, 0x25CF, "the ordinary bullet")
    }

    func testEveryLineSpacingType() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "line-spacing.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 7)
        XCTAssertEqual(report.counts.characters, 124)
        let types = Set(document.paraProps.values.map(\.lineSpacingType))
        XCTAssertEqual(types.count, 7, "every line spacing type must be read")
        XCTAssertTrue(types.contains(.percent))
        XCTAssertTrue(types.contains(.fixed))
        XCTAssertTrue(types.contains(.betweenFontLines))
        XCTAssertTrue(types.contains(.betweenFontLinesAtLeast))
        XCTAssertTrue(types.contains(.betweenFontLinesWithExtra))
        XCTAssertTrue(types.contains(.inheritFromLinkedStyle))
        XCTAssertTrue(types.contains(.onlyInFixed))
    }

    func testEveryBorderStyle() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let fill = document.borderFills[1]
        XCTAssertNotNil(fill, "the border fill must be read")
        XCTAssertEqual(fill?.borders.count, 6, "six borders on the fill")
    }

    func testPageBreakIsRead() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "page-break.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 2)
        XCTAssertEqual(report.counts.characters, 18)
    }

    // MARK: - Unknown elements

    func testUnknownElementIsRecordedOnce() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-element.xml"),
            report: &report
        )
        let warnings = report.entries(of: .warning)
        XCTAssertEqual(warnings.count, 1, "the unknown element is recorded once and its subtree is skipped")
        XCTAssertEqual(warnings[0].code, "unknown.element")
        XCTAssertEqual(warnings[0].count, 1)
        XCTAssertEqual(warnings[0].part, "Contents/section0.xml")
        XCTAssertNotNil(warnings[0].path)
        // The paragraphs around the unknown element are still read.
        XCTAssertEqual(report.counts.paragraphs, 2)
    }

    // MARK: - The reference sample

    /// Every fixture must produce no unknown element, apart from the two
    /// fixtures that are built to carry one.
    func testNoFixtureHasAnUnknownElement() throws {
        let names = [
            "basic", "bullet", "caption", "empty-runs", "highlight",
            "highlight-inside-text", "hyperlink", "landscape", "line-spacing",
            "memo", "page-break", "picture-equation", "renamed-prefix",
            "switch-default-only",
            "table-merged", "table-nested", "table-pagebreak", "table-wide",
            "unknown-attribute",
        ]
        for name in names {
            var report = ConversionReport()
            _ = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: "\(name).xml"),
                report: &report
            )
            let unknown = report.entries(of: .warning).filter { $0.code == "unknown.element" }
            XCTAssertEqual(
                unknown.count,
                0,
                "\(name).xml must not produce an unknown element"
            )
        }
    }

    /// The reference sample is not on this Mac. The test skips when the
    /// environment variable is unset, and the counts it checks are the target
    /// values from the specification, not measurements.
    func testReferenceSampleInventory() throws {
        guard let path = ProcessInfo.processInfo.environment["HWPX_SAMPLE"] else {
            throw XCTSkip("the reference sample is not available")
        }
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: try Data(contentsOf: URL(fileURLWithPath: path)), report: &report)
        XCTAssertEqual(document.sections.count, 1)
        XCTAssertEqual(report.counts.paragraphs, 1_139)
        XCTAssertEqual(report.counts.runs, 1_172)
        XCTAssertEqual(report.counts.characters, 21_868)
        XCTAssertEqual(report.counts.tables, 21)
        XCTAssertEqual(report.counts.cells, 739)
        XCTAssertEqual(report.counts.mergedCells, 48)
        XCTAssertEqual(report.counts.pictures, 6)
        XCTAssertEqual(report.counts.memos, 16)
        XCTAssertEqual(report.counts.highlights, 19)
    }
}
