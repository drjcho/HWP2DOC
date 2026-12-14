// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Darwin
import Foundation
import XCTest
@testable import HwpxKit
@testable import hwpxconv

/// The check that the tool asks for the password on the terminal without
/// echoing it. The specification: the password is read from the
/// environment variable `HWPX_PASSWORD`, or asked for on the terminal
/// without echo.
///
/// The check needs the built tool as a process, because the echo of a
/// terminal belongs to the process that reads the line. The tool is
/// looked for next to the test bundle, and the environment variable
/// `HWP2DOC_TOOL` names a tool built somewhere else. The check skips
/// cleanly when neither is there.
final class PasswordEchoTests: XCTestCase {
    /// The path of the built tool.
    ///
    /// The environment variable wins, so a tool built somewhere else can
    /// be checked. Otherwise the tool is looked for next to the test
    /// bundle, which is where the build of the package puts it.
    var toolPath: String? {
        if let fromEnvironment = ProcessInfo.processInfo.environment["HWP2DOC_TOOL"],
           !fromEnvironment.isEmpty {
            return fromEnvironment
        }
        let bundle = Bundle(for: type(of: self)).bundleURL
        let products = bundle.deletingLastPathComponent()
        let candidate = products.appendingPathComponent("hwpxconv").path
        return FileManager.default.fileExists(atPath: candidate) ? candidate : nil
    }

    /// The password the check types on the terminal.
    let secret = "the-password-must-not-be-echoed"

    func testThePasswordIsNotEchoedOnTheTerminal() throws {
        guard let toolPath, FileManager.default.fileExists(atPath: toolPath) else {
            throw XCTSkip("the tool has not been built, so the variable is unset")
        }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-echo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let protected = folder.appendingPathComponent("protected.hwpx")
        try makeProtectedPackage(at: protected)

        let output = try runOnATerminal(toolPath, arguments: [protected.path, "--to", "docx"])
        XCTAssertTrue(output.contains("password: "), "the tool must ask for the password: \(output)")
        XCTAssertFalse(
            output.contains(secret),
            "the password must not appear on the terminal: \(output)"
        )
        XCTAssertTrue(
            output.contains("password did not open"),
            "the tool must read the password it was given: \(output)"
        )
    }

    /// Runs the tool with a pseudo terminal as its standard input.
    ///
    /// The tool asks for the password only when the standard input is a
    /// terminal, so the check needs one. The password is typed when the
    /// prompt appears, and the whole output of the terminal is read back.
    private func runOnATerminal(_ toolPath: String, arguments: [String]) throws -> String {
        var master: Int32 = -1
        var slave: Int32 = -1
        guard openpty(&master, &slave, nil, nil, nil) == 0 else {
            throw XCTSkip("the terminal of the check could not be opened")
        }
        defer {
            close(master)
            close(slave)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: toolPath)
        process.arguments = arguments
        process.standardInput = FileHandle(fileDescriptor: slave)
        process.standardOutput = FileHandle(fileDescriptor: slave)
        process.standardError = FileHandle(fileDescriptor: slave)
        process.currentDirectoryURL = URL(fileURLWithPath: NSTemporaryDirectory())
        try process.run()

        var output = Data()
        let deadline = Date().addingTimeInterval(10)
        var typed = false
        while Date() < deadline {
            var descriptors = pollfd(fd: master, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptors, 1, 200)
            guard ready > 0 else {
                if process.isRunning == false { break }
                continue
            }
            var buffer = [UInt8](repeating: 0, count: 1024)
            let count = read(master, &buffer, 1024)
            guard count > 0 else { break }
            output.append(contentsOf: buffer[0..<count])
            if !typed,
               let text = String(data: output, encoding: .utf8),
               text.contains("password: ") {
                // The password goes into the master, so the slave reads it
                // as its input.
                let password = Data((secret + "\n").utf8)
                _ = password.withUnsafeBytes { write(master, $0.baseAddress, $0.count) }
                typed = true
            }
        }
        process.waitUntilExit()
        return String(data: output, encoding: .utf8) ?? ""
    }

    /// A package that asks for a password.
    ///
    /// The manifest names an encrypted part, so the reader asks for the
    /// password before it reads the document.
    private func makeProtectedPackage(at target: URL) throws {
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">
          <manifest:file-entry manifest:full-path="Contents/header.xml" manifest:media-type="application/xml" manifest:size="100">
            <manifest:encryption-data manifest:checksum="AAAA" manifest:checksum-type="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k">
              <manifest:algorithm manifest:algorithm-name="http://www.w3.org/2001/04/xmlenc#aes256-cbc" manifest:initialisation-vector="AAAAAAAAAAAAAAAAAAAAAA=="/>
              <manifest:key-derivation manifest:key-derivation-name="PBKDF2" manifest:iteration-count="1024" manifest:key-size="32" manifest:salt="AAAAAAAAAAAAAAAAAAAAAA=="/>
              <manifest:start-key-generation manifest:start-key-generation-name="http://www.w3.org/2000/09/xmldsig#sha256" manifest:key-size="32"/>
            </manifest:encryption-data>
          </manifest:file-entry>
        </manifest:manifest>
        """
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "Contents/header.xml", data: Data("<hp:head/>".utf8))
        try writer.build().write(to: target)
    }
}
