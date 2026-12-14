// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit
@testable import HwpxLayout

/// The fonts of the DOCX the writer produces. Section 10.
///
/// The writer must name only fonts that exist on the Mac, so a document it
/// writes opens with the faces the user sees and not with a name nothing
/// holds.
final class FontDocxTests: XCTestCase {
    /// The root of the package.
    static var root: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxLayoutTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .path
    }

    /// The folder of the bundled fonts.
    static var fontsFolder: URL {
        URL(fileURLWithPath: root).appendingPathComponent("Fonts")
    }

    /// The names of the fixtures, in the order they are walked.
    static let fixtures = [
        "basic", "bullet", "caption", "empty-runs", "footer0", "header-part",
        "header0", "highlight-inside-text", "highlight", "hyperlink", "landscape",
        "line-spacing", "memo", "notes-and-header-footer", "page-break",
        "picture-equation", "picture-ref", "renamed-prefix", "switch-default-only",
        "table-merged", "table-nested", "table-pagebreak", "table-wide",
        "unknown-attribute", "unknown-element", "unknown-subtree",
    ]

    /// Every font name the writer wrote is a name of the Mac.
    ///
    /// The fixtures name the fonts of the header part, which are the Hangul
    /// fonts a Korean document uses. The writer replaces them with the faces
    /// that exist, so the names in the package are faces of this Mac.
    func testEveryFontNameOfEveryFixtureIsAFaceOfTheMac() throws {
        let faces = try SystemFontResolver.installedFonts(fontFolder: Self.fontsFolder)
        let names = Set(faces.map { $0.name })
        let map = try FontMapReader.bundled()
        var checked = 0
        for fixture in Self.fixtures {
            let data = try FixturePackage.package(body: fixture, root: Self.root)
            var report = ConversionReport()
            let document = try HwpxPackage.read(data: data, report: &report)
            let resolver = FontResolver(map: map, installed: faces)
            let writer = DocxWriter(document: document, fontResolver: resolver)
            let result = writer.writeWithCounts()
            let package = try result.package.build()
            let zip = try ZipReader(data: package)
            let documentXML = try zip.data(forEntry: "word/document.xml")
            let text = String(decoding: documentXML, as: UTF8.self)
            for name in Self.fontNames(in: text) {
                XCTAssertTrue(
                    names.contains(name),
                    "the fixture \(fixture) names the font \(name), which the Mac does not have"
                )
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0, "no font name was checked")
    }

    /// The font table of the package names the same faces as the runs.
    func testTheFontTableNamesTheFacesThatWereWritten() throws {
        let faces = try SystemFontResolver.installedFonts(fontFolder: Self.fontsFolder)
        let map = try FontMapReader.bundled()
        let data = try FixturePackage.package(body: "basic", root: Self.root)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: data, report: &report)
        let resolver = FontResolver(map: map, installed: faces)
        let writer = DocxWriter(document: document, fontResolver: resolver)
        let result = writer.writeWithCounts()
        let package = try result.package.build()
        let zip = try ZipReader(data: package)
        let table = String(decoding: try zip.data(forEntry: "word/fontTable.xml"), as: UTF8.self)
        let names = Set(Self.fontNames(in: table))
        XCTAssertFalse(names.isEmpty)
        for name in names {
            XCTAssertTrue(
                faces.contains { $0.name == name },
                "the font table names \(name), which the Mac does not have"
            )
        }
    }

    /// Without a resolver the names of the document are written untouched.
    func testTheOriginalModeWritesTheNamesOfTheDocument() throws {
        let data = try FixturePackage.package(body: "basic", root: Self.root)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: data, report: &report)
        let writer = DocxWriter(document: document)
        let result = writer.writeWithCounts()
        let package = try result.package.build()
        let zip = try ZipReader(data: package)
        let text = String(decoding: try zip.data(forEntry: "word/document.xml"), as: UTF8.self)
        XCTAssertTrue(text.contains("함초롬"), "the name of the document is not in the package")
        XCTAssertTrue(
            result.warnings.filter { $0.hasPrefix("font ") }.isEmpty,
            "the original mode reports font warnings"
        )
    }

    /// Every substitution is a warning, one per distinct font name.
    func testEverySubstitutionIsAWarning() throws {
        let faces = try SystemFontResolver.installedFonts(fontFolder: Self.fontsFolder)
        let map = try FontMapReader.bundled()
        let data = try FixturePackage.package(body: "basic", root: Self.root)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: data, report: &report)
        let resolver = FontResolver(map: map, installed: faces)
        let writer = DocxWriter(document: document, fontResolver: resolver)
        let result = writer.writeWithCounts()
        let fontWarnings = result.warnings.filter { $0.hasPrefix("font ") }
        XCTAssertFalse(fontWarnings.isEmpty, "no font warning was reported")
        for warning in fontWarnings {
            XCTAssertTrue(warning.contains("is not installed"), warning)
        }
    }

    /// A family with no bold face writes the regular face and says so.
    ///
    /// The warning is the one of the writer, so the test asks the context of
    /// the writer for the name of a bold face of a family that has only the
    /// regular face.
    func testAFamilyWithNoBoldFaceWritesTheRegularFaceAndSaysSo() throws {
        let map = FontMap(
            families: ["serif": ["NanumMyeongjo"]],
            map: [FontMap.Entry(match: ["함초롬"], family: "serif", weight: .bold)],
            fallback: [:]
        )
        let faces = [InstalledFont(name: "NanumMyeongjo", weight: .regular)]
        let context = DocxContext()
        context.fontResolver = FontResolver(map: map, installed: faces)
        let name = context.fontName("함초롬", weight: .bold)
        XCTAssertEqual(name, "NanumMyeongjo")
        let warnings = context.warnings.filter { $0.contains("no bold face") }
        XCTAssertEqual(warnings.count, 1, "the missing bold face was not reported: \(context.warnings)")
        XCTAssertTrue(warnings.first?.contains("NanumMyeongjo") == true, warnings.first ?? "")
    }

    /// A substitution of a family that has the face asked for is reported
    /// once, and the name of the face is written.
    func testASubstitutionOfAFamilyThatHasTheFaceIsReportedOnce() throws {
        let map = FontMap(
            families: ["serif": ["NanumMyeongjo"]],
            map: [FontMap.Entry(match: ["함초롬"], family: "serif", weight: .regular)],
            fallback: [:]
        )
        let faces = [InstalledFont(name: "NanumMyeongjo", weight: .regular)]
        let context = DocxContext()
        context.fontResolver = FontResolver(map: map, installed: faces)
        for _ in 0..<5 {
            XCTAssertEqual(context.fontName("함초롬", weight: .regular), "NanumMyeongjo")
        }
        let warnings = context.warnings.filter { $0.hasPrefix("font ") }
        XCTAssertEqual(warnings.count, 1, "the substitution was not reported once: \(context.warnings)")
        XCTAssertTrue(warnings.first?.contains("is not installed") == true, warnings.first ?? "")
    }

    /// The font names of an XML part.
    ///
    /// The run fonts are written as `<w:rFonts w:ascii="Arial"/>`, so the
    /// names are the values of the attributes of the `w:rFonts` element.
    /// The table of the fonts writes them in the `w:name` attribute.
    static func fontNames(in xml: String) -> [String] {
        var names = [String]()
        // The run fonts: every attribute of the run fonts carries a name.
        var rest = xml
        while let start = rest.range(of: "<w:rFonts") {
            rest = String(rest[start.upperBound...])
            guard let end = rest.range(of: ">") else { break }
            let element = String(rest[..<end.lowerBound])
            for child in ["w:ascii", "w:hAnsi", "w:eastAsia", "w:cs"] {
                let needle = "\(child)=\""
                guard let childStart = element.range(of: needle) else { continue }
                let valueStart = element.index(childStart.lowerBound, offsetBy: needle.count)
                guard let valueEnd = element.range(of: "\"", range: valueStart..<element.endIndex)?.lowerBound else { continue }
                names.append(String(element[valueStart..<valueEnd]))
            }
            rest = String(rest[end.lowerBound...])
        }
        // The table of the fonts.
        let needle = "w:name=\""
        var position = xml.startIndex
        while let start = xml.range(of: needle, range: position..<xml.endIndex)?.lowerBound {
            let valueStart = xml.index(start, offsetBy: needle.count)
            guard let end = xml.range(of: "\"", range: valueStart..<xml.endIndex)?.lowerBound else { break }
            names.append(String(xml[valueStart..<end]))
            position = end
        }
        return names
    }
}
