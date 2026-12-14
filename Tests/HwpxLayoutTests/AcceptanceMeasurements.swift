// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The acceptance measurements of section 14 and section 15.
///
/// The replay rate and the time a conversion takes are measured. The
/// measurements of the synthetic fixtures are measurements of the
/// fixtures, and the measurements of the reference sample are the
/// acceptance criteria: 90 percent of the body
/// paragraphs in the replay mode, and a conversion that finishes in ten
/// seconds.
///
/// The reference sample is not on this Mac, so the acceptance tests skip
/// while `HWPX_SAMPLE` is unset.
final class AcceptanceMeasurements: XCTestCase {
    /// The time a conversion of the reference sample may take, in seconds.
    static let sampleTimeLimit = 10.0

    /// The folder of the bundled fonts, at the root of the package.
    static var fontsFolder: URL {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxLayoutTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
        return root.appendingPathComponent("Fonts")
    }

    /// The fixtures the measurement runs on.
    ///
    /// The fixtures are the ones that carry the content of a document: the
    /// text, the table, the picture and the caption.
    static let fixtures = ["basic", "table-merged", "caption"]

    /// The time a conversion takes, in seconds.
    ///
    /// The time is the wall clock time of the reading of the file and of
    /// the writing of the PDF.
    ///
    /// The fixtures carry no page setup, because the tests of the reader
    /// do not need one, so the section is given the page of the
    /// measurement: the page of A4 with the margins of the office.
    private func conversionTime(of data: Data) throws -> Double {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-time")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("time.pdf")
        try? FileManager.default.removeItem(at: url)
        let start = Date()
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: data, report: &report)
        var renderer = PdfRenderer(document: Self.withPage(document))
        renderer.write(to: url)
        return Date().timeIntervalSince(start)
    }

    /// The document with a page on every section.
    ///
    /// A section without a page setup has no room for anything, so the
    /// measurement gives it the page of A4.
    static func withPage(_ document: Document) -> Document {
        let setup = PageSetup(
            width: .points(595),
            height: .points(842),
            marginLeft: .points(72),
            marginRight: .points(72),
            marginTop: .points(72),
            marginBottom: .points(72)
        )
        var result = document
        result.sections = document.sections.map { section in
            var section = section
            section.page = setup
            return section
        }
        return result
    }

    /// The time the conversion of the synthetic fixtures takes.
    ///
    /// The measurement uses the bundled fonts of the package, so the number
    /// is the number a reader sees with the fonts of the package. The test
    /// prints the time, so the number can be read off
    /// the run of the tests.
    func testTheConversionTimeOfTheFixtures() throws {
        try SystemFontResolver.register(folder: Self.fontsFolder)
        var total = 0.0
        for name in Self.fixtures {
            let data = try LayoutFixture.package(bodyPart: "\(name).xml")
            let seconds = try self.conversionTime(of: data)
            total += seconds
            print(String(format: "CONVERSION TIME fixture %@ %.3f s", name, seconds))
        }
        print(String(format: "CONVERSION TIME fixtures %.3f s", total))
        XCTAssertGreaterThan(total, 0, "the conversion took no time at all")
    }

    /// The conversion of the reference sample finishes in ten seconds.
    ///
    /// The sample is not on this Mac, so the test skips while the
    /// environment variable is unset.
    func testTheConversionOfTheSampleFinishesInTime() throws {
        guard let path = ProcessInfo.processInfo.environment["HWPX_SAMPLE"] else {
            throw XCTSkip("the reference sample is not available")
        }
        try SystemFontResolver.register(folder: Self.fontsFolder)
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let seconds = try self.conversionTime(of: data)
        print(String(format: "CONVERSION TIME sample %.3f s", seconds))
        XCTAssertLessThan(
            seconds,
            Self.sampleTimeLimit,
            "the conversion of the sample took \(seconds) seconds"
        )
    }
}
