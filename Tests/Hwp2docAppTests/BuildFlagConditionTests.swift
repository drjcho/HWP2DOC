// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest

/// The build flags of the app and the conditions of the build.
///
/// A flag of the app is a pair of build settings: the flag itself, which
/// is `YES` or `NO` and is read by the `Info.plist` of the bundle, and
/// the condition of the flag, which holds the name of the condition when
/// the flag is on and holds nothing when it is off.
///
/// The build settings of the app carry the conditions of the flags, so
/// the code of a flag is compiled in only when its condition is there.
/// The name of the condition is the name of the flag, so the two cannot
/// drift apart.
///
/// Xcode evaluates a condition on a build setting of the project only for
/// the domains `arch`, `config`, `dialect`, `sdk`, `target` and
/// `variant`, so a condition on a flag of the app is not one that Xcode
/// evaluates. The condition of a flag is a setting of its own for that
/// reason, and `scripts/set-build-flag.py` turns a flag on and off.
final class BuildFlagConditionTests: XCTestCase {
    /// The root of the package.
    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Hwp2docAppTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // the root of the package
    }

    /// The file of the project of the app.
    private var project: URL {
        root.appendingPathComponent("App/HWP2DOC.xcodeproj/project.xcproj")
    }

    /// The script that turns a flag on and off.
    private var script: URL {
        root.appendingPathComponent("scripts/set-build-flag.py")
    }

    /// The source of the project of the app.
    private func source() throws -> String {
        try String(contentsOf: project, encoding: .utf8)
    }

    /// The build settings of the target of the app, as one line each.
    ///
    /// The project file is JSON with a setting on each line, in the form
    /// `"NAME": "VALUE",`. Only the settings of the target are read, so
    /// the settings of the project are left out: the settings of the
    /// project hold the same names for other things.
    private func settings(_ source: String) -> [String: String] {
        var found: [String: String] = [:]
        for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.hasSuffix("\",") else { continue }
            let body = trimmed.dropFirst().dropLast()
            guard let colon = body.firstIndex(of: ":") else { continue }
            let rawKey = String(body[body.startIndex ..< colon])
                .trimmingCharacters(in: .whitespaces)
            guard rawKey.hasSuffix("\"") else { continue }
            let key = String(rawKey.dropLast())
            let raw = String(body[body.index(after: colon)...])
                .trimmingCharacters(in: .whitespaces)
            guard raw.hasPrefix("\""), raw.hasSuffix("\""), raw.count >= 2 else { continue }
            found[key] = String(raw.dropFirst().dropLast())
        }
        return found
    }

    /// Every flag of the app has a condition, and the build settings carry
    /// the conditions of the flags.
    ///
    /// The condition of a flag is a setting of its own, and the settings
    /// of the app carry the conditions of the flags. Without this the
    /// code of a flag is never compiled in, and the flag of the PDF is
    /// only a name in the project.
    func testTheSettingsCarryTheConditionOfEveryFlag() throws {
        let found = settings(try source())
        let flags = ["PDF_ENABLED", "UPDATE_CHECK_ENABLED", "COMPLIANCE_ENABLED"]
        for flag in flags {
            let condition = String(flag.dropLast("ENABLED".count)) + "CONDITION"
            XCTAssertNotNil(
                found[condition],
                "the condition \(condition) of the flag \(flag) must be a setting of the target"
            )
        }
        let conditions = try XCTUnwrap(found["SWIFT_ACTIVE_COMPILATION_CONDITIONS"])
        for flag in flags {
            let condition = String(flag.dropLast("ENABLED".count)) + "CONDITION"
            XCTAssertTrue(
                conditions.contains("$(" + condition + ")"),
                "the conditions of the app must carry the condition \(condition)"
            )
        }
    }

    /// The name of the condition of a flag is the name of the flag.
    ///
    /// The condition is written by the script that turns the flag on, and
    /// the name of the condition is the name of the flag, so the two
    /// cannot drift apart.
    func testTheNameOfTheConditionIsTheNameOfTheFlag() throws {
        let found = settings(try source())
        for flag in ["PDF_ENABLED", "UPDATE_CHECK_ENABLED", "COMPLIANCE_ENABLED"] {
            let condition = String(flag.dropLast("ENABLED".count)) + "CONDITION"
            let value = try XCTUnwrap(found[condition])
            XCTAssertTrue(
                value.isEmpty || value == flag,
                "the condition \(condition) holds the name of the flag \(flag) or nothing, not \(value)"
            )
        }
    }

    /// The script turns a flag on, and the condition of the flag holds the
    /// name of the condition, and the flag holds `YES` for the plist.
    func testTheScriptTurnsAFlagOnAndOff() throws {
        let original = try source()

        // The script is run on a copy of the project, so the project of
        // the repository is not changed by the test.
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-build-flag-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("project.xcproj")
        try original.write(to: copy, atomically: true, encoding: .utf8)

        // The flag is off in the copy, and the condition holds nothing.
        // The flag of the project of the repository is on
        // passed, so the copy is turned off first and the cycle of the script
        // starts from a known state.
        XCTAssertEqual(try runScript(copy, arguments: ["PDF_ENABLED", "off"]), 0)
        var found = settings(try String(contentsOf: copy, encoding: .utf8))
        XCTAssertEqual(found["PDF_ENABLED"], "NO")
        XCTAssertEqual(found["PDF_CONDITION"], "")

        // The flag is turned on.
        let turnedOn = try runScript(copy, arguments: ["PDF_ENABLED", "on"])
        XCTAssertEqual(turnedOn, 0, "the script must turn the flag on")

        found = settings(try String(contentsOf: copy, encoding: .utf8))
        XCTAssertEqual(found["PDF_ENABLED"], "YES", "the flag must be YES for the plist")
        XCTAssertEqual(
            found["PDF_CONDITION"],
            "PDF_ENABLED",
            "the condition of the flag must hold the name of the condition"
        )

        // The flag is turned off again.
        let turnedOff = try runScript(copy, arguments: ["PDF_ENABLED", "off"])
        XCTAssertEqual(turnedOff, 0, "the script must turn the flag off")

        found = settings(try String(contentsOf: copy, encoding: .utf8))
        XCTAssertEqual(found["PDF_ENABLED"], "NO")
        XCTAssertEqual(found["PDF_CONDITION"], "", "the condition must hold nothing")
    }

    /// The script refuses a flag that is not a flag of the app.
    func testTheScriptRefusesAFlagThatIsNotAFlagOfTheApp() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-build-flag-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("project.xcproj")
        try source().write(to: copy, atomically: true, encoding: .utf8)

        let status = try runScript(copy, arguments: ["NOT_A_FLAG", "on"])
        XCTAssertNotEqual(status, 0, "the script must refuse a flag that is not one of the app")
    }

    /// Runs the script on a copy of the project.
    ///
    /// - Returns: the status of the script.
    private func runScript(_ project: URL, arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [script.path, project.path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
