// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The signals of the machine.
///
/// The signals are the four things the server groups the installs by: the
/// management server, the directory domain and the search domains, and
/// whether the Mac is under a management system at all.
///
/// Every probe has a limit of two seconds and fails to an empty value. A
/// probe that fails never blocks the app: the app answers the notice and
/// converts a document with an empty signal.
public struct ComplianceSignals: Equatable, Sendable {
    /// Whether the Mac is under a management system.
    public var managed: Bool
    /// The host part of the address of the management server.
    ///
    /// Only the host part is kept. A server address that carries a path
    /// or a port is cut at the first slash and at the first colon.
    public var mdmHost: String
    /// The domain of the directory the Mac is bound to.
    public var directoryDomain: String
    /// The search domains of the name server, at most five.
    public var dnsSearch: [String]

    /// The signals of a machine that has nothing.
    public static let empty = ComplianceSignals(
        managed: false,
        mdmHost: "",
        directoryDomain: "",
        dnsSearch: []
    )

    /// The signals as the fields of the payload.
    public func applied(to payload: inout CompliancePayload) {
        payload.managed = managed
        payload.mdmHost = mdmHost
        payload.directoryDomain = directoryDomain
        payload.dnsSearch = dnsSearch
    }
}

/// The part of the system the probes use.
///
/// The probes run commands and read stores of the system. The tests do
/// not have a management system, so the tests give the probes a double
/// and check what the probes do with what the double says.
public protocol SignalReading: Sendable {
    /// The output of the `profiles` tool, which holds the enrollment.
    func profilesOutput() -> String
    /// The output of the directory configuration tool.
    func directoryConfiguration() -> String
    /// The search domains of the name server.
    func dnsSearchDomains() -> [String]
}

/// The runner of a command of the system.
///
/// The runner waits for the command with a limit, so a command that holds
/// for ever does not hold the app. The limit is two seconds.
public struct CommandRunner: Sendable {
    /// Runs the command and returns what it wrote, or nil when it
    /// failed or did not answer in the time.
    public let run: @Sendable (_ launchPath: String, _ arguments: [String]) -> String?

    /// The runner that runs the command of the system.
    public static let system = CommandRunner { launchPath, arguments in
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let deadline = Date().addingTimeInterval(SignalProbe.limitSeconds)
        while process.isRunning && Date() < deadline {
            usleep(20_000)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}

/// The probes of the signals.
///
/// The probes read the system through a reader. A read that does not
/// answer, or that answers with something the parser does not understand,
/// leaves the signal empty. A probe that fails never blocks the app.
public struct SignalProbe: Sendable {
    /// The limit of a probe, in seconds.
    public static let limitSeconds = 2.0

    /// The number of search domains that are kept.
    public static let maximumSearchDomains = 5

    /// The reader the probes use.
    private let reader: SignalReading

    /// A probe that uses the given reader.
    public init(reader: SignalReading) {
        self.reader = reader
    }

    /// The signals of this machine.
    ///
    /// Every probe is independent: one that fails leaves its own signal
    /// empty and does not touch the others.
    public func read() -> ComplianceSignals {
        ComplianceSignals(
            managed: enrollment().managed,
            mdmHost: enrollment().mdmHost,
            directoryDomain: directoryDomain(),
            dnsSearch: searchDomains()
        )
    }

    /// The enrollment of the Mac.
    ///
    /// The `profiles` tool writes a list of the profiles of the Mac. The
    /// parser looks for the enrollment state and for the address of the
    /// management server, and it takes what it understands and leaves the
    /// rest alone.
    private func enrollment() -> (managed: Bool, mdmHost: String) {
        EnrollmentParser.parse(reader.profilesOutput())
    }

    /// The domain of the directory the Mac is bound to.
    private func directoryDomain() -> String {
        DirectoryParser.parse(reader.directoryConfiguration())
    }

    /// The search domains of the name server.
    private func searchDomains() -> [String] {
        let domains = reader.dnsSearchDomains()
        return Array(domains.prefix(SignalProbe.maximumSearchDomains))
    }
}

/// The parser of the enrollment output of the `profiles` tool.
///
/// The tool writes one line per kind of enrollment, with the answer after
/// a colon:
///
///     Enrolled via DEP: No
///     MDM enrollment: No
///
/// The parser looks for the lines that end in `Yes` and for the line that
/// holds the address of the management server. It does not fail when the
/// lines are not there: a tool that answers something else leaves the
/// signals empty.
public enum EnrollmentParser {
    /// The keys of the lines that say the Mac is enrolled.
    ///
    /// The keys are the ones of the tool. A line that is not one of them
    /// is not read, so a new line of a later version of the system does
    /// not turn into a signal.
    private static let enrollmentKeys = [
        "enrolled via dep",
        "mdm enrollment",
        "enrollment status",
    ]

    /// The enrollment of a text of the tool.
    ///
    /// - Parameters:
    ///   - output: the text the tool wrote.
    ///
    /// - Returns: whether the Mac is enrolled and the host of the server.
    public static func parse(_ output: String) -> (managed: Bool, mdmHost: String) {
        (isEnrolled(output), serverHost(output))
    }

    /// Whether the text says the Mac is enrolled.
    private static func isEnrolled(_ output: String) -> Bool {
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = parts[1].trimmingCharacters(in: .whitespaces).lowercased()
            guard enrollmentKeys.contains(key) else { continue }
            if value == "yes" {
                return true
            }
        }
        return false
    }

    /// The host of the management server in the text of the tool.
    ///
    /// The address of the server is in the line of the enrollment. Only the
    /// host part is kept: the scheme is dropped, an address that carries a
    /// path is cut at the first slash, and one that carries a port is cut
    /// at the first colon.
    private static func serverHost(_ output: String) -> String {
        for line in output.split(separator: "\n") {
            let lower = line.lowercased()
            guard lower.contains("server") || lower.contains("mdm url") else {
                continue
            }
            let after = line.split(separator: ":", maxSplits: 1).last ?? ""
            // The line has a colon after the key, so the address is what
            // comes after the second colon.
            for candidate in after.split(separator: ":").dropFirst() {
                let cleaned = candidate
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                // The scheme is written as its own part, so the host is
                // the part that holds a name.
                guard cleaned.contains(".") else { continue }
                let hostPart = cleaned
                    .components(separatedBy: "//").last?
                    .components(separatedBy: "/").first ?? ""
                let withoutPort = hostPart.components(separatedBy: ":").first ?? ""
                guard !withoutPort.isEmpty else { continue }
                return withoutPort
            }
        }
        return ""
    }
}

/// The parser of the directory configuration.
///
/// The configuration of the directory names the domain of the directory
/// the Mac is bound to. The parser looks for the name of the node and
/// leaves the rest alone.
public enum DirectoryParser {
    /// The domain of the directory in a text of the configuration.
    public static func parse(_ output: String) -> String {
        for line in output.split(separator: "\n") {
            let lower = line.lowercased()
            guard lower.contains("nodename") || lower.contains("domain") else {
                continue
            }
            guard let value = line.split(separator: "=", maxSplits: 1).last
                ?? line.split(separator: ":", maxSplits: 1).last
            else {
                continue
            }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            guard !cleaned.isEmpty, cleaned != "nil" else {
                continue
            }
            return cleaned
        }
        return ""
    }
}
