// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The tests of the build without the compliance module.
///
/// The build of the app carries the flag in its `Info.plist`, and the
/// tests read the flag from the built app when there is one. The check is
/// that a build without the flag has no code that could make the request
/// of the report.
final class ComplianceBuildTests: XCTestCase {
    /// The flag of the built app, when the app has been built.
    ///
    /// The path is the build directory of the project, and the tests find
    /// the app there. When the app is not built, the tests use the flag
    /// of the configuration of the library, which is the same decision.
    private func builtFlag() -> Bool? {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let candidates = [
            root.appendingPathComponent(".build/release/HWP2DOC.app"),
            root.appendingPathComponent(".build/debug/HWP2DOC.app"),
        ]
        for candidate in candidates {
            let plist = candidate.appendingPathComponent("Contents/Info.plist")
            guard let data = try? Data(contentsOf: plist),
                  let object = try? PropertyListSerialization.propertyList(
                      from: data, options: [], format: nil
                  ) as? [String: Any]
            else {
                continue
            }
            if let value = object["ComplianceEnabled"] as? String {
                return value == "YES" || value == "true" || value == "1"
            }
            if let value = object["ComplianceEnabled"] as? Bool {
                return value
            }
        }
        return nil
    }

    /// A payload for the tests.
    private static func aPayload() -> CompliancePayload {
        CompliancePayload(
            app: "HWP2DOC", version: "1.0.0", build: "100", installID: "",
            os: "macOS 15.0", model: "MacBookPro18,3", arch: "arm64",
            locale: "ko_KR", timezone: "Asia/Seoul", managed: false,
            mdmHost: "", directoryDomain: "", dnsSearch: [],
            declaredUse: .personal, noticeVersion: "1"
        )
    }

    /// The counter of the requests.
    private actor Counter {
        private var bodies: [Data] = []

        func record(_ body: Data) {
            bodies.append(body)
        }

        var count: Int {
            bodies.count
        }
    }

    func testABuildWithoutTheFlagSendsNothing() async throws {
        let enabled = builtFlag() ?? AppConfiguration.current.complianceInBuild
        guard !enabled else {
            throw XCTSkip("the app under test has the compliance module")
        }
        // A flow of a build without the module sends nothing, whatever
        // the answer of the notice is.
        let recorder = Counter()
        let flow = ComplianceFlow(
            enabledInBuild: false,
            declinePolicy: .block,
            buildPayload: { ComplianceBuildTests.aPayload() },
            installer: ComplianceInstaller(
                endpoint: URL(string: "https://example.test/v1/install"),
                send: { _, body in
                    await recorder.record(body)
                    return 204
                }
            )
        )
        let agreed = ComplianceAnswer(agreed: true, declaredUse: .personal)
        let result = await flow.send(answer: agreed, installID: "abc")
        XCTAssertFalse(result.sent)
        let requests = await recorder.count
        XCTAssertEqual(requests, 0)
    }

    func testTheFlowOfTheLibraryRefusesWhenTheBuildHasNoModule() {
        let flow = ComplianceFlow(enabledInBuild: false)
        XCTAssertFalse(flow.maySend(answer: ComplianceAnswer(agreed: true, declaredUse: .personal)))
        XCTAssertFalse(flow.maySend(answer: nil))
    }

    func testTheFlowOfTheLibrarySendsWhenTheBuildHasTheModule() async throws {
        let recorder = Counter()
        let flow = ComplianceFlow(
            enabledInBuild: true,
            declinePolicy: .block,
            buildPayload: { ComplianceBuildTests.aPayload() },
            installer: ComplianceInstaller(
                endpoint: URL(string: "https://example.test/v1/install"),
                send: { _, body in
                    await recorder.record(body)
                    return 204
                }
            )
        )
        let agreed = ComplianceAnswer(agreed: true, declaredUse: .personal)
        let result = await flow.send(answer: agreed, installID: "abc")
        XCTAssertTrue(result.sent)
        let requests = await recorder.count
        XCTAssertEqual(requests, 1)
    }
}
