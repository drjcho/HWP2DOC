// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxLayout

/// The system font resolver. Section 10.
///
/// These tests ask the Mac what fonts it has. The Mac is the only place
/// where the answer lives, so the resolver is proved here and the rules it
/// feeds are proved in the tests of `HwpxKit`.
final class SystemFontResolverTests: XCTestCase {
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

    /// The Mac has fonts, and the families of the table are among them or
    /// the bundled files supply them.
    func testTheMacHasFonts() throws {
        let faces = SystemFontResolver.faces()
        XCTAssertFalse(faces.isEmpty)
        XCTAssertTrue(faces.contains { $0.name == "Times New Roman" })
    }

    /// The bundled fonts are found through the font folder, and they are
    /// registered for this process only.
    func testTheBundledFontsAreFoundThroughTheFontFolder() throws {
        let faces = try SystemFontResolver.installedFonts(fontFolder: Self.fontsFolder)
        let names = Set(faces.map { $0.name })
        XCTAssertTrue(
            names.contains("NanumGothic") || names.contains("Nanum Gothic"),
            "the bundled Nanum font was not found: \(names.sorted().prefix(20))"
        )
        let regular = faces.contains { $0.name == "NanumGothic" && $0.weight == .regular }
        let bold = faces.contains { $0.name == "NanumGothic" && $0.weight == .bold }
        XCTAssertTrue(regular, "the regular face of NanumGothic was not found")
        XCTAssertTrue(bold, "the bold face of NanumGothic was not found")
    }

    /// The font folder holds the four files of the two families, and the
    /// license text of each.
    func testTheFontsFolderHoldsTheFourFilesAndTheirLicenses() throws {
        let files = try FileManager.default.contentsOfDirectory(
            at: Self.fontsFolder,
            includingPropertiesForKeys: nil
        ).map { $0.lastPathComponent }.sorted()
        XCTAssertEqual(
            files,
            [
                "NanumGothic-OFL.txt",
                "NanumGothic.ttf",
                "NanumGothicBold.ttf",
                "NanumMyeongjo-OFL.txt",
                "NanumMyeongjo.ttf",
                "NanumMyeongjoBold.ttf",
                "README.md",
            ]
        )
        var bytes = 0
        for name in files where name.hasSuffix(".ttf") {
            let data = try Data(contentsOf: Self.fontsFolder.appendingPathComponent(name))
            bytes += data.count
        }
        XCTAssertLessThan(bytes, 30 * 1024 * 1024, "the bundled fonts are over 30 MB")
    }

    /// A folder that is not there is an error of its own.
    func testAFolderThatIsNotThereIsAnError() {
        let missing = URL(fileURLWithPath: "/tmp/hwp2doc-no-such-font-folder")
        XCTAssertThrowsError(try SystemFontResolver.register(folder: missing)) { error in
            XCTAssertEqual(error as? SystemFontResolver.ResolverError, .noSuchFolder(missing.path))
        }
    }

    /// The options build a resolver with the fonts of the Mac and of the
    /// folder.
    func testTheOptionsBuildAResolver() throws {
        let options = FontOptions(mode: .resolved, fontFolder: Self.fontsFolder)
        let resolver = try options.resolver()
        let unwrapped = try XCTUnwrap(resolver)
        XCTAssertFalse(unwrapped.installed.isEmpty)
        XCTAssertEqual(unwrapped.map.version, 1)
    }

    /// The original mode has no resolver, so the names of the document are
    /// written untouched.
    func testTheOriginalModeHasNoResolver() throws {
        let options = FontOptions(mode: .original)
        XCTAssertNil(try options.resolver())
    }
}
