// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CryptoKit
import Foundation
import XCTest

/// The notice of the bundled fonts. Section 13.
///
/// The notice names every bundled file with its version, its source, its
/// checksum and its license, and the license text of each family is in the
/// folder of the fonts.
final class NoticeTests: XCTestCase {
    /// The root of the package.
    static var root: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .path
    }

    /// The notice of the project.
    var notice: String {
        let path = URL(fileURLWithPath: Self.root).appendingPathComponent("NOTICE.md")
        return (try? String(contentsOf: path, encoding: .utf8)) ?? ""
    }

    /// The four files of the bundled fonts.
    static let fontFiles = [
        "Fonts/NanumGothic.ttf",
        "Fonts/NanumGothicBold.ttf",
        "Fonts/NanumMyeongjo.ttf",
        "Fonts/NanumMyeongjoBold.ttf",
    ]

    /// The notice names every bundled file.
    func testTheNoticeNamesEveryBundledFile() {
        for file in Self.fontFiles {
            XCTAssertTrue(
                notice.contains(file),
                "the notice does not name \(file)"
            )
        }
    }

    /// The checksum of the notice is the checksum of the file.
    func testTheChecksumsOfTheNoticeAreTheChecksumsOfTheFiles() throws {
        for file in Self.fontFiles {
            let path = URL(fileURLWithPath: Self.root).appendingPathComponent(file)
            let data = try Data(contentsOf: path)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            XCTAssertTrue(
                notice.contains(digest),
                "the notice does not carry the checksum of \(file)"
            )
        }
    }

    /// The notice names the source of every file and the license of every
    /// family.
    func testTheNoticeCarriesTheSourceAndTheLicense() {
        XCTAssertTrue(notice.contains("https://hangeul.naver.com/"))
        XCTAssertTrue(notice.contains("SIL Open Font License 1.1"))
        XCTAssertTrue(notice.contains("Fonts/NanumGothic-OFL.txt"))
        XCTAssertTrue(notice.contains("Fonts/NanumMyeongjo-OFL.txt"))
    }

    /// The notice carries the full license text of each family.
    ///
    /// Section 13 asks for the complete text of the license of every
    /// bundled family in the notice, not only a pointer to the file that
    /// holds it. The text in the notice must be the text of the file, word
    /// for word.
    func testTheNoticeCarriesTheFullLicenseTextOfEachFamily() throws {
        let folder = URL(fileURLWithPath: Self.root).appendingPathComponent("Fonts")
        for family in ["NanumGothic", "NanumMyeongjo"] {
            let name = "\(family)-OFL.txt"
            let path = folder.appendingPathComponent(name)
            let text = try String(contentsOf: path, encoding: .utf8)
                .trimmingCharacters(in: .newlines)
            XCTAssertTrue(
                notice.contains(text),
                "the notice does not carry the full text of \(name)"
            )
            XCTAssertTrue(
                notice.contains("SIL OPEN FONT LICENSE"),
                "the notice does not carry the license of \(family)"
            )
            XCTAssertTrue(
                notice.contains("Version 1.1 - 26 February 2007"),
                "the notice does not carry the version of the license of \(family)"
            )
            XCTAssertTrue(
                notice.contains("with Reserved Font Name \(family)."),
                "the notice does not carry the reserved font name of \(family)"
            )
            XCTAssertTrue(
                notice.contains("NAVER Corporation"),
                "the notice does not carry the copyright of \(family)"
            )
        }
    }

    /// The notice says that the Hancom fonts are not part of the software.
    func testTheNoticeSaysTheHancomFontsAreNotPartOfTheSoftware() {
        XCTAssertTrue(notice.contains("Hancom fonts are **not** part of this software"))
        XCTAssertTrue(notice.contains("함초롬바탕"))
        XCTAssertTrue(notice.contains("함초롬돋움"))
    }

    /// The license text of each family is in the folder of the fonts, and it
    /// is the license the notice names.
    func testTheLicenseTextOfEachFamilyIsInTheFolder() throws {
        let folder = URL(fileURLWithPath: Self.root).appendingPathComponent("Fonts")
        for family in ["NanumGothic", "NanumMyeongjo"] {
            let path = folder.appendingPathComponent("\(family)-OFL.txt")
            let text = try String(contentsOf: path, encoding: .utf8)
            XCTAssertTrue(text.contains("SIL OPEN FONT LICENSE"), path.lastPathComponent)
            XCTAssertTrue(text.contains("Version 1.1 - 26 February 2007"), path.lastPathComponent)
            XCTAssertTrue(text.contains("with Reserved Font Name \(family)."), path.lastPathComponent)
            XCTAssertTrue(text.contains("NAVER Corporation"), path.lastPathComponent)
        }
    }

    /// The bundled fonts are under 30 MB together.
    func testTheBundledFontsAreUnderThirtyMegabytes() throws {
        var bytes = 0
        for file in Self.fontFiles {
            let path = URL(fileURLWithPath: Self.root).appendingPathComponent(file)
            bytes += try Data(contentsOf: path).count
        }
        XCTAssertLessThan(bytes, 30 * 1024 * 1024, "the bundled fonts are over 30 MB")
        XCTAssertEqual(bytes, 17_357_120, "the size of the bundled fonts changed")
    }
}
