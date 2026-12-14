// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The tests of the privacy document.
///
/// The document is in the root of the repository and in the resources of
/// the app, and the two copies are the same text. A change in one and
/// not in the other is a defect, so the test holds them together.
final class PrivacyDocumentTests: XCTestCase {
    /// The root of the package.
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
    }

    /// The text of the document of the root.
    private func rootDocument() throws -> String {
        try String(contentsOf: root.appendingPathComponent("PRIVACY.md"), encoding: .utf8)
    }

    /// The text of the document of the bundle.
    private func bundleDocument() throws -> String {
        try String(
            contentsOf: root.appendingPathComponent("App/HWP2DOC/Resources/PRIVACY.md"),
            encoding: .utf8
        )
    }

    func testTheTwoCopiesOfTheDocumentAreTheSame() throws {
        XCTAssertEqual(try rootDocument(), try bundleDocument())
    }

    func testTheDocumentNamesTheAddressOfTheRequest() throws {
        /// The address of the request is personal data under many laws,
        /// so the document has to say so plainly.
        let text = try rootDocument()
        XCTAssertTrue(text.contains("records the address"))
        XCTAssertTrue(text.contains("IP address"))
    }

    func testTheDocumentNamesTheContactAddress() throws {
        let text = try rootDocument()
        XCTAssertTrue(text.contains("app@academetry.ai"))
    }

    func testTheDocumentNamesTheRetention() throws {
        let text = try rootDocument()
        XCTAssertTrue(text.contains("365 days"))
    }

    func testTheDocumentNamesTheOtherRequestOfTheApp() throws {
        /// The document names the one other request the app makes, so
        /// the reader is not surprised by it.
        let text = try rootDocument()
        XCTAssertTrue(text.contains("check for a newer version"))
        XCTAssertTrue(text.contains("academetry.ai/hwp2doc/latest.json"))
    }

    func testTheDocumentSaysHowToAskForTheDeletion() throws {
        let text = try rootDocument()
        XCTAssertTrue(text.contains("install_id"))
        XCTAssertTrue(text.contains("Deleting the data"))
    }

    func testTheDocumentSaysWhatIsNeverCollected() throws {
        let text = try rootDocument()
        for name in ["serial number", "hardware UUID", "MAC address",
                     "document content", "document passwords"]
        {
            XCTAssertTrue(text.contains(name), "the document does not name \(name)")
        }
    }
}
