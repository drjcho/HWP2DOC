// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The golden files of the DOCX writer. Section 15.
///
/// A golden file is the DOCX the writer produces for a fixture, kept in the
/// repository and compared byte for byte. The files are written only when
/// the flag `--regenerate` is given, so a change in the writer shows up as
/// a difference in the test run and not as a silent update.
public enum GoldenFiles {
    /// The folder of the golden files, relative to the package root.
    public static let folder = "Tests/Fixtures/golden"

    /// The root of the package.
    ///
    /// The tests run from the package root, so the root is three levels
    /// above the file of this helper.
    public static var root: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .path
    }

    /// The name of the golden file of a fixture.
    public static func name(ofFixture fixture: String) -> String {
        "\(folder)/\(fixture).docx"
    }

    /// The path of the golden file of a fixture, for a package root.
    public static func path(ofFixture fixture: String, root: String) -> String {
        root + "/" + name(ofFixture: fixture)
    }

    /// Writes the golden file of a fixture.
    ///
    /// - Parameters:
    ///   - fixture: the name of the fixture.
    ///   - data: the bytes of the DOCX the writer produced.
    ///   - root: the root of the package.
    public static func write(fixture: String, data: Data, root: String) throws {
        let file = path(ofFixture: fixture, root: root)
        let folder = (file as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: file))
    }

    /// The bytes of the golden file of a fixture.
    public static func read(fixture: String, root: String) throws -> Data {
        let file = path(ofFixture: fixture, root: root)
        return try Data(contentsOf: URL(fileURLWithPath: file))
    }

    /// Whether the golden file of a fixture exists.
    public static func exists(fixture: String, root: String) -> Bool {
        FileManager.default.fileExists(atPath: path(ofFixture: fixture, root: root))
    }
}
