// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// The done criteria of the writer, checked one by one.
final class DoneCriteriaTests: XCTestCase {
    private var header: String {
        let parts = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Tests/Fixtures/parts")
        return try! String(
            decoding: Data(contentsOf: parts.appendingPathComponent("header.xml")),
            as: UTF8.self
        )
    }

    private func read(_ body: String) throws -> (ConversionReport, Document) {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: Data(header.utf8))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(body.utf8))
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: writer.build(), report: &report)
        return (report, document)
    }

    /// Criterion 1: the renamed prefix gives the same counts as the
    /// unchanged part.
    func testCriterion1TheRenamedPrefixGivesTheSameCounts() throws {
        var renamed = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "renamed-prefix.xml"),
            report: &renamed
        )
        var unchanged = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &unchanged
        )
        XCTAssertEqual(renamed.counts.paragraphs, unchanged.counts.paragraphs)
        XCTAssertEqual(renamed.counts.runs, unchanged.counts.runs)
        XCTAssertEqual(renamed.counts.characters, unchanged.counts.characters)
        XCTAssertEqual(renamed.counts.paragraphs, 4)
    }

    /// Criterion 1: the fixtures use the URIs of section 5.
    ///
    /// The check is on the namespace declarations. The value of the
    /// `namespace` attribute of a case is a unit type of the format, not a
    /// namespace of the document.
    func testCriterion1TheFixturesUseTheURIsOfSection5() throws {
        let parts = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Tests/Fixtures/parts")
        let names = try FileManager.default.contentsOfDirectory(atPath: parts.path)
        let declaration = try NSRegularExpression(pattern: "xmlns:[\\w]+=\"([^\"]*)\"")
        let expected = "http://www.hancom.co.kr/hwpml/2011/"
        for name in names where name.hasSuffix(".xml") {
            let text = try String(
                decoding: Data(contentsOf: parts.appendingPathComponent(name)),
                as: UTF8.self
            )
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in declaration.matches(in: text, range: range) {
                guard let found = Range(match.range(at: 1), in: text) else { continue }
                let uri = String(text[found])
                XCTAssertTrue(
                    uri.hasPrefix(expected),
                    "\(name) must use the URIs of section 5, found \(uri)"
                )
            }
        }
    }

    /// Criterion 2: an unknown attribute gives a report entry naming it, and
    /// never fails the read.
    func testCriterion2TheUnknownAttributeIsNamedAndTheReadGoesOn() throws {
        var report = ConversionReport()
        _ = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-attribute.xml"),
            report: &report
        )
        let messages = report.entries(of: .warning).map(\.message)
        XCTAssertTrue(messages.contains { $0.contains("madeUpAttr") })
        XCTAssertTrue(messages.contains { $0.contains("otherAttr") })
        XCTAssertEqual(report.counts.paragraphs, 1, "the read goes on")
    }

    /// Criterion 3: the unknown subtree gives one run, no text from inside,
    /// and one recorded element.
    func testCriterion3TheUnknownSubtreeIsSkippedWhole() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "unknown-subtree.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.runs, 1)
        XCTAssertEqual(report.counts.characters, 1)
        let text = document.sections.flatMap(\.blocks).compactMap { block -> String? in
            if case .paragraph(let paragraph) = block { return paragraph.plainText }
            return nil
        }.joined()
        XCTAssertFalse(text.contains("inside"))
        let elements = report.entries(of: .warning).filter { $0.code == "unknown.element" }
        XCTAssertEqual(elements.count, 1)
    }
}
