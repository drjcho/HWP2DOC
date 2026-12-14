// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The signals of this machine, read from the system.
///
/// The enrollment is read with the `profiles` tool, the directory binding
/// with the directory configuration tool, and the search domains with the
/// `scutil` tool. Every read has a limit and every read that fails leaves
/// its signal empty.
public struct SystemSignalReader: SignalReading {
    /// The runner of the commands of the system.
    private let runner: CommandRunner

    /// A reader that runs the commands of the system.
    public init(runner: CommandRunner = .system) {
        self.runner = runner
    }

    /// The output of the `profiles` tool.
    public func profilesOutput() -> String {
        runner.run("/usr/bin/profiles", ["status", "-type", "enrollment"])
            ?? runner.run("/usr/bin/profiles", ["-P"])
            ?? ""
    }

    /// The output of the directory configuration tool.
    ///
    /// The command asks the directory service for the node of the user of
    /// the machine. The name of the user never leaves the machine: only
    /// the domain of the node is kept by the parser.
    public func directoryConfiguration() -> String {
        runner.run("/usr/bin/dscl", [".", "-read", "/", "LocalUserNodes"]) ?? ""
    }

    /// The search domains of the name server.
    ///
    /// The `scutil` tool writes the state of the name server, and the
    /// search domains are the lines that hold the word `search`. The tool
    /// is asked for the global state, so the search domains of every
    /// interface of the machine are in the answer.
    public func dnsSearchDomains() -> [String] {
        let output = runner.run("/usr/sbin/scutil", ["--dns"]) ?? ""
        return DnsParser.searchDomains(in: output)
    }
}

/// The parser of the output of the `scutil` tool.
///
/// The tool writes a line for every resolver of the system. A line of a
/// search domain looks like this:
///
///     search domain[0] : corp.example.com
///
/// The key of the line is the word `search` and the name of the domain
/// is what comes after the colon. The other lines of the tool, the line
/// of the domain of a resolver for instance, are not search domains and
/// are not read.
public enum DnsParser {
    /// The search domains in the output of the tool.
    ///
    /// The names are kept in the order of the output and without a
    /// repetition.
    public static func searchDomains(in output: String) -> [String] {
        var domains: [String] = []
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces)
            // The key of a search domain is the word `search` and the
            // index of the domain. A line of any other kind of the tool
            // is not read.
            guard key == "search" || key.hasPrefix("search ") || key.hasPrefix("search[")
            else {
                continue
            }
            let name = parts[1].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !domains.contains(name) else { continue }
            domains.append(name)
        }
        return domains
    }
}
