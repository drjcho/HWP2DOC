// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The rule of the default application. Section 11.
final class DefaultApplicationRuleTests: XCTestCase {
    func testTheDefaultIsNotChangedWithoutTheUserSayingSo() {
        XCTAssertFalse(DefaultApplicationRule.mayChange(confirmed: false))
    }

    func testTheDefaultIsChangedWhenTheUserSaysSo() {
        XCTAssertTrue(DefaultApplicationRule.mayChange(confirmed: true))
    }
}

/// The request of the default application reaches the system only after the
/// user said so.
final class DefaultApplicationRequestTests: XCTestCase {
    func testTheRequestIsMadeForTheTypeOfTheDocument() {
        let system = StubSystem()
        _ = system.requestDefaultApplication(forTypeIdentifier: DocumentType.hwpx)
        XCTAssertEqual(system.defaultRequests, ["ai.academetry.hwpx"])
    }

    func testTheErrorOfTheSystemIsHandedBack() {
        let system = StubSystem()
        system.defaultFailure = NSError(domain: "test", code: 1)
        let failure = system.requestDefaultApplication(forTypeIdentifier: DocumentType.hwpx)
        XCTAssertNotNil(failure)
    }
}
