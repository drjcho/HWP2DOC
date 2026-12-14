// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The tests of the probes of the real system.
///
/// The tests read the system of the Mac they run on. A probe that fails
/// leaves its signal empty, so the test is about the shape of the
/// answer and not about the answer of one machine.
final class SystemSignalReaderTests: XCTestCase {
    func testTheEnrollmentOfThisMacIsRead() {
        let reader = SystemSignalReader()
        let output = reader.profilesOutput()
        XCTAssertFalse(output.isEmpty, "the tool of the enrollment answered nothing")
        let parsed = EnrollmentParser.parse(output)
        // The answer of a Mac that is not enrolled is a false, and the
        // host of the server is empty.
        XCTAssertEqual(parsed.managed, output.lowercased().contains("yes"))
        if !parsed.managed {
            XCTAssertEqual(parsed.mdmHost, "")
        }
    }

    func testTheParserTakesTheAnswerOfTheRealTool() {
        /// The answer of the tool on a Mac that is not enrolled.
        let notEnrolled = """
        Enrolled via DEP: No
        MDM enrollment: No
        """
        let parsed = EnrollmentParser.parse(notEnrolled)
        XCTAssertFalse(parsed.managed)
        XCTAssertEqual(parsed.mdmHost, "")
    }

    func testTheSearchDomainsOfThisMacAreRead() {
        let reader = SystemSignalReader()
        let domains = reader.dnsSearchDomains()
        // A Mac without a search domain has none, and that is a legal
        // answer.
        XCTAssertLessThanOrEqual(domains.count, SignalProbe.maximumSearchDomains)
        for domain in domains {
            XCTAssertFalse(domain.isEmpty)
            XCTAssertFalse(domain.contains(" "))
        }
    }

    func testTheDirectoryOfThisMacIsRead() {
        let reader = SystemSignalReader()
        let output = reader.directoryConfiguration()
        let domain = DirectoryParser.parse(output)
        // A Mac that is not bound to a directory has an empty domain.
        XCTAssertFalse(domain.contains(" "))
    }

    func testTheParserOfTheSearchDomains() {
        /// The shape of the output of the tool.
        let output = """
        resolver #1
          search domain[0] : corp.example.com
          nameserver[0] : 10.0.0.1
        resolver #2
          search domain[0] : other.example.com
        """
        let domains = DnsParser.searchDomains(in: output)
        XCTAssertEqual(domains, ["corp.example.com", "other.example.com"])
    }

    func testTheParserOfTheSearchDomainsOfAMacWithoutOne() {
        let output = """
        resolver #1
          nameserver[0] : 10.0.0.1
        """
        XCTAssertEqual(DnsParser.searchDomains(in: output), [])
    }

    func testThePayloadOfThisMacHoldsOnlyTheFieldsOfTheTable() {
        let payload = ComplianceFlow.systemPayload()
        XCTAssertEqual(Set(payload.jsonObject.keys), Set(CompliancePayload.fieldNames))
        // The model of this Mac is read from the system.
        XCTAssertFalse(payload.model.isEmpty)
        // The name of the Mac is never in the payload.
        let keys = Set(payload.jsonObject.keys)
        for name in CompliancePayload.neverCollected {
            XCTAssertFalse(keys.contains(name), "the payload holds \(name)")
        }
    }
}
