// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The tests of the compliance module.
///
/// No test of this file touches the network: the sender is a double that
/// records what it was given.
final class CompliancePayloadTests: XCTestCase {
    /// A payload that the tests use.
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
            managed: false,
            mdmHost: "",
            directoryDomain: "",
            dnsSearch: [],
            declaredUse: .personal,
            noticeVersion: "1"
        )
    }

    func testTheKeysAreExactlyTheOnesOfTheTableOfSection12() {
        XCTAssertEqual(
            Set(aPayload().jsonObject.keys),
            Set(CompliancePayload.fieldNames)
        )
        XCTAssertEqual(CompliancePayload.fieldNames.count, 15)
    }

    func testTheKeysAreInTheOrderOfTheTable() {
        XCTAssertEqual(
            CompliancePayload.fieldNames,
            [
                "app", "version", "build", "install_id", "os", "model", "arch",
                "locale", "timezone", "managed", "mdm_host", "directory_domain",
                "dns_search", "declared_use", "notice_version",
            ]
        )
    }

    func testNoNameThatIsNeverCollectedIsInThePayload() {
        let keys = Set(aPayload().jsonObject.keys)
        for name in CompliancePayload.neverCollected {
            XCTAssertFalse(keys.contains(name), "the payload holds \(name)")
        }
    }

    func testThePayloadTextHoldsTheSameKeysAsTheObject() {
        let text = aPayload().jsonText
        for key in CompliancePayload.fieldNames {
            XCTAssertTrue(text.contains("\"\(key)\""), "the text of the payload holds \(key)")
        }
        let decoder = try? JSONSerialization.jsonObject(with: Data(text.utf8))
        let object = (decoder as? [String: Any]) ?? [:]
        XCTAssertEqual(Set(object.keys), Set(CompliancePayload.fieldNames))
    }

    func testTheMinimalPayloadHoldsOnlyTheFourFieldsOfTheFallback() {
        let minimal = aPayload().minimalPayload
        XCTAssertEqual(
            Set(minimal.jsonObject.keys),
            Set(CompliancePayload.minimalFieldNames)
        )
        XCTAssertEqual(minimal.installID, aPayload().installID)
        XCTAssertEqual(minimal.version, aPayload().version)
    }

    func testTheMinimalPayloadHoldsNoSignal() {
        /// The fallback does not send the signals, so the fields of the
        /// signals are not in the request at all.
        let minimal = aPayload().minimalPayload
        XCTAssertEqual(
            Set(minimal.jsonObject.keys),
            Set(CompliancePayload.minimalFieldNames)
        )
        for name in ["model", "os", "arch", "locale", "timezone", "managed",
                     "mdm_host", "directory_domain", "dns_search", "build",
                     "declared_use"]
        {
            XCTAssertFalse(minimal.jsonObject.keys.contains(name), "the payload sends \(name)")
        }
    }

    func testTheDeclaredUseHasTheThreeChoicesOfTheDialog() {
        XCTAssertEqual(
            Set(DeclaredUse.allCases.map(\.rawValue)),
            ["personal", "noncommercial_org", "license_needed"]
        )
    }
}

/// The tests of the probes of the signals.
final class ComplianceSignalTests: XCTestCase {
    /// A reader that says what the test says.
    private struct Double: SignalReading {
        var profiles: String
        var directory: String
        var search: [String]

        func profilesOutput() -> String { profiles }
        func directoryConfiguration() -> String { directory }
        func dnsSearchDomains() -> [String] { search }
    }

    private func probe(
        profiles: String = "",
        directory: String = "",
        search: [String] = []
    ) -> SignalProbe {
        SignalProbe(
            reader: Double(profiles: profiles, directory: directory, search: search)
        )
    }

    func testTheEnrollmentIsReadFromTheTool() {
        /// The format is the one of `profiles status -type enrollment`.
        let output = """
        Enrolled via DEP: Yes
        MDM enrollment: Yes
        """
        let signals = probe(profiles: output).read()
        XCTAssertTrue(signals.managed)
    }

    func testTheEnrollmentOfAMacThatIsNotEnrolled() {
        /// The output of the tool on a Mac that is not enrolled.
        let output = """
        Enrolled via DEP: No
        MDM enrollment: No
        """
        let signals = probe(profiles: output).read()
        XCTAssertFalse(signals.managed)
        XCTAssertEqual(signals.mdmHost, "")
    }

    func testOnlyTheHostPartOfTheServerAddressIsKept() {
        let output = "MDM Server: https://mdm.example.com:8243/path"
        let signals = probe(profiles: output).read()
        XCTAssertEqual(signals.mdmHost, "mdm.example.com")
    }

    func testAMacThatIsNotEnrolledIsNotManaged() {
        let signals = probe(profiles: "Device is not enrolled").read()
        XCTAssertFalse(signals.managed)
        XCTAssertEqual(signals.mdmHost, "")
    }

    func testAToolThatAnswersNothingLeavesTheSignalEmpty() {
        let signals = probe(profiles: "").read()
        XCTAssertFalse(signals.managed)
        XCTAssertEqual(signals.mdmHost, "")
    }

    func testTheDirectoryDomainIsRead() {
        let signals = probe(directory: "nodename = corp.example.com").read()
        XCTAssertEqual(signals.directoryDomain, "corp.example.com")
    }

    func testTheSearchDomainsAreKeptUpToFive() {
        let domains = ["a.example.com", "b.example.com", "c.example.com",
                       "d.example.com", "e.example.com", "f.example.com"]
        let signals = probe(search: domains).read()
        XCTAssertEqual(signals.dnsSearch.count, 5)
        XCTAssertEqual(signals.dnsSearch, Array(domains.prefix(5)))
    }

    func testAProbeThatFailsNeverBlocksTheOthers() {
        let probe = SignalProbe(
            reader: Double(profiles: "", directory: "nodename = corp.example.com", search: ["a.example.com"])
        )
        let signals = probe.read()
        XCTAssertFalse(signals.managed)
        XCTAssertEqual(signals.directoryDomain, "corp.example.com")
        XCTAssertEqual(signals.dnsSearch, ["a.example.com"])
    }

    func testTheLimitOfAProbeIsTwoSeconds() {
        XCTAssertEqual(SignalProbe.limitSeconds, 2.0)
    }
}

/// The tests of the flow of the compliance module.
final class ComplianceFlowTests: XCTestCase {
    /// The flow with a sender that records what it was given.
    private func aFlow(
        enabled: Bool = true,
        policy: DeclinePolicy = .block,
        sent: @escaping @Sendable (URL, Data) async throws -> Int = { _, _ in 204 }
    ) -> (ComplianceFlow, SentRecorder) {
        let recorder = SentRecorder()
        let flow = ComplianceFlow(
            enabledInBuild: enabled,
            declinePolicy: policy,
            buildPayload: {
                CompliancePayload(
                    app: "HWP2DOC", version: "1.0.0", build: "100",
                    installID: "", os: "macOS 15.0", model: "MacBookPro18,3",
                    arch: "arm64", locale: "ko_KR", timezone: "Asia/Seoul",
                    managed: false, mdmHost: "", directoryDomain: "",
                    dnsSearch: [], declaredUse: .personal, noticeVersion: "1"
                )
            },
            installer: ComplianceInstaller(
                endpoint: URL(string: "https://example.test/v1/install"),
                send: { url, body in
                    recorder.record(url, body)
                    return try await sent(url, body)
                }
            )
        )
        return (flow, recorder)
    }

    /// The recorder of the sender.
    private final class SentRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var bodies: [Data] = []
        private var urls: [URL] = []

        func record(_ url: URL, _ body: Data) {
            lock.lock()
            defer { lock.unlock() }
            urls.append(url)
            bodies.append(body)
        }

        var count: Int {
            lock.lock()
            defer { lock.unlock() }
            return bodies.count
        }

        var lastBody: Data? {
            lock.lock()
            defer { lock.unlock() }
            return bodies.last
        }

        var lastURL: URL? {
            lock.lock()
            defer { lock.unlock() }
            return urls.last
        }
    }

    func testNothingIsSentBeforeTheNoticeIsAnswered() async {
        let (flow, recorder) = aFlow()
        let result = await flow.send(answer: nil, installID: "abc")
        XCTAssertFalse(result.sent)
        XCTAssertEqual(recorder.count, 0)
    }

    func testTheReportGoesToTheEndpointOfTheService() async {
        let (flow, recorder) = aFlow()
        let answer = ComplianceAnswer(agreed: true, declaredUse: .personal)
        _ = await flow.send(answer: answer, installID: "abc")
        XCTAssertEqual(recorder.count, 1)
        XCTAssertEqual(recorder.lastURL?.path, "/v1/install")
    }

    func testTheBodyHoldsExactlyTheFieldsOfTheTable() async {
        let (flow, recorder) = aFlow()
        let answer = ComplianceAnswer(agreed: true, declaredUse: .personal)
        _ = await flow.send(answer: answer, installID: "abc")
        let body = recorder.lastBody
        let decoded = try? JSONSerialization.jsonObject(with: body ?? Data())
        let object = (decoded as? [String: Any]) ?? [:]
        XCTAssertEqual(Set(object.keys), Set(CompliancePayload.fieldNames))
    }

    func testTheRefusalMakesTheAppQuitAndSendsNothing() async {
        let (flow, recorder) = aFlow(policy: .block)
        let answer = ComplianceAnswer(agreed: false, declaredUse: .personal)
        let result = await flow.send(answer: answer, installID: "abc")
        XCTAssertFalse(result.sent)
        XCTAssertEqual(recorder.count, 0)
        let decision = flow.decide(answer: answer, installID: "abc")
        XCTAssertFalse(decision.mayRun, "the app quits when the notice is refused")
    }

    func testTheMinimalPolicyRunsAndSendsOnlyTheFourFields() async {
        let (flow, recorder) = aFlow(policy: .minimal)
        let answer = ComplianceAnswer(agreed: false, declaredUse: .personal)
        let decision = flow.decide(answer: answer, installID: "abc")
        XCTAssertTrue(decision.mayRun, "the fallback runs")
        let result = await flow.send(answer: answer, installID: "abc")
        XCTAssertTrue(result.sent)
        let decoded = try? JSONSerialization.jsonObject(with: recorder.lastBody ?? Data())
        let object = (decoded as? [String: Any]) ?? [:]
        XCTAssertEqual(Set(object.keys), Set(CompliancePayload.minimalFieldNames))
    }

    func testABuildWithoutTheModuleSendsNothing() async {
        let (flow, recorder) = aFlow(enabled: false)
        let answer = ComplianceAnswer(agreed: true, declaredUse: .personal)
        let decision = flow.decide(answer: answer, installID: "abc")
        XCTAssertTrue(decision.mayRun)
        XCTAssertNil(decision.report)
        let result = await flow.send(answer: answer, installID: "abc")
        XCTAssertFalse(result.sent)
        XCTAssertEqual(recorder.count, 0)
    }

    func testAFailedReportIsKeptForTheNextLaunch() async {
        let (flow, _) = aFlow(sent: { _, _ in throw URLError(.timedOut) })
        let answer = ComplianceAnswer(agreed: true, declaredUse: .personal)
        let result = await flow.send(answer: answer, installID: "abc")
        XCTAssertFalse(result.sent)
        XCTAssertTrue(result.pending, "the report is tried again at the next launch")
    }

    func testTheReportIsSentOnlyOnce() async {
        let (flow, recorder) = aFlow()
        let answer = ComplianceAnswer(agreed: true, declaredUse: .personal)
        _ = await flow.send(answer: answer, installID: "abc")
        XCTAssertEqual(recorder.count, 1)
    }

    func testTheIdentifierOfTheInstallationIsInTheReport() async {
        let (flow, recorder) = aFlow()
        let answer = ComplianceAnswer(agreed: true, declaredUse: .noncommercialOrg)
        _ = await flow.send(answer: answer, installID: "install-id-of-the-test")
        let decoded = try? JSONSerialization.jsonObject(with: recorder.lastBody ?? Data())
        let object = (decoded as? [String: Any]) ?? [:]
        XCTAssertEqual(object["install_id"] as? String, "install-id-of-the-test")
        XCTAssertEqual(object["declared_use"] as? String, "noncommercial_org")
    }
}
