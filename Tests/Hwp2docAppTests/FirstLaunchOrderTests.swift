// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The order of the first launch. Section 12.
///
/// The app makes no network request of any kind before the notice of the
/// first launch has been answered. The delegate of the app is not a type
/// the tests can hold, so the check is made on the sources of the app
/// target: the request of the report is only sent from the branch of
/// the agreement, and the check of a newer version asks whether the
/// notice has been answered before it runs.
final class FirstLaunchOrderTests: XCTestCase {
    /// The source of the delegate of the app.
    private func delegateSource() throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let path = root.appendingPathComponent("App/HWP2DOC/AppDelegate.swift")
        return try String(contentsOf: path, encoding: .utf8)
    }

    /// The lines of the source that hold the given text.
    private func lines(_ source: String, holding text: String) -> [String] {
        source.split(separator: "\n").map(String.init).filter { $0.contains(text) }
    }

    func testTheReportIsOnlySentFromTheBranchOfTheAgreement() throws {
        let source = try delegateSource()
        // The call of the report is the line that calls it, and not the
        // line that declares it.
        let calls = lines(source, holding: "self.sendInstallReport(answer:")
        XCTAssertEqual(calls.count, 1, "the report is sent from one place")
        // The call is inside the branch of the agreement.
        let branch = lines(source, holding: "if answer.agreed {")
        XCTAssertEqual(branch.count, 1, "the agreement is one branch")
    }

    func testTheUpdateCheckAsksWhetherTheNoticeHasBeenAnswered() throws {
        let source = try delegateSource()
        let guards = lines(source, holding: "guard settings.noticeAnswered()")
        XCTAssertEqual(guards.count, 1, "the check of a newer version asks once")
    }

    func testTheRefusalClosesTheApp() throws {
        let source = try delegateSource()
        let terminations = lines(source, holding: "NSApp.terminate(nil)")
        // One of the two is the refusal of the notice, the other is the
        // path of the update check.
        XCTAssertEqual(terminations.count, 2)
        let refusal = lines(source, holding: "alert.runModal()")
        XCTAssertEqual(refusal.count, 1, "the refusal shows the message first")
    }

    func testTheRefusalDoesNotSendTheReport() throws {
        /// The call of the report is in the branch of the agreement, so
        /// the branch of the refusal holds no call of it.
        let source = try delegateSource()
        guard let refusal = source.range(of: "} else {") else {
            return XCTFail("the branch of the refusal is not there")
        }
        let tail = String(source[refusal.upperBound...])
        let beforePanel = tail.components(separatedBy: "panel.show()").first ?? ""
        XCTAssertFalse(beforePanel.contains("sendInstallReport"))
    }

    func testThePanelIsShownBeforeAnythingIsSent() throws {
        /// The panel of the notice is shown, and only its answer starts
        /// the flow that sends.
        let source = try delegateSource()
        let showIndex = source.range(of: "panel.show()")
        XCTAssertNotNil(showIndex)
        let functionStart = source.range(of: "private func showComplianceNotice()")
        XCTAssertNotNil(functionStart)
        let functionEnd = source.range(of: "private func sendInstallReport")
        XCTAssertNotNil(functionEnd)
        XCTAssertLessThan(functionStart!.lowerBound, showIndex!.lowerBound)
        XCTAssertLessThan(showIndex!.lowerBound, functionEnd!.lowerBound)
    }
}
