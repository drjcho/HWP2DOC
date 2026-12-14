// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit
@testable import HwpxLayout

/// The fonts the DOCX names must exist on a clean Mac with the bundled
/// fonts installed. Section 10.
///
/// The Mac that runs the tests carries more fonts than a Mac that has never
/// added a font: the downloadable assets of Apple carry the Nanum fonts
/// under a name with a space, and `~/Library/Fonts` carries the Noto fonts.
/// A test that only asks what this Mac has passes on both, so it does not
/// prove the criterion. The resolver of these tests therefore knows only
/// the fonts of a clean Mac and the faces of the repository.
///
/// The faces of a clean Mac are the fonts of `/System/Library/Fonts`: the
/// fonts of the system and the fonts of the supplemental set. The fonts
/// that are not there are the downloadable assets of Apple under
/// `/System/Library/AssetsV2` and the fonts of `~/Library/Fonts`.
final class CleanMacFontDocxTests: XCTestCase {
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

    /// The folder of the fonts of a clean Mac.
    static var systemFontsFolder: URL {
        URL(fileURLWithPath: "/System/Library/Fonts")
    }

    /// The faces of a clean Mac with the bundled fonts beside them.
    ///
    /// The bundled fonts are registered for the process of the test, so
    /// Core Text reports them with the name their file calls itself, and
    /// they are taken from the folder of the repository. Nothing is
    /// installed and no setting of the Mac changes.
    static func cleanMacFaces() throws -> [InstalledFont] {
        try SystemFontResolver.register(folder: fontsFolder)
        return SystemFontResolver.faces(from: [systemFontsFolder, fontsFolder])
    }

    /// Every font name the writer wrote is a name of a clean Mac.
    ///
    /// The resolver of the test knows only the fonts of a clean Mac and the
    /// bundled faces, so a name outside that set cannot be resolved and the
    /// test fails.
    func testEveryFontNameOfEveryFixtureExistsOnACleanMac() throws {
        let faces = try Self.cleanMacFaces()
        let names = Set(faces.map { $0.name })
        let map = try FontMapReader.bundled()
        var checked = 0
        for fixture in FontDocxTests.fixtures {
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
            for name in FontDocxTests.fontNames(in: text) {
                XCTAssertTrue(
                    names.contains(name),
                    "the fixture \(fixture) names the font \(name), which a clean Mac with the bundled fonts does not have"
                )
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0, "no font name was checked")
    }

    /// The font table of the package names the same clean Mac faces.
    func testTheFontTableNamesFacesOfACleanMac() throws {
        let faces = try Self.cleanMacFaces()
        let names = Set(faces.map { $0.name })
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
        let written = Set(FontDocxTests.fontNames(in: table))
        XCTAssertFalse(written.isEmpty)
        for name in written {
            XCTAssertTrue(
                names.contains(name),
                "the font table names \(name), which a clean Mac with the bundled fonts does not have"
            )
        }
    }

    /// The fonts of a clean Mac do not carry the Nanum names of Apple.
    ///
    /// The downloadable assets of Apple report the Nanum fonts as
    /// "Nanum Myeongjo" and "Nanum Gothic", with a space. Those names are
    /// not on a clean Mac, and the files of the repository call themselves
    /// "NanumMyeongjo" and "NanumGothic". When the family list of the table
    /// names the spelling of Apple ahead of the spelling of the repository,
    /// the writer names a font that a clean Mac does not have, and this
    /// test says so.
    func testTheFontsOfACleanMacDoNotCarryTheNanumNamesOfApple() throws {
        let faces = try Self.cleanMacFaces()
        let names = Set(faces.map { $0.name })
        XCTAssertFalse(names.contains("Nanum Myeongjo"))
        XCTAssertFalse(names.contains("Nanum Gothic"))
        XCTAssertTrue(names.contains("NanumMyeongjo"))
        XCTAssertTrue(names.contains("NanumGothic"))
    }

    /// A document that names the Nanum font of Apple gets the bundled face.
    ///
    /// The name "Nanum Myeongjo" is the name the downloadable assets of
    /// Apple give the Nanum fonts. A Mac that carries those assets has the
    /// name, and the resolver keeps it, so the writer names a font that a
    /// clean Mac does not have. The resolver of a clean Mac does not have
    /// the name, so the writer falls to the face of the repository, whose
    /// file calls itself "NanumMyeongjo". This test writes the same name
    /// with both resolvers and holds the two answers apart, so a change
    /// that lets the name of Apple through the clean resolver fails here.
    func testTheNameOfAppleIsNotKeptByTheCleanMacResolver() throws {
        let map = try FontMapReader.bundled()
        let clean = try Self.cleanMacFaces()
        let all = try SystemFontResolver.installedFonts(fontFolder: Self.fontsFolder)
        let name = "Nanum Myeongjo"

        // The resolver of this Mac keeps the name of Apple, because the
        // assets of Apple are on it.
        var withAll = FontResolver(map: map, installed: all)
        let onThisMac = try withAll.resolve(name: name, weight: .regular).get()
        XCTAssertEqual(
            onThisMac.resolvedName, name,
            "this Mac should have the Nanum font of Apple, so the name is kept"
        )

        // The resolver of a clean Mac does not have the name, so the writer
        // falls to the face of the repository.
        var withClean = FontResolver(map: map, installed: clean)
        let onACleanMac = try withClean.resolve(name: name, weight: .regular).get()
        XCTAssertEqual(
            onACleanMac.resolvedName, "NanumMyeongjo",
            "the resolver of a clean Mac named \(onACleanMac.resolvedName)"
        )
        XCTAssertFalse(
            Set(clean.map { $0.name }).contains(name),
            "the resolver of a clean Mac has the name of Apple"
        )
    }

    /// The Noto families come before the bundled Nanum families.
    ///
    /// The bundled faces are always there, and the Noto fonts are not, so
    /// the order of the two decides which face a document without the
    /// Noto fonts gets. The table of section 10 puts the Noto families
    /// first: a Mac that has them gets them, and a clean Mac gets the
    /// bundled face.
    func testTheNotoFamiliesComeBeforeTheBundledNanumFamilies() throws {
        let map = try FontMapReader.bundled()
        for family in ["serif", "sans"] {
            let names = try XCTUnwrap(map.families[family], "the table has no \(family) family")
            let noto = try XCTUnwrap(
                names.firstIndex(where: { $0.hasPrefix("Noto ") }),
                "the \(family) family names no Noto font"
            )
            for nanum in ["Nanum Myeongjo", "NanumMyeongjo", "Nanum Gothic", "NanumGothic"]
                where names.contains(nanum) {
                XCTAssertLessThan(
                    noto,
                    names.firstIndex(of: nanum)!,
                    "the \(family) family names \(nanum) ahead of its Noto font"
                )
            }
        }
    }

    /// Both spellings of each Nanum family are in the table.
    ///
    /// A Mac with the fonts of the system reports "Nanum Gothic", and the
    /// files of the repository call themselves "NanumGothic". The table
    /// carries both spellings, so a Mac with either one resolves.
    func testBothSpellingsOfEachNanumFamilyAreInTheTable() throws {
        let map = try FontMapReader.bundled()
        let serif = try XCTUnwrap(map.families["serif"])
        let sans = try XCTUnwrap(map.families["sans"])
        XCTAssertTrue(serif.contains("Nanum Myeongjo"))
        XCTAssertTrue(serif.contains("NanumMyeongjo"))
        XCTAssertTrue(sans.contains("Nanum Gothic"))
        XCTAssertTrue(sans.contains("NanumGothic"))
    }
}
