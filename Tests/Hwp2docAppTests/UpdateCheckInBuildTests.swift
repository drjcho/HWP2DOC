// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The update check of the development build. Section 11.
final class UpdateCheckInBuildTests: XCTestCase {
    /// The root of the package.
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
    }

    /// The check is off in this build.
    ///
    /// The check may fire only after the notice of the first launch has
    /// been answered, and the build decides whether it is in the app at
    /// all. The development build has it off, so the check does not fire
    /// on a development Mac.
    ///
    /// The value is read from the project of the app and not from the
    /// bundle of the test: the bundle of the test holds no key, so a read
    /// of it would say "off" whatever the build says.
    func testTheUpdateCheckIsOffInTheBuildOfThisProject() throws {
        let project = root
            .appendingPathComponent("App/HWP2DOC.xcodeproj/project.xcproj")
        let source = try String(contentsOf: project, encoding: .utf8)
        XCTAssertTrue(
            source.contains("\"UPDATE_CHECK_ENABLED\": \"NO\""),
            "the build must have the update check off"
        )
        // The setting is not turned on in any configuration of the
        // project: the check must not fire in the development build.
        XCTAssertFalse(
            source.contains("\"UPDATE_CHECK_ENABLED\": \"YES\""),
            "no configuration of the project may turn the update check on"
        )
    }

    /// The app asks the build before the check runs.
    ///
    /// The gate has to be in the path of the check, not in a comment: the
    /// check must not run when the build says it is not there.
    func testTheAppAsksTheBuildBeforeTheCheckRuns() throws {
        let delegate = root.appendingPathComponent("App/HWP2DOC/AppDelegate.swift")
        let source = try String(contentsOf: delegate, encoding: .utf8)
        XCTAssertTrue(
            source.contains("guard AppConfiguration.current.updateCheckInBuild else { return }"),
            "the check must be behind the gate of the build"
        )
    }
}
