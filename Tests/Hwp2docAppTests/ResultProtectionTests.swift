// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import Hwp2docApp

/// The result panel of a protected file. Section 11.
final class ResultProtectionTests: XCTestCase {
    /// The source of the app.
    private var app: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
            .appendingPathComponent("App/HWP2DOC")
    }

    /// The text of every Swift file of the app.
    private func appText() throws -> String {
        var text = ""
        let files = try FileManager.default.contentsOfDirectory(
            at: app, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "swift" {
            text += try String(contentsOf: file, encoding: .utf8)
        }
        return text
    }

    /// The value of a key of a catalog.
    private func string(_ key: String, in catalog: String) throws -> String {
        let url = app
            .appendingPathComponent("Resources")
            .appendingPathComponent("\(catalog).lproj")
            .appendingPathComponent("Localizable.strings")
        let text = try String(contentsOf: url, encoding: .utf8)
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\"\(key)\"") else { continue }
            let rest = trimmed.dropFirst(key.count + 2)
            guard let start = rest.firstIndex(of: "\""),
                  let end = rest[rest.index(after: start)...].firstIndex(of: "\"") else {
                continue
            }
            return String(rest[start...end])
        }
        return ""
    }

    /// A protected source makes the outcome say the output is not protected.
    ///
    /// Section 11: the converted file is not password protected, and the
    /// result panel says so in one line, so the user can decide where to
    /// keep the file. The flag comes from the conversion, not from the
    /// panel, so the panel cannot show the line for a file that was never
    /// protected.
    func testTheOutcomeOfAProtectedSourceSaysSo() {
        let protectedOutcome = ConversionOutcome(
            outputURL: URL(fileURLWithPath: "/tmp/a.docx"),
            destination: .nextToSource,
            report: ConversionReport(),
            fontSubstitutions: 0,
            reportText: "",
            sourceWasProtected: true
        )
        let plainOutcome = ConversionOutcome(
            outputURL: URL(fileURLWithPath: "/tmp/b.docx"),
            destination: .nextToSource,
            report: ConversionReport(),
            fontSubstitutions: 0,
            reportText: ""
        )
        XCTAssertTrue(protectedOutcome.sourceWasProtected)
        XCTAssertFalse(plainOutcome.sourceWasProtected)
    }

    /// The result panel shows the line when the source was protected.
    ///
    /// The line is the one thing that tells the user the converted file is
    /// not protected. Without it the user has to trust the app.
    func testTheResultPanelShowsTheLineForAProtectedSource() throws {
        let panels = try String(
            contentsOf: app.appendingPathComponent("Panels.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(
            panels.contains("Text.resultNotProtected"),
            "the result panel must show the line that the output is not password protected"
        )
        XCTAssertTrue(
            panels.contains("sourceWasProtected"),
            "the result panel must show the line only for a source that was protected"
        )
    }

    /// The line has a string in both catalogs.
    ///
    /// The line is shown only when the source was protected. Without the
    /// string the panel would show an empty line.
    func testTheLineHasAStringInBothCatalogs() throws {
        let english = try string("result.notProtected", in: "en")
        let korean = try string("result.notProtected", in: "ko")
        XCTAssertFalse(english.isEmpty, "the English catalog must hold the line")
        XCTAssertFalse(korean.isEmpty, "the Korean catalog must hold the line")
        XCTAssertTrue(english.contains("password"))
    }

    /// The app reads the key of the line.
    ///
    /// A key that nothing reads is a line the user never sees.
    func testTheAppReadsTheKeyOfTheLine() throws {
        XCTAssertTrue(try appText().contains("\"result.notProtected\""))
    }
}
