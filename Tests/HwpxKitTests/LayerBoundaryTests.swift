// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest

/// The seams of the layers. Section 4 and section 10.
///
/// `HwpxKit` is the layer that reads a document and writes the formats. It
/// does not ask the Mac for its fonts and it does not reach the network:
/// the caller hands it a resolver and the caller decides what is installed.
///
/// The check reads the sources of the layer, so a call that sneaks in shows
/// up as a failure of the test run and not as a surprise in a review.
final class LayerBoundaryTests: XCTestCase {
    /// The root of the package.
    static var root: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
            .path
    }

    /// The sources of a layer.
    static func sources(of layer: String) throws -> [(String, String)] {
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

    /// The layer that must not ask the Mac for its fonts.
    static let pureLayer = "HwpxKit"

    /// The names that ask the Mac which fonts it has.
    static let fontCalls = [
        "CTFontManager",
        "CTFontDescriptor",
        "CTFontCreate",
        "NSFont",
        "CGFont",
        "CTFontCollection",
        "ATSFontActivateFromFileReference",
    ]

    /// The names that reach the network.
    static let networkCalls = [
        "URLSession",
        "URLRequest",
        "CFNetwork",
        "NSURLConnection",
        "import Network",
        "NWConnection",
        "getaddrinfo",
        "CFStreamCreatePairWithSocket",
        "socket(",
        "CFHTTPMessage",
        "kCFStreamProperty",
    ]

    /// The schemes of a URL that reach the network.
    ///
    /// A namespace of the XML formats is written with an address, and such
    /// an address is an identifier and not something the software fetches.
    /// The layer therefore never builds a URL of one of these schemes and
    /// never loads one.
    static let networkSchemes = ["http://", "https://", "ftp://", "ws://", "wss://"]

    /// The ways the layer loads a file.
    ///
    /// Every load of the layer is a file of the disk, and the check below
    /// holds that no load is of a URL of the network.
    static let loaders = ["Data(contentsOf:", "String(contentsOf:", "contentsOfDirectory(at:"]

    /// The layer asks the Mac for no font.
    func testTheKitLayerAsksTheMacForNoFont() throws {
        for (file, text) in try Self.sources(of: Self.pureLayer) {
            for call in Self.fontCalls {
                XCTAssertFalse(
                    text.contains(call),
                    "\(Self.pureLayer)/\(file) uses \(call), which asks the Mac for its fonts"
                )
            }
        }
    }

    /// The layer reaches no network.
    ///
    /// The layer has no call of a network API, and every file it loads is a
    /// file of the disk: the address of a load is a path or a file URL.
    func testTheKitLayerReachesNoNetwork() throws {
        for (file, text) in try Self.sources(of: Self.pureLayer) {
            for call in Self.networkCalls {
                XCTAssertFalse(
                    text.contains(call),
                    "\(Self.pureLayer)/\(file) uses \(call), which reaches the network"
                )
            }
            for line in text.split(separator: "\n") {
                for loader in Self.loaders where line.contains(loader) {
                    XCTAssertFalse(
                        line.contains("URL(string:") || line.contains("http://") || line.contains("https://"),
                        "\(Self.pureLayer)/\(file) loads something that is not a file: \(line.trimmingCharacters(in: .whitespaces))"
                    )
                }
            }
        }
    }

    /// The layer builds no URL of the network.
    ///
    /// The namespaces of the XML formats are written with an address, and
    /// such an address is an identifier and not something the software
    /// fetches. The check holds that no URL is built from a string of the
    /// layer.
    func testTheKitLayerBuildsNoURLOfTheNetwork() throws {
        for (file, text) in try Self.sources(of: Self.pureLayer) {
            for line in text.split(separator: "\n") where line.contains("URL(string:") {
                for scheme in Self.networkSchemes {
                    XCTAssertFalse(
                        line.contains(scheme),
                        "\(Self.pureLayer)/\(file) builds a URL of \(scheme)"
                    )
                }
            }
        }
    }

    /// The layer imports only what it needs.
    ///
    /// The layer imports Foundation, Compression, ImageIO and CommonCrypto.
    /// Core Text and AppKit belong to the layer above, and a call to the
    /// network belongs nowhere.
    func testTheKitLayerImportsOnlyWhatItNeeds() throws {
        let allowed = ["Foundation", "Compression", "ImageIO", "CommonCrypto", "CoreGraphics", "HwpxKit"]
        for (file, text) in try Self.sources(of: Self.pureLayer) {
            for line in text.split(separator: "\n") where line.hasPrefix("import ") {
                let name = line.replacingOccurrences(of: "import ", with: "")
                    .trimmingCharacters(in: .whitespaces)
                XCTAssertTrue(
                    allowed.contains(name),
                    "\(Self.pureLayer)/\(file) imports \(name), which is not on the list of the layer"
                )
            }
        }
    }

    /// The layer of the layout is the one that asks the Mac.
    func testTheLayoutLayerIsWhereTheMacIsAsked() throws {
        let text = try Self.sources(of: "HwpxLayout").map { $0.1 }.joined(separator: "\n")
        XCTAssertTrue(text.contains("CTFontManager"), "the layout layer does not ask Core Text")
    }
}
