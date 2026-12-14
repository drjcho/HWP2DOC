// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest

/// The platform seams of the layout layer. Section 4 and section 9.
///
/// The layout layer is the layer that asks the Mac. Three files of it may
/// import Core Text or Core Graphics:
///
/// - `CoreTextShaper.swift`, the shaper over Core Text;
/// - `CoreGraphicsPdfCanvas.swift`, the canvas over Core Graphics;
/// - `SystemFontResolver.swift`, the resolver over Core Text.
///
/// Every other file of the layer works on the value types of the layer, so
/// a later Windows port replaces the three files and not the callers.
///
/// The check reads the sources of the layer, so a call that sneaks in shows
/// up as a failure of the test run and not as a surprise in a review.
final class LayoutSeamTests: XCTestCase {
    /// The root of the package.
    static var root: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxLayoutTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .path
    }

    /// The layer that asks the Mac.
    static let layer = "HwpxLayout"

    /// The files of the layer that may import Core Text or Core Graphics.
    static let platformFiles = [
        "CoreTextShaper.swift",
        "CoreGraphicsPdfCanvas.swift",
        "SystemFontResolver.swift",
    ]

    /// The frameworks that belong to the platform.
    static let platformImports = ["CoreText", "CoreGraphics", "AppKit", "SwiftUI"]

    /// The sources of the layer.
    static func sources() throws -> [(String, String)] {
        let folder = URL(fileURLWithPath: root).appendingPathComponent("Sources/\(layer)")
        let files = try FileManager.default.subpathsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".swift") }
            .sorted()
        return files.map { file in
            let path = folder.appendingPathComponent(file).path
            let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
            return (file, text)
        }
    }

    /// Only the three files of the layer import Core Text or Core Graphics.
    func testOnlyTheThreeFilesImportThePlatform() throws {
        for (file, text) in try Self.sources() {
            let name = (file as NSString).lastPathComponent
            for line in text.split(separator: "\n") where line.hasPrefix("import ") {
                let framework = line
                    .replacingOccurrences(of: "import ", with: "")
                    .trimmingCharacters(in: .whitespaces)
                guard Self.platformImports.contains(framework) else { continue }
                XCTAssertTrue(
                    Self.platformFiles.contains(name),
                    "\(Self.layer)/\(file) imports \(framework); only "
                        + "\(Self.platformFiles.joined(separator: ", ")) may"
                )
            }
        }
    }

    /// The three files of the layer that may import the platform do import
    /// it, so the layer really is the layer that asks the Mac.
    func testTheThreeFilesAreTheOnesThatAskTheMac() throws {
        for (file, text) in try Self.sources() {
            let name = (file as NSString).lastPathComponent
            guard Self.platformFiles.contains(name) else { continue }
            XCTAssertTrue(
                text.contains("import CoreText") || text.contains("import CoreGraphics"),
                "\(Self.layer)/\(file) is named as a platform file but does not import the platform"
            )
        }
    }

    /// No file of the layer reaches the network.
    ///
    /// The layer draws a document that is already on the Mac; it never
    /// fetches anything.
    func testTheLayerReachesNoNetwork() throws {
        let networkCalls = [
            "URLSession",
            "URLRequest",
            "CFNetwork",
            "import Network",
            "NWConnection",
            "getaddrinfo",
            "socket(",
        ]
        for (file, text) in try Self.sources() {
            for call in networkCalls {
                XCTAssertFalse(
                    text.contains(call),
                    "\(Self.layer)/\(file) uses \(call), which reaches the network"
                )
            }
        }
    }

    /// Every source file of the layer carries the header of section 13.
    func testEveryFileCarriesTheHeader() throws {
        let header = [
            "// Copyright (c) 2026 Academetry. All rights reserved.",
            "// Licensed under the PolyForm Strict License 1.0.0 with an additional",
            "// restriction. See LICENSE.md in the project root.",
        ]
        for (file, text) in try Self.sources() {
            let lines = text.split(separator: "\n").map(String.init)
            for (index, expected) in header.enumerated() {
                XCTAssertEqual(
                    lines.count > index ? lines[index] : "",
                    expected,
                    "\(Self.layer)/\(file) does not carry the header of section 13"
                )
            }
        }
    }

    /// No source file of the layer is longer than about five hundred lines.
    func testNoFileIsLongerThanFiveHundredLines() throws {
        for (file, text) in try Self.sources() {
            let lines = text.split(separator: "\n").count
            XCTAssertLessThanOrEqual(
                lines,
                500,
                "\(Self.layer)/\(file) has \(lines) lines, over the five hundred of section 4"
            )
        }
    }

    /// The protocols of the platform seams are internal.
    ///
    /// A later Windows port replaces the implementations of the protocols
    /// and not the callers, so the protocols are not part of the API of the
    /// layer. A protocol that is public would tie the callers of the layer
    /// to the shape of the seam.
    func testTheProtocolsAreInternal() throws {
        let protocols = ["protocol TextShaper", "protocol Canvas"]
        for (file, text) in try Self.sources() {
            for declaration in protocols {
                for line in text.split(separator: "\n") {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    guard trimmed.hasPrefix(declaration) else { continue }
                    XCTAssertFalse(
                        trimmed.hasPrefix("public"),
                        "\(Self.layer)/\(file) declares the protocol \(declaration) as public"
                    )
                }
            }
        }
    }

    /// The public types of the layer are the ones the callers of the layer
    /// need: the font options and the system font resolver of section 10,
    /// and the version of the layer.
    ///
    /// The PDF writer of section 9 is the entry the callers of the layer
    /// use, and it is written by the renderer.
    func testThePublicTypesAreTheOnesTheCallersNeed() throws {
        var publicTypes: [String] = []
        for (file, text) in try Self.sources() {
            for line in text.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("public ") else { continue }
                for kind in ["struct ", "enum ", "class ", "protocol ", "typealias "] {
                    guard trimmed.hasPrefix("public " + kind) else { continue }
                    let name = trimmed
                        .replacingOccurrences(of: "public " + kind, with: "")
                        .split(separator: ":")
                        .first?
                        .split(separator: " ")
                        .first ?? ""
                    publicTypes.append(String(name))
                }
            }
        }
        // The nested types of the public types are public too: the mode of
        // the font options and the error of the system font resolver.
        let expected = [
            "FontOptions",
            "HwpxLayoutVersion",
            "Mode",
            "PdfRenderer",
            "ResolverError",
            "SystemFontResolver",
        ]
        XCTAssertEqual(
            publicTypes.sorted(),
            expected.sorted(),
            "the public types of \(Self.layer) are \(publicTypes.sorted())"
        )
    }
}
