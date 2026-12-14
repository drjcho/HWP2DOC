// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The golden HTML files. Section 8.
///
/// The golden files are regenerated only when the test runs with the
/// environment variable `HWP2DOC_UPDATE_GOLDEN` set to `1`. Without it the
/// test compares the output with the file on disk and fails when they differ.
final class HtmlGoldenTests: XCTestCase {
    /// The folder that holds the golden files.
    static let goldenFolder = "Tests/Fixtures/golden"

    /// The names of the fixture parts the golden files cover.
    static let fixtureNames = [
        "basic.xml", "bullet.xml", "caption.xml", "character-width.xml",
        "empty-runs.xml",
        "header.xml", "highlight.xml", "hyperlink.xml", "landscape.xml",
        "line-spacing.xml", "memo.xml", "notes-and-header-footer.xml",
        "page-break.xml", "picture-equation.xml", "table-merged.xml",
        "table-header.xml", "table-nested.xml", "table-pagebreak.xml", "table-wide.xml",
    ]

    /// Whether the golden files may be rewritten.
    static var updatesGolden: Bool {
        ProcessInfo.processInfo.environment["HWP2DOC_UPDATE_GOLDEN"] == "1"
    }

    /// The folder the golden files live in, inside the package.
    static var goldenURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(goldenFolder)
    }

    /// The golden file of a fixture.
    static func goldenURL(for fixture: String) -> URL {
        goldenURL.appendingPathComponent(fixture.replacingOccurrences(of: ".xml", with: ".html"))
    }

    func testTheGoldenFilesMatch() throws {
        for fixture in Self.fixtureNames {
            var report = ConversionReport()
            let document = try HwpxPackage.read(
                data: try FixtureLoader.package(
                    bodyPart: fixture,
                    images: ["image1": FixtureLoader.pngBytes]
                ),
                report: &report
            )
            var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
            let url = Self.goldenURL(for: fixture)

            if Self.updatesGolden {
                try FileManager.default.createDirectory(
                    at: Self.goldenURL,
                    withIntermediateDirectories: true
                )
                try output.html.write(to: url, atomically: true, encoding: .utf8)
                continue
            }

            guard FileManager.default.fileExists(atPath: url.path) else {
                XCTFail(
                    "\(fixture) has no golden file at \(url.path); run the test with HWP2DOC_UPDATE_GOLDEN=1 to make one"
                )
                continue
            }
            let expected = try String(contentsOf: url, encoding: .utf8)
            XCTAssertEqual(
                output.html, expected,
                "\(fixture) does not match its golden file; run the test with HWP2DOC_UPDATE_GOLDEN=1 to accept the change"
            )
        }
    }
}
