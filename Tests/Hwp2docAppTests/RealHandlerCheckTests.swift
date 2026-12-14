// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The handler check against the real system of macOS.
///
/// The rules of the handler check are in the library, and the stub in
/// `HandlerCheckTests` holds them. These tests ask the real system of
/// the Mac, so the answers of the system are the answers of the app.
final class RealHandlerCheckTests: XCTestCase {
    /// The type the system opens with TextEdit on a Mac with the usual
    /// applications.
    ///
    /// The DOCX type cannot be put in front of TextEdit on the
    /// development Mac without the confirmation of a user in the screen,
    /// and the default applications of the developer are not to be
    /// changed. The rich text type is the one the system opens with
    /// TextEdit by default, so the rule of section 11 is asked about a
    /// type the system really answers with TextEdit.
    private let typeTextEditOpens = "public.rtf"

    /// The real system asks the default application of a type.
    func testTheRealSystemNamesTheDefaultApplication() {
        let actions = WorkspaceActions()
        let answer = actions.defaultHandler(forTypeIdentifier: typeTextEditOpens)
        XCTAssertEqual(answer, "com.apple.TextEdit")
    }

    /// The real system names every application of a type.
    ///
    /// The order is the order of the system, and it matters: the first
    /// capable application of the list is the one the rule uses.
    func testTheRealSystemNamesEveryApplicationOfTheType() {
        let actions = WorkspaceActions()
        let handlers = actions.allHandlers(forTypeIdentifier: typeTextEditOpens)
        XCTAssertTrue(handlers.contains("com.apple.TextEdit"))
        XCTAssertTrue(handlers.contains("com.microsoft.Word"))
    }

    /// The rule of section 11 with the real system.
    ///
    /// The system answers with TextEdit, which is not on the list of the
    /// capable applications, so the rule looks through the applications
    /// of the type and takes the first capable one. TextEdit is not
    /// chosen.
    ///
    /// The rule of the app itself is asked, through the same seam the app
    /// uses, so the answer of the system is the answer of the rule.
    func testTheRuleDoesNotOpenTheFileInTextEditWhenTheSystemSaysTextEdit() {
        let actions = WorkspaceActions()
        let check = HandlerCheck(query: actions)

        // The answer of the system for the type the system opens with
        // TextEdit.
        let answer = actions.defaultHandler(forTypeIdentifier: typeTextEditOpens)
        XCTAssertEqual(answer, "com.apple.TextEdit")

        // The rule of the app, asked about that type.
        let chosen = check.choice(forTypeIdentifier: typeTextEditOpens)

        switch chosen {
        case .open(let identifier):
            XCTAssertNotEqual(identifier, "com.apple.TextEdit")
            XCTAssertTrue(CapableHandlers.standard.isCapable(bundleIdentifier: identifier))
        case .openWithSystemDefault:
            XCTFail("the rule must not fall back to the default of the system")
        case .showLocationOnly:
            XCTFail("the rule must find a capable application")
        }
    }

    /// The DOCX type on this Mac.
    ///
    /// The default of the DOCX type is a capable application here, so the
    /// rule opens the file with it. The check is on the record of the
    /// development Mac, and it holds whatever the default is.
    func testTheDocxTypeHasACapableDefaultOrACapableApplication() {
        let actions = WorkspaceActions()
        let check = HandlerCheck(query: actions)
        let choice = check.docxChoice()

        switch choice {
        case .open(let identifier):
            XCTAssertTrue(
                CapableHandlers.standard.isCapable(bundleIdentifier: identifier),
                "the app must not open a DOCX with an application that cannot open it"
            )
            XCTAssertNotEqual(identifier, "com.apple.TextEdit")
        case .showLocationOnly:
            // No capable application is on this Mac. The rule then shows
            // the location of the file and does not open it, which is
            // what section 11 asks for.
            XCTAssertFalse(choice.opensTheFile)
        case .openWithSystemDefault:
            XCTFail("the DOCX must not be opened with the default of the system")
        }
    }
}
