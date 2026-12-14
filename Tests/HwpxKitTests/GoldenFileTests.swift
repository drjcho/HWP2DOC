// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The golden files of the DOCX writer. Section 15.
///
/// Every fixture has a golden file, the DOCX the writer produces. The test
/// compares the bytes, so a change in the writer shows up as a difference
/// and not as a silent update. The files are written only with the flag
/// `--regenerate`.
final class GoldenFileTests: XCTestCase {
    /// The fixtures that have a golden file.
    ///
    /// The fixture that nests too deeply is a hostile input case: the
    /// reader refuses it, so it has no DOCX and no golden file.
    static let fixtureNames = [
        "basic", "bullet", "caption", "empty-runs", "footer0",
        "header-part", "header0", "highlight-inside-text", "highlight",
        "hyperlink", "landscape", "line-spacing", "memo", "notes-and-header-footer",
        "page-break", "picture-equation", "switch-default-only", "table-alignment",
        "table-border", "table-header-middle", "table-merged", "table-nested",
        "table-pagebreak", "table-properties", "table-wide", "unknown-element",
    ]

    /// The DOCX the writer produces for a fixture.
    ///
    /// The package of the fixture is built the same way the command line
    /// tool builds it, so the golden file and the test agree.
    func docx(forFixture name: String) throws -> Data {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixturePackage.package(body: name, root: GoldenFiles.root),
            report: &report
        )
        return try DocxWriter(document: document).write().build()
    }

    /// The bytes of the golden file of a fixture.
    func golden(forFixture name: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: GoldenFiles.path(ofFixture: name, root: GoldenFiles.root)))
    }

    /// Every fixture must have a golden file and the writer must produce the
    /// same bytes.
    func testTheGoldenFilesMatchTheWriter() throws {
        for name in Self.fixtureNames {
            let file = GoldenFiles.path(ofFixture: name, root: GoldenFiles.root)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: file),
                "\(name): the golden file is missing, run hwpxconv --regenerate"
            )
            guard FileManager.default.fileExists(atPath: file) else { continue }
            let produced = try docx(forFixture: name)
            let expected = try golden(forFixture: name)
            XCTAssertEqual(
                produced,
                expected,
                "\(name): the writer produces other bytes than the golden file, run hwpxconv --regenerate to see the change"
            )
        }
    }

    /// The golden files must not change on their own.
    ///
    /// A golden file that is written by the test run would hide a change in
    /// the writer, so the test only reads them.
    func testTheGoldenFilesAreOnlyWrittenByTheFlag() throws {
        for name in Self.fixtureNames {
            let file = GoldenFiles.path(ofFixture: name, root: GoldenFiles.root)
            guard FileManager.default.fileExists(atPath: file) else { continue }
            let before = try Data(contentsOf: URL(fileURLWithPath: file))
            _ = try docx(forFixture: name)
            let after = try Data(contentsOf: URL(fileURLWithPath: file))
            XCTAssertEqual(before, after, "\(name): the golden file changed without the flag")
        }
    }

    /// Two runs of the writer must produce the same bytes, so the golden
    /// file stays valid.
    func testTheWriterIsDeterministic() throws {
        for name in Self.fixtureNames {
            let first = try docx(forFixture: name)
            let second = try docx(forFixture: name)
            XCTAssertEqual(first, second, "\(name): two runs must produce the same bytes")
        }
    }
}
