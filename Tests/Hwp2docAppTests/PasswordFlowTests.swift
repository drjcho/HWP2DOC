// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The password of a protected file. Section 11.
final class PasswordFlowTests: XCTestCase {
    /// The failure of a wrong password says the password was wrong.
    ///
    /// The app shows a short message the next time the prompt comes, so
    /// the user knows the password did not work. The message is only
    /// shown when the failure says the password was wrong, and not when
    /// the file only needed one.
    func testAWrongPasswordIsToldApartFromAMissingOne() {
        let wrong = ConversionFailure.wrongPassword(fileName: "a.hwpx")
        let missing = ConversionFailure.passwordRequired(fileName: "a.hwpx")
        XCTAssertTrue(wrong.needsPassword)
        XCTAssertTrue(wrong.wasWrongPassword)
        XCTAssertTrue(missing.needsPassword)
        XCTAssertFalse(missing.wasWrongPassword)
    }
}
