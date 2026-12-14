// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The synthetic fixtures of the project. Section 15.
///
/// The fixtures are hand written parts under `Tests/Fixtures/parts`, one
/// part per feature. A test and the command line tool assemble them into a
/// package at run time with the project's own ZIP writer, so a fixture
/// stays readable in a diff.
///
/// The fixtures are synthetic. Nothing of the reference sample enters this
/// repository or its history.
public enum FixturePackage {
    /// The folder of the parts, relative to the root of the package.
    public static let partsFolder = "Tests/Fixtures/parts"

    /// The bytes of a part of the fixtures.
    public static func part(_ name: String, root: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: root + "/" + partsFolder + "/" + name))
    }

    /// The package of a fixture.
    ///
    /// The package holds the header of the document, the body of the
    /// fixture, the header and the footer the body names when the parts
    /// exist, and the mimetype of the format.
    ///
    /// - Parameters:
    ///   - body: the name of the body part, with or without its suffix.
    ///   - root: the root of the package.
    public static func package(body: String, root: String) throws -> Data {
        let writer = ZipWriter()
        try writer.addEntry(name: "Contents/header.xml", data: try part("header.xml", root: root))
        let name = body.hasSuffix(".xml") ? body : body + ".xml"
        try writer.addEntry(name: "Contents/section0.xml", data: try part(name, root: root))
        for extra in ["header0.xml", "footer0.xml"] {
            let path = root + "/" + partsFolder + "/" + extra
            guard FileManager.default.fileExists(atPath: path) else { continue }
            try writer.addEntry(name: "Contents/" + extra, data: try Data(contentsOf: URL(fileURLWithPath: path)))
        }
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        return writer.build()
    }
}
