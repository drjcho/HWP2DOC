// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The rule of the choice of the output. Section 11.
final class ChoiceRuleTests: XCTestCase {
    func testARememberedChoiceStartsTheConversionAtOnce() {
        XCTAssertEqual(
            ChoiceRule.decision(remembered: .docx, optionHeld: false),
            .convert(.docx)
        )
    }

    func testTheOptionKeyShowsTheWindowAgain() {
        XCTAssertEqual(
            ChoiceRule.decision(remembered: .docx, optionHeld: true),
            .ask
        )
    }

    func testWithoutARememberedChoiceTheWindowAlwaysComes() {
        XCTAssertEqual(ChoiceRule.decision(remembered: nil, optionHeld: false), .ask)
        XCTAssertEqual(ChoiceRule.decision(remembered: nil, optionHeld: true), .ask)
    }
}
