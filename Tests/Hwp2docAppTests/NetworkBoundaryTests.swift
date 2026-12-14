// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The network of the app. Section 11 and section 12.
///
/// The app makes two requests of its own: the check of a newer version,
/// and the report of the installation that the license compliance needs.
/// Everything else is on the Mac. The requests are looked for in the
/// sources, so a request that is added anywhere else is found here.
final class NetworkBoundaryTests: XCTestCase {
    /// The sources of the library of the app.
    private func librarySources() throws -> [String: String] {
        try sources(in: "Sources/Hwp2docApp")
    }

    /// The sources of the app target.
    private func appSources() throws -> [String: String] {
        try sources(in: "App/HWP2DOC")
    }

    /// The sources of a folder.
    private func sources(in folder: String) throws -> [String: String] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
            .appendingPathComponent(folder)
        var sources: [String: String] = [:]
        let files = try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "swift" {
            sources[file.lastPathComponent] = try String(contentsOf: file, encoding: .utf8)
        }
        XCTAssertFalse(sources.isEmpty)
        return sources
    }

    /// The conversion does not touch the network.
    ///
    /// The conversion reads a file and writes a file. A URLSession in
    /// the library would be a request the app makes without the user
    /// knowing, so the library holds none.
    func testTheLibraryHoldsNoSession() throws {
        let sources = try librarySources()
        // The update check is the one part of the library that makes a
        // request, and it is the part the settings window shows.
        for (name, source) in sources where name != "UpdateCheck.swift" {
            XCTAssertFalse(
                source.contains("URLSession"),
                "\(name) holds a session: the app makes a request the user does not know of"
            )
            XCTAssertFalse(
                source.contains("URLRequest"),
                "\(name) holds a request: the app makes a request the user does not know of"
            )
        }
    }

    /// The app target holds one request, and it is the one of the report.
    ///
    /// The request of the report of the installation is the second
    /// request of the app next to the check of a newer version. It lives
    /// in the app target, because the library of the app holds no
    /// session.
    func testTheAppTargetHoldsTheRequestOfTheReportOnly() throws {
        let sources = try appSources()
        for (name, source) in sources where name != "ComplianceSupport.swift" {
            XCTAssertFalse(
                source.contains("URLSession"),
                "\(name) holds a session: the app makes a request the user does not know of"
            )
            XCTAssertFalse(
                source.contains("URLRequest"),
                "\(name) holds a request: the app makes a request the user does not know of"
            )
        }
    }

    /// The request of the report carries the payload and nothing else.
    ///
    /// The request carries the type of the content, the name of the app
    /// and the body. It carries no cookie, so the answer leaves none
    /// behind either.
    func testTheRequestOfTheReportCarriesNoCookie() throws {
        let sources = try appSources()
        let source = try XCTUnwrap(sources["ComplianceSupport.swift"])
        XCTAssertTrue(source.contains("URLRequest(url: url)"))
        XCTAssertTrue(source.contains("httpCookieStorage = nil"))
        XCTAssertTrue(source.contains("httpCookieAcceptPolicy = .never"))
        // The timeout of the request is five seconds.
        XCTAssertTrue(source.contains("timeoutInterval = 5"))
    }

    /// The check of a newer version carries nothing but the request.
    ///
    /// The request carries nothing but the request itself: no install
    /// id, no version, no address.
    func testTheUpdateCheckSendsNothingButTheRequest() throws {
        let sources = try librarySources()
        let source = try XCTUnwrap(sources["UpdateCheck.swift"])
        XCTAssertTrue(source.contains("URLRequest(url: url)"))
        // The headers of the request are not touched, so nothing is
        // added to the request.
        XCTAssertFalse(source.contains("setValue"))
        XCTAssertFalse(source.contains("httpBody"))
        XCTAssertFalse(source.contains("addValue"))
        // The install id is never in the request.
        XCTAssertFalse(source.contains("installID"))
        XCTAssertFalse(source.contains("installId"))
    }

    /// The check runs at most once a day.
    func testTheCheckRunsAtMostOnceADay() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(UpdateSchedule.mayRun(lastCheck: nil, now: now))
        XCTAssertFalse(
            UpdateSchedule.mayRun(lastCheck: now.addingTimeInterval(-60), now: now)
        )
        XCTAssertTrue(
            UpdateSchedule.mayRun(
                lastCheck: now.addingTimeInterval(-UpdateSchedule.interval - 1),
                now: now
            )
        )
    }
}
