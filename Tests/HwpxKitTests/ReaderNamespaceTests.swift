// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// The XML rules of section 5 and section 6.3.
///
/// The reader matches an element on its namespace URI and its local name,
/// never on its prefix. An unknown attribute is recorded and ignored, and an
/// unknown element is skipped with its whole subtree.
final class ReaderNamespaceTests: XCTestCase {
    // MARK: - The prefix does not decide

    /// The paragraph namespace under another prefix is the same namespace.
    func testRenamedPrefixReadsTheSameParagraphs() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "renamed-prefix.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 4, "the prefix does not decide the element")
        XCTAssertEqual(report.counts.runs, 6)
        XCTAssertEqual(
            report.entries(of: .warning).count,
            0,
            "an element of a known namespace is known under any prefix"
        )
    }

    /// The renamed part and the part that keeps the usual prefix read the
    /// same.
    func testRenamedPrefixReadsTheSameAsTheUsualPrefix() throws {
        var renamed = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "renamed-prefix.xml"),
            report: &renamed
        )
        var usual = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &usual
        )
        XCTAssertEqual(renamed.counts, usual.counts, "the prefix does not change the counts")
    }

    // MARK: - Unknown attributes

    /// An unknown attribute is recorded and ignored, never a failure.
    func testUnknownAttributeIsRecorded() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-attribute.xml"),
            report: &report
        )
        let warnings = report.entries(of: .warning)
        XCTAssertEqual(warnings.count, 2, "both unknown attributes are recorded")
        let names = warnings.map(\.message)
        XCTAssertTrue(
            names.contains { $0.contains("madeUpAttr") },
            "the entry names the attribute on the paragraph"
        )
        XCTAssertTrue(
            names.contains { $0.contains("otherAttr") },
            "the entry names the attribute on the run"
        )
        for warning in warnings {
            XCTAssertEqual(warning.code, "unknown.attribute")
            XCTAssertEqual(warning.part, "Contents/section0.xml")
        }
    }

    /// The unknown attribute does not stop the read.
    func testUnknownAttributeDoesNotFailTheRead() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-attribute.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 1)
        XCTAssertEqual(report.counts.characters, 20)
    }

    // MARK: - Unknown subtrees

    /// An unknown element is skipped with its whole subtree.
    func testUnknownElementSkipsItsSubtree() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-subtree.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.paragraphs, 1)
        XCTAssertEqual(report.counts.runs, 1, "the text inside the unknown element is not a run")
        XCTAssertEqual(report.counts.characters, 1, "only the text outside the unknown element is read")
        let warnings = report.entries(of: .warning)
        XCTAssertEqual(warnings.count, 1, "the unknown element is recorded once")
        XCTAssertEqual(warnings[0].code, "unknown.element")
    }

    /// The text inside an unknown element is not read.
    func testTextInsideAnUnknownElementIsNotRead() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-subtree.xml"),
            report: &report
        )
        let text = document.sections.flatMap(\.blocks).compactMap { block -> String? in
            if case .paragraph(let paragraph) = block { return paragraph.plainText }
            return nil
        }.joined()
        XCTAssertFalse(text.contains("inside"), "the subtree of the unknown element is skipped")
        XCTAssertTrue(text.contains("a"), "the text outside the unknown element is read")
    }

    // MARK: - The table of attributes

    /// Every attribute of a known element is one the reader knows, apart from
    /// the fixture that is built to carry unknown ones.
    ///
    /// The table of attributes is the vocabulary of the format. When the
    /// format grows an attribute, the table grows with it.
    func testNoFixtureCarriesAnUnknownAttributeOnAKnownElement() throws {
        let names = [
            "basic", "bullet", "caption", "empty-runs", "highlight",
            "highlight-inside-text", "hyperlink", "landscape", "line-spacing",
            "memo", "notes-and-header-footer", "page-break", "picture-equation",
            "renamed-prefix", "switch-default-only",
            "table-merged", "table-nested", "table-pagebreak", "table-wide",
        ]
        for name in names {
            var report = ConversionReport()
            _ = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: "\(name).xml"),
                report: &report
            )
            let unknown = report.entries(of: .warning).filter { $0.code == "unknown.attribute" }
            XCTAssertEqual(
                unknown.count,
                0,
                "\(name).xml must not carry an attribute the reader does not know"
            )
        }
    }
}
