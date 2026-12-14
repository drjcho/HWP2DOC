// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The strings of the app. Section 11.
///
/// The app is in Korean and in English, and every string the user sees
/// is in a string catalog.
final class StringCatalogTests: XCTestCase {
    /// The folder of the resources of the app.
    private var resources: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
            .appendingPathComponent("App/HWP2DOC/Resources")
    }

    /// The keys of a catalog.
    private func keys(of catalog: String) throws -> [String] {
        let url = resources
            .appendingPathComponent("\(catalog).lproj")
            .appendingPathComponent("Localizable.strings")
        let text = try String(contentsOf: url, encoding: .utf8)
        var keys: [String] = []
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\"") else { continue }
            let rest = trimmed.dropFirst()
            guard let end = rest.firstIndex(of: "\"") else { continue }
            keys.append(String(rest[..<end]))
        }
        return keys
    }

    /// Both catalogs hold the same keys.
    ///
    /// A key that is in one catalog and not in the other shows the key
    /// in the screen of that language.
    func testBothCatalogsHoldTheSameKeys() throws {
        let english = try keys(of: "en")
        let korean = try keys(of: "ko")
        XCTAssertFalse(english.isEmpty)
        XCTAssertEqual(
            Set(english).sorted(), Set(korean).sorted(),
            "the two catalogs must hold the same keys"
        )
    }

    /// Every key of the catalog is used by the app.
    ///
    /// A key that nothing reads is a string the user never sees, or a
    /// key that was renamed and the old one was left behind.
    func testEveryKeyOfTheCatalogIsUsed() throws {
        let app = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
            .appendingPathComponent("App/HWP2DOC")

        var text = ""
        let files = try FileManager.default.contentsOfDirectory(
            at: app, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "swift" {
            text += try String(contentsOf: file, encoding: .utf8)
        }

        for key in try keys(of: "en") {
            XCTAssertTrue(
                text.contains("\"\(key)\""),
                "the key \(key) is in the catalog but nothing reads it"
            )
        }
    }

    /// The views hold no string of their own.
    ///
    /// A string that is written in a view is not in a catalog, so it
    /// does not come in Korean.
    func testTheViewsHoldNoStringOfTheirOwn() throws {
        let app = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
            .appendingPathComponent("App/HWP2DOC")

        // The calls of the views that show a string to the user.
        let calls = ["addLabel(\"", "makeButton(\"", "labelWithString(\"", "withTitle: \""]
        // The literals that are not strings the user sees.
        let allowed = [
            "ai.academetry", "org.openxmlformats", "com.adobe", "org.hancom",
            "https://", "Localizable", "HWP2DOC", ".lproj", ".md", ".swift",
            "PdfEnabled", "PRIVACY", "settings.updateCheckEnabled"
        ]

        let files = try FileManager.default.contentsOfDirectory(
            at: app, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "swift" {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in source.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                // The comments are not the screen of the user.
                if trimmed.hasPrefix("//") { continue }
                for call in calls where trimmed.contains(call) {
                    XCTAssertTrue(
                        allowed.contains { trimmed.contains($0) },
                        "\(file.lastPathComponent): \(trimmed)"
                    )
                }
            }
        }
    }
}
