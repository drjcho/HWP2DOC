// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The schema shape of the DOCX writer and the units of the specification.
///
/// A review found seven defects in the writer. Every test
/// here fails on the tree before the fix and passes on it, and the shape is
/// checked over every fixture, so a defect that shows up in one fixture
/// shows up in the test.
final class DocxPropertiesShapeTests: XCTestCase {
    /// The fixtures every shape test runs over.
    static let fixtureNames = [
        "basic", "bullet", "caption", "empty-runs", "footer0",
        "header-part", "header0", "highlight-inside-text", "highlight",
        "hyperlink", "landscape", "line-spacing", "memo",
        "notes-and-header-footer", "page-break", "picture-equation",
        "picture-ref", "space-before-after", "switch-default-only",
        "table-merged", "table-nested", "table-pagebreak", "table-wide",
        "unknown-element",
    ]

    // MARK: - Helpers

    /// The document of a fixture.
    func document(_ name: String) throws -> Document {
        var report = ConversionReport()
        return try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "\(name).xml"),
            report: &report
        )
    }

    /// The part of the package of a fixture.
    func part(_ name: String, _ partName: String) throws -> String {
        let package = DocxWriter(document: try document(name)).write()
        let data = try XCTUnwrap(package.part(named: partName)?.data, "\(partName) is missing")
        return String(decoding: data, as: UTF8.self)
    }

    /// The document part of the package of a fixture.
    func body(_ name: String) throws -> String {
        try part(name, DocxPartNames.document)
    }

    /// The styles part of the package of a fixture.
    func styles(_ name: String) throws -> String {
        try part(name, DocxPartNames.styles)
    }

    // MARK: - Finding 2: the fonts are attributes

    /// The schema of `w:rFonts` carries the four names of the faces as
    /// attributes of the element, and the element has no children.
    ///
    /// A `w:rFonts` with children is not the element of the schema, so Word
    /// reads no font name from it and the document falls back to the
    /// default font of Word.
    func testTheFontsAreAttributesOfTheRunFonts() throws {
        for name in Self.fixtureNames {
            for xml in [try styles(name), try body(name)] {
                XCTAssertFalse(
                    xml.contains("<w:rFonts>"),
                    "\(name): a w:rFonts with children is not the element of the schema"
                )
                XCTAssertFalse(
                    xml.contains("<w:ascii "),
                    "\(name): the ascii face must not be a child of w:rFonts"
                )
                XCTAssertFalse(
                    xml.contains("<w:hAnsi "),
                    "\(name): the hAnsi face must not be a child of w:rFonts"
                )
                XCTAssertFalse(
                    xml.contains("<w:eastAsia "),
                    "\(name): the eastAsia face must not be a child of w:rFonts"
                )
            }
        }
    }

    /// Every `w:rFonts` of the package names its faces as attributes.
    func testEveryRunFontsNamesItsFacesAsAttributes() throws {
        let xml = try styles("basic")
        guard let start = xml.range(of: "<w:rFonts ") else {
            XCTFail("the styles part holds no w:rFonts")
            return
        }
        let rest = xml[start.upperBound...]
        guard let end = rest.firstIndex(of: ">") else {
            XCTFail("the w:rFonts of the styles part is not closed")
            return
        }
        let element = xml[start.upperBound..<end]
        XCTAssertTrue(element.contains("w:ascii=\"Arial\""), "the ascii face is an attribute")
        XCTAssertTrue(element.contains("w:hAnsi=\"Arial\""), "the hAnsi face is an attribute")
        XCTAssertTrue(element.contains("w:eastAsia=\""), "the eastAsia face is an attribute")
    }

    // MARK: - Finding 3: the styles are attributes

    /// The kind, the identifier and the default flag of a style are
    /// attributes of `w:style` in the schema.
    ///
    /// Without the identifier of the style no `w:pStyle` reference of the
    /// body resolves, and every paragraph of the document falls back to the
    /// default style of Word.
    func testTheStyleKindAndIdentifierAreAttributes() throws {
        for name in Self.fixtureNames {
            let xml = try styles(name)
            XCTAssertFalse(
                xml.contains("<w:type "),
                "\(name): the kind of a style must not be a child of w:style"
            )
            XCTAssertFalse(
                xml.contains("<w:styleId "),
                "\(name): the identifier of a style must not be a child of w:style"
            )
            XCTAssertFalse(
                xml.contains("<w:default "),
                "\(name): the default flag of a style must not be a child of w:style"
            )
            if xml.contains("<w:style ") {
                XCTAssertTrue(
                    xml.contains("<w:style w:type=\"paragraph\" w:styleId=\"s0\""),
                    "\(name): the style carries its kind and its identifier as attributes"
                )
            }
        }
    }

    /// A style never bases on itself and never links to itself.
    func testNoStyleBasesOnItself() throws {
        for name in Self.fixtureNames {
            let xml = try styles(name)
            for (identifier, style) in stylesByIdentifier(xml) {
                XCTAssertFalse(
                    style.contains("<w:basedOn w:val=\"\(identifier)\"/>"),
                    "\(name): the style \(identifier) must not base on itself"
                )
                XCTAssertFalse(
                    style.contains("<w:link w:val=\"\(identifier)\"/>"),
                    "\(name): the style \(identifier) must not link to itself"
                )
            }
        }
    }

    /// The styles of a styles part, by their identifier.
    ///
    /// Every `w:style` of the part is one entry, with its identifier and
    /// its text.
    func stylesByIdentifier(_ xml: String) -> [(String, String)] {
        var styles: [(String, String)] = []
        var rest = Substring(xml)
        while let start = rest.range(of: "<w:style ") {
            rest = rest[start.upperBound...]
            guard let attributeStart = rest.range(of: "w:styleId=\""),
                  let valueEnd = rest[attributeStart.upperBound...].range(of: "\"") else { break }
            let identifier = String(rest[attributeStart.upperBound..<valueEnd.lowerBound])
            guard let elementEnd = rest.range(of: "</w:style>") else { break }
            styles.append((identifier, String(rest[rest.startIndex..<elementEnd.upperBound])))
            rest = rest[elementEnd.upperBound...]
        }
        return styles
    }

    /// A `w:pStyle` of the body must name a style of the styles part.
    func testEveryParagraphStyleReferenceResolves() throws {
        for name in Self.fixtureNames {
            let styleXML = try styles(name)
            let bodyXML = try body(name)
            var references = Set<String>()
            var rest = Substring(bodyXML)
            while let start = rest.range(of: "<w:pStyle w:val=\"") {
                rest = rest[start.upperBound...]
                guard let end = rest.firstIndex(of: "\"") else { break }
                references.insert(String(rest[rest.startIndex..<end]))
            }
            for reference in references {
                XCTAssertTrue(
                    styleXML.contains("w:styleId=\"\(reference)\""),
                    "\(name): the reference \(reference) names no style of the styles part"
                )
            }
        }
    }

    // MARK: - Finding 5: the line spacing between the lines with extra

    /// The spacing between the lines with extra is the size of the font plus
    /// the value.
    ///
    /// The size of the font is in 1/100 pt and the value is in HWP units, so
    /// both become twips with the `hwp / 5` rule of section 7. The tallest
    /// character of the fixture is 10 pt, which is 200 twips, and the value
    /// is 100 units, which is 20 twips, so the line is 220 twips.
    func testTheLineSpacingBetweenTheLinesWithExtraIsTwips() throws {
        let xml = try body("line-spacing")
        XCTAssertTrue(
            xml.contains("w:line=\"220\" w:lineRule=\"exact\""),
            "the line between the lines with extra is 220 twips"
        )
        XCTAssertFalse(
            xml.contains("w:line=\"20020\""),
            "the line between the lines with extra is not 100 times too large"
        )
    }

    // MARK: - Finding 6: the space before and after the paragraph

    /// The space before and the space after the paragraph are twips.
    ///
    /// The space of the format is in HWP units and the rule of section 7 is
    /// `hwp / 5`, so the space of 100 units, which is 1 pt, is 20 twips and
    /// the space of 200 units, which is 2 pt, is 40 twips.
    func testTheSpaceBeforeAndAfterTheParagraphAreTwips() throws {
        let xml = try body("space-before-after")
        XCTAssertTrue(
            xml.contains("w:before=\"20\""),
            "the space before the paragraph is 20 twips"
        )
        XCTAssertTrue(
            xml.contains("w:after=\"40\""),
            "the space after the paragraph is 40 twips"
        )
        XCTAssertFalse(
            xml.contains("w:before=\"2000\""),
            "the space before the paragraph is not 100 times too large"
        )
        XCTAssertFalse(
            xml.contains("w:after=\"4000\""),
            "the space after the paragraph is not 100 times too large"
        )
    }

    // MARK: - Finding 7: the percent line spacing of a paragraph with an object

    /// A percent line spacing of a paragraph that holds a picture or a
    /// table gets the `atLeast` rule, because the exact rule clips the
    /// object to the height of the line.
    func testThePercentLineSpacingOfAParagraphWithAPictureIsAtLeast() throws {
        let xml = try body("picture-ref")
        XCTAssertTrue(
            xml.contains("w:lineRule=\"atLeast\""),
            "the line of a paragraph with a picture is at least the height of the line"
        )
    }

    /// A percent line spacing of a paragraph without an object keeps the
    /// exact rule.
    func testThePercentLineSpacingOfAParagraphWithoutAnObjectIsExact() throws {
        let xml = try body("basic")
        XCTAssertTrue(
            xml.contains("w:line=\"200\" w:lineRule=\"exact\""),
            "the line of a paragraph of text is exact"
        )
    }

    // MARK: - Finding 8: the document defaults

    /// The document defaults set the East Asian language to Korean and say
    /// whether there is automatic spacing between Korean and Latin text and
    /// between Korean text and digits. HWP adds that spacing only where a
    /// paragraph asks for it, and the fixtures ask for none, so it is off.
    func testTheDocumentDefaultsCarryTheLanguageAndTheAutomaticSpacing() throws {
        for name in Self.fixtureNames {
            let xml = try styles(name)
            guard xml.contains("<w:docDefaults>") else {
                XCTFail("\(name): the styles part holds no document defaults")
                continue
            }
            XCTAssertTrue(
                xml.contains("<w:lang w:eastAsia=\"ko-KR\"/>"),
                "\(name): the document defaults set the East Asian language to Korean"
            )
            XCTAssertTrue(
                xml.contains("<w:autoSpaceDE w:val=\"0\"/>"),
                "\(name): the document defaults turn off the spacing between Korean and Latin text"
            )
            XCTAssertTrue(
                xml.contains("<w:autoSpaceDN w:val=\"0\"/>"),
                "\(name): the document defaults turn off the spacing between Korean text and digits"
            )
        }
    }

    // MARK: - Finding 9: the alternative name of a font

    /// The font table lists the face that was written with the name the
    /// document asked for as `w:altName`.
    ///
    /// The document names 함초롬, which is not on the Mac. The bundled map
    /// has no row for it, so the fallback family of the map sends it to the
    /// serif family, whose first face is Nanum Myeongjo. The table names
    /// Nanum Myeongjo and keeps 함초롬 as the alternative name.
    func testTheFontTableCarriesTheOriginalNameAsTheAlternativeName() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let resolver = FontResolver(
            map: try FontMapReader.bundled(),
            installed: [
                InstalledFont(name: "Nanum Myeongjo", weight: .regular),
                InstalledFont(name: "Times New Roman", weight: .regular),
            ]
        )
        let package = DocxWriter(document: document, fontResolver: resolver).write()
        let data = try XCTUnwrap(package.part(named: DocxPartNames.fontTable)?.data)
        let xml = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(
            xml.contains("<w:font w:name=\"Nanum Myeongjo\">"),
            "the font table names the face that was written"
        )
        XCTAssertTrue(
            xml.contains("<w:altName w:val=\"함초롬\"/>"),
            "the font table keeps the name of the document as the alternative name"
        )
    }

    // MARK: - The packages are valid

    /// Every golden file is a valid package.
    ///
    /// The check of section 7 opens the package, parses every XML part,
    /// looks at every relationship and recounts the content of the
    /// document. A package that carries an element the schema does not
    /// know is still well formed, so the check is the floor and not the
    /// proof of the shape.
    func testEveryGoldenFileIsAValidPackage() throws {
        for name in Self.fixtureNames {
            let file = GoldenFiles.path(ofFixture: name, root: GoldenFiles.root)
            guard FileManager.default.fileExists(atPath: file) else {
                XCTFail("\(name): the golden file is missing")
                continue
            }
            let data = try Data(contentsOf: URL(fileURLWithPath: file))
            let validity = try DocxValidator.validate(data)
            XCTAssertTrue(
                validity.isValid,
                "\(name): \(validity.problems.map(\.detail).joined(separator: "; "))"
            )
        }
    }
}
