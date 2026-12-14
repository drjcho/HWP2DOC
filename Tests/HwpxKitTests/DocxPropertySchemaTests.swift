// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The validity check of the DOCX writer against the text of a container and
/// against the children of a property container.
///
/// Section 7: a part whose root carries a stray bracket after the start tag
/// opens with a repair prompt, and a property container whose children are
/// not the ones of the schema, or not in the order of the schema, is a file
/// Word refuses.
final class DocxPropertySchemaTests: XCTestCase {
    /// A package of the fixture, with one part replaced by damaged bytes.
    ///
    /// - Parameters:
    ///   - part: the name of the part to damage.
    ///   - damage: the change to make to the text of the part.
    /// - Returns: the bytes of the damaged package.
    private func damagedPackage(part: String, damage: (String) -> String) throws -> Data {
        try damagedPackage(bodyPart: "basic.xml", part: part, damage: damage)
    }

    /// A package of the fixture, with one part replaced by damaged bytes.
    ///
    /// - Parameters:
    ///   - bodyPart: the name of the fixture part that holds the body.
    ///   - part: the name of the part to damage.
    ///   - damage: the change to make to the text of the part.
    /// - Returns: the bytes of the damaged package.
    private func damagedPackage(
        bodyPart: String,
        part: String,
        damage: (String) -> String
    ) throws -> Data {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: bodyPart),
            report: &report
        )
        let package = DocxWriter(document: document).write()
        var parts = package.parts
        let index = try XCTUnwrap(
            parts.firstIndex { $0.name == part },
            "the package has no part \(part)"
        )
        let text = String(decoding: parts[index].data, as: UTF8.self)
        parts[index].data = Data(damage(text).utf8)
        return try DocxPackage(parts: parts).build()
    }

    /// A part whose root carries a stray bracket after the start tag must be
    /// reported, because the bracket is text inside an element whose schema
    /// holds no text.
    func testAStrayBracketAfterTheRootTagIsReported() throws {
        let data = try damagedPackage(part: DocxPartNames.contentTypes) { text in
            guard let start = text.range(of: "<Types") else { return text }
            guard let bracket = text.range(of: ">", range: start.upperBound..<text.endIndex) else { return text }
            let head = String(text[..<bracket.upperBound])
            let rest = String(text[bracket.upperBound...])
            return head + ">" + rest
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "xml.textInContainer" },
            "the text inside the container must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// The text of the document itself must not be reported: the text of a
    /// run sits in `w:t`, and `w:t` holds text.
    func testTheTextOfTheDocumentIsNotReported() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let validity = try DocxValidator.validate(try DocxWriter(document: document).write().build())
        XCTAssertFalse(
            validity.problems.contains { $0.code == "xml.textInContainer" },
            "the text of the runs must not be reported"
        )
    }

    /// A property container with a child the schema does not know must be
    /// reported.
    func testAnUnknownChildOfAPropertyContainerIsReported() throws {
        let data = try damagedPackage(part: DocxPartNames.styles) { text in
            guard let start = text.range(of: "<w:rPr>") else { return text }
            let head = String(text[..<start.upperBound])
            let rest = String(text[start.upperBound...])
            return head + "<w:sz w:val=\"20\"/><w:unknownChild/>" + rest
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.unknownChild" },
            "the unknown child must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// The two defects must be reported: the run fonts with
    /// children instead of attributes, and the style with the kind, the
    /// identifier and the default flag as children.
    func testTheRunFontsWithChildrenAreReported() throws {
        let data = try damagedPackage(part: DocxPartNames.styles) { text in
            // The run fonts carry no children in the schema, so a child is
            // a child the schema does not know. The element is written as
            // an empty element, so the damage gives it a child.
            guard let fonts = text.range(of: "<w:rFonts ") else { return text }
            guard let end = text.range(of: "/>", range: fonts.upperBound..<text.endIndex) else {
                return text
            }
            let head = String(text[..<fonts.upperBound])
            let attributes = String(text[fonts.upperBound..<end.lowerBound])
            let rest = String(text[end.upperBound...])
            return head + attributes + "><w:ascii w:val=\"Arial\"/></w:rFonts>" + rest
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.unknownChild" },
            "the child of the run fonts must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// The style with the kind, the identifier and the default flag as
    /// children must be reported, because the schema holds them as
    /// attributes of the style.
    func testTheStyleWithTheKindAsAChildIsReported() throws {
        let data = try damagedPackage(part: DocxPartNames.styles) { text in
            guard let style = text.range(of: "<w:style ") else { return text }
            let head = String(text[..<style.upperBound])
            let rest = String(text[style.upperBound...])
            return head + "><w:type w:val=\"paragraph\"/>" + rest
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.unknownChild" },
            "the child of the style must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// A property container whose children come in the wrong order must be
    /// reported, because Word reads the children of a property container in
    /// the order of the schema.
    func testAChildOutOfTheSchemaOrderIsReported() throws {
        let data = try damagedPackage(part: DocxPartNames.styles) { text in
            // `w:b` comes before `w:color` in the schema, so a `w:b` after
            // the colour is out of order.
            guard let color = text.range(of: "<w:color w:val=\"000000\"/>") else { return text }
            let head = String(text[..<color.upperBound])
            let rest = String(text[color.upperBound...])
            return head + "<w:b/>" + rest
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.childOutOfOrder" },
            "the child out of order must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// The run fonts moved after the size of the complex script in the
    /// default run properties must be reported, because the schema wants
    /// the fonts first.
    ///
    /// The run fonts are a container themselves, so a check that does not
    /// record a container in the container that is open never sees them.
    func testTheRunFontsAfterTheSizeAreReported() throws {
        let data = try damagedPackage(part: DocxPartNames.styles) { text in
            // The default run properties of the styles hold the fonts
            // first, so the fonts are moved after the size of the complex
            // script, which the schema wants later.
            guard let fonts = text.range(of: "<w:rFonts ") else { return text }
            guard let end = text.range(of: "/>", range: fonts.upperBound..<text.endIndex) else {
                return text
            }
            let attributes = String(text[fonts.upperBound..<end.lowerBound])
            var out = text
            out.removeSubrange(fonts.lowerBound..<end.upperBound)
            // The size is found again, because the removal moved it.
            guard let moved = out.range(of: "<w:szCs ") else { return text }
            guard let movedEnd = out.range(of: "/>", range: moved.upperBound..<out.endIndex) else {
                return text
            }
            out.replaceSubrange(
                movedEnd.upperBound..<movedEnd.upperBound,
                with: "<w:rFonts \(attributes)/>"
            )
            return out
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.childOutOfOrder" },
            "the run fonts out of order must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// A paragraph properties element inside the run properties must be
    /// reported, because the run properties do not hold one.
    func testTheParagraphPropertiesInsideTheRunPropertiesAreReported() throws {
        let data = try damagedPackage(part: DocxPartNames.styles) { text in
            guard let start = text.range(of: "<w:rPr>") else { return text }
            let head = String(text[..<start.upperBound])
            let rest = String(text[start.upperBound...])
            return head + "<w:pPr><w:jc w:val=\"left\"/></w:pPr>" + rest
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.unknownChild" },
            "the paragraph properties in the run properties must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// The properties of a table moved after the grid of the table must be
    /// reported, because the schema wants the properties first.
    func testTheTablePropertiesAfterTheGridAreReported() throws {
        let data = try damagedPackage(
            bodyPart: "table-merged.xml",
            part: DocxPartNames.document
        ) { text in
            guard let properties = text.range(of: "<w:tblPr>") else { return text }
            guard let propertiesEnd = text.range(of: "</w:tblPr>", range: properties.upperBound..<text.endIndex) else {
                return text
            }
            let propertiesText = String(text[properties.lowerBound..<propertiesEnd.upperBound])
            var out = text
            out.removeSubrange(properties.lowerBound..<propertiesEnd.upperBound)
            // The grid is found again, because the removal moved it.
            guard let grid = out.range(of: "<w:tblGrid>") else { return text }
            guard let gridEnd = out.range(of: "</w:tblGrid>", range: grid.upperBound..<out.endIndex) else {
                return text
            }
            out.replaceSubrange(
                gridEnd.upperBound..<gridEnd.upperBound,
                with: propertiesText
            )
            return out
        }
        let validity = try DocxValidator.validate(data)
        XCTAssertFalse(validity.isValid, "the damaged package must be reported")
        XCTAssertTrue(
            validity.problems.contains { $0.code == "schema.childOutOfOrder" },
            "the table properties out of order must be named: "
                + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
        )
    }

    /// The children of a property container that the schema knows, in the
    /// order of the schema, must not be reported.
    func testTheChildrenInTheSchemaOrderAreNotReported() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let validity = try DocxValidator.validate(try DocxWriter(document: document).write().build())
        XCTAssertFalse(
            validity.problems.contains { $0.code == "schema.unknownChild" },
            "the children the schema knows must not be reported"
        )
        XCTAssertFalse(
            validity.problems.contains { $0.code == "schema.childOutOfOrder" },
            "the children in the order of the schema must not be reported"
        )
    }

    /// Every part of every golden package must carry no text inside a
    /// container that holds none, and no child of a property container that
    /// the schema does not know.
    func testEveryGoldenPackageIsClean() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxKitTests
            .deletingLastPathComponent()   // Tests
            .appendingPathComponent("Fixtures/golden")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".docx") }
            .sorted()
        XCTAssertFalse(names.isEmpty, "the folder of the golden packages holds no package")
        for name in names {
            let data = try Data(contentsOf: folder.appendingPathComponent(name))
            let validity = try DocxValidator.validate(data)
            XCTAssertTrue(
                validity.isValid,
                "\(name): " + validity.problems.map { "\($0.code): \($0.detail)" }.joined(separator: ", ")
            )
        }
    }

    /// No part of any package the writer builds may carry a stray bracket
    /// after the start tag of its root.
    ///
    /// The bracket is text inside the root, and the root of every part of
    /// the package holds child elements and no text, so the check of the
    /// validity catches it.
    func testNoPartOfAnyFixtureCarriesAStrayBracketAfterTheRootTag() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let package = try DocxWriter(document: document).write().build()
        let zip = try ZipReader(data: package)
        var checked = 0
        for name in zip.entryNames {
            guard name.hasSuffix(".xml") || name.hasSuffix(".rels") else { continue }
            let text = String(decoding: try zip.data(forEntry: name), as: UTF8.self)
            // The root of the part is the first element of the part, after
            // the declaration of the XML.
            var start = text.startIndex
            if let declaration = text.range(of: "?>") {
                start = declaration.upperBound
            }
            guard let root = text.range(of: "<", range: start..<text.endIndex) else { continue }
            let rest = text[root.upperBound...]
            guard let tagEnd = rest.range(of: ">") else { continue }
            let after = String(rest[tagEnd.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            XCTAssertFalse(
                after.hasPrefix(">"),
                "the root of \(name) carries a stray bracket after its start tag"
            )
            checked += 1
        }
        XCTAssertGreaterThan(checked, 0, "no part was checked")
    }
}
