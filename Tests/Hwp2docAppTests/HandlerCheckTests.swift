// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// A system that answers what the test says it answers.
final class StubSystem: SystemActions, HandlerQuerying {
    var defaultHandlers: [String: String] = [:]
    var allHandlers: [String: [String]] = [:]
    var opened: [(URL, String?)] = []
    var revealed: [URL] = []
    var defaultRequests: [String] = []
    var openFailure: Error?

    func defaultHandler(forTypeIdentifier typeIdentifier: String) -> String? {
        defaultHandlers[typeIdentifier]
    }

    func allHandlers(forTypeIdentifier typeIdentifier: String) -> [String] {
        allHandlers[typeIdentifier] ?? []
    }

    func open(_ url: URL, with bundleIdentifier: String?) throws {
        if let openFailure { throw openFailure }
        opened.append((url, bundleIdentifier))
    }

    func revealInFinder(_ url: URL) {
        revealed.append(url)
    }

    func requestDefaultApplication(forTypeIdentifier typeIdentifier: String) -> Error? {
        defaultRequests.append(typeIdentifier)
        return defaultFailure
    }

    /// The error the system gives when the change is refused.
    var defaultFailure: Error?
}

/// The capable handler check. Section 11.
final class HandlerCheckTests: XCTestCase {
    private let docx = DocumentType.docx
    private let pdf = DocumentType.pdf

    func testACapableDefaultIsUsed() {
        let system = StubSystem()
        system.defaultHandlers[docx] = "com.microsoft.Word"
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.docxChoice(), .open(bundleIdentifier: "com.microsoft.Word"))
    }

    func testTextEditAsTheDefaultIsNotCapable() {
        let system = StubSystem()
        system.defaultHandlers[docx] = "com.apple.TextEdit"
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.docxChoice(), .showLocationOnly)
    }

    func testTheFirstCapableApplicationIsUsedWhenTheDefaultIsNotCapable() {
        let system = StubSystem()
        system.defaultHandlers[docx] = "com.apple.TextEdit"
        system.allHandlers[docx] = ["com.apple.TextEdit", "org.libreoffice.script", "com.microsoft.Word"]
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.docxChoice(), .open(bundleIdentifier: "org.libreoffice.script"))
    }

    func testNoCapableApplicationMeansTheLocationIsShown() {
        let system = StubSystem()
        system.defaultHandlers[docx] = "com.apple.TextEdit"
        system.allHandlers[docx] = ["com.apple.TextEdit", "com.apple.Preview"]
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.docxChoice(), .showLocationOnly)
    }

    func testNoHandlerAtAllMeansTheLocationIsShown() {
        let system = StubSystem()
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.docxChoice(), .showLocationOnly)
    }

    func testPDFAlwaysGoesToTheSystemDefault() {
        let system = StubSystem()
        system.defaultHandlers[pdf] = "com.apple.Preview"
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.pdfChoice(), .openWithSystemDefault)
    }

    func testPDFWithNoHandlerShowsTheLocation() {
        let system = StubSystem()
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.pdfChoice(), .showLocationOnly)
    }

    func testTheChoiceFollowsTheFormat() {
        let system = StubSystem()
        system.defaultHandlers[docx] = "com.microsoft.Word"
        system.defaultHandlers[pdf] = "com.apple.Preview"
        let check = HandlerCheck(query: system)
        XCTAssertEqual(check.choice(for: .docx), .open(bundleIdentifier: "com.microsoft.Word"))
        XCTAssertEqual(check.choice(for: .pdf), .openWithSystemDefault)
    }
}

/// The list of the capable applications. Section 11.
final class CapableHandlersTests: XCTestCase {
    func testTheListHoldsTheFiveApplicationsOfTheSpecification() {
        let identifiers = CapableHandlers.standard.bundleIdentifiers
        XCTAssertTrue(identifiers.contains("com.microsoft.Word"))
        XCTAssertTrue(identifiers.contains("com.apple.iWork.Pages"))
        XCTAssertTrue(identifiers.contains("org.libreoffice.script"))
        XCTAssertTrue(identifiers.contains("com.hancom.office.hwp"))
        XCTAssertTrue(identifiers.contains("com.onlyoffice.desktopeditors"))
    }

    func testTheListIsReadFromTheDataFile() throws {
        let url = Bundle.module.url(forResource: "capable_handlers", withExtension: "json")
        XCTAssertNotNil(url, "the data file of the capable applications is in the bundle")
        let handlers = try CapableHandlers.read(contentsOf: url!)
        XCTAssertEqual(handlers.bundleIdentifiers, CapableHandlers.standard.bundleIdentifiers)
    }

    func testAnApplicationThatIsNotOnTheListIsNotCapable() {
        XCTAssertFalse(CapableHandlers.standard.isCapable(bundleIdentifier: "com.apple.TextEdit"))
        XCTAssertFalse(CapableHandlers.standard.isCapable(bundleIdentifier: nil))
        XCTAssertTrue(CapableHandlers.standard.isCapable(bundleIdentifier: "com.microsoft.Word"))
    }
}
