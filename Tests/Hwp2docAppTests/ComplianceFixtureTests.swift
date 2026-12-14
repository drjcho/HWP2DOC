// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The tests that hold the payload of the app against the payload of the
/// server.
///
/// The two sides are written in two languages, so the check that the
/// server takes what the app sends is made with a fixture: the app writes
/// the payload of a machine into a file, and the test of the server reads
/// the same file. The fixture is written by the app and is checked by the
/// server, so a field that is added on one side and not on the other is
/// caught by the suite of the other side.
final class ComplianceFixtureTests: XCTestCase {
    /// The path of the fixture the server reads.
    ///
    /// The path is inside the folder of the tests of the server, so the
    /// test of the server finds the file that the app wrote.
    static var fixtureURL: URL? {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Server/tests/fixtures/app_payload.json")
    }

    /// The payload of a machine, as the app writes it.
    private func aPayload() -> CompliancePayload {
        CompliancePayload(
            app: "HWP2DOC",
            version: "1.0.0",
            build: "100",
            installID: "0123456789abcdef0123456789abcdef",
            os: "macOS 15.0",
            model: "MacBookPro18,3",
            arch: "arm64",
            locale: "ko_KR",
            timezone: "Asia/Seoul",
            managed: true,
            mdmHost: "mdm.example.com",
            directoryDomain: "corp.example.com",
            dnsSearch: ["corp.example.com", "example.com"],
            declaredUse: .noncommercialOrg,
            noticeVersion: "1"
        )
    }

    func testTheFixtureHoldsThePayloadOfTheApp() throws {
        let url = try XCTUnwrap(ComplianceFixtureTests.fixtureURL)
        // The server lives in the private repository; the public one has
        // no folder to write the fixture into.
        guard FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) else {
            throw XCTSkip("the compliance server is not in this repository")
        }
        let payload = aPayload()
        let object = payload.jsonObject
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        try data.write(to: url)
    }

    func testTheFixtureHoldsTheKeySetOfTheTable() throws {
        let url = try XCTUnwrap(ComplianceFixtureTests.fixtureURL)
        // The server lives in the private repository; the public one has
        // no folder to write the fixture into.
        guard FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) else {
            throw XCTSkip("the compliance server is not in this repository")
        }
        let payload = aPayload()
        XCTAssertEqual(Set(payload.jsonObject.keys), Set(CompliancePayload.fieldNames))

        // The file that the server reads holds the same keys.
        let data = try Data(contentsOf: url)
        let decoded = try JSONSerialization.jsonObject(with: data)
        let object = try XCTUnwrap(decoded as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(CompliancePayload.fieldNames))
    }

    func testThePayloadOfTheAppHoldsNoNameThatIsNeverCollected() {
        let payload = aPayload()
        let keys = Set(payload.jsonObject.keys)
        for name in CompliancePayload.neverCollected {
            XCTAssertFalse(keys.contains(name), "the payload holds \(name)")
        }
    }
}
