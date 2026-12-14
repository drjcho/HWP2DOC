// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The manifest of a package. Section 5, rule 5.
///
/// The manifest is the `Contents/content.hpf` part of the package. It carries
/// two things the reader needs:
///
/// - the manifest: every part of the package under an identifier, with the
///   path of the part and its media type.
/// - the spine: the identifiers of the body parts, in the order the document
///   reads them.
///
/// The reader resolves the section order and the image paths through this
/// part. It never assumes a part is named `section0.xml` or that an image
/// lives in `BinData/`.
public struct PackageManifest: Equatable, Sendable {
    /// The path of the manifest inside the package.
    public static let partPath = "Contents/content.hpf"

    /// The path of the header part inside the package.
    ///
    /// The header carries the shared definitions of the document. The reader
    /// reads it from this path.
    public static let headerPartPath = "Contents/header.xml"

    /// The folder the manifest sits in. A manifest names the parts of the
    /// package relative to this folder.
    static let contentsFolder = "Contents"

    /// The identifiers that name the header part.
    ///
    /// A package that names the header with an identifier rather than with
    /// its path still names the header.
    static let headerIdentifiers: Set<String> = ["header"]

    /// The media types that name the header part.
    ///
    /// A package that gives the header a media type of its own still names
    /// the header.
    static let headerMediaTypes: Set<String> = [
        "application/hwpml-header+xml",
        "application/vnd.hancom.header+xml"
    ]

    /// One part of the package, as the manifest lists it.
    public struct Item: Equatable, Sendable {
        /// The identifier the manifest gives the part.
        public let id: String
        /// The path of the part inside the package.
        public let path: String
        /// The media type the manifest gives the part.
        public let mediaType: String
        /// Whether the manifest marks the part as embedded in the package.
        ///
        /// An embedded part is a binary item: the bytes live in the package.
        public let isEmbedded: Bool

        public init(id: String, path: String, mediaType: String, isEmbedded: Bool = false) {
            self.id = id
            self.path = path
            self.mediaType = mediaType
            self.isEmbedded = isEmbedded
        }
    }

    /// The parts of the package, by identifier.
    public let items: [String: Item]

    /// The identifiers of the body parts, in the order the document reads them.
    public let spine: [String]

    /// Whether the manifest marks the package as a distribution document.
    ///
    /// A distribution document is protected with a key the user does not
    /// hold, so the reader stops with the typed error `distributionLocked`.
    /// The specification names the marker only as "a distribution document in
    /// `content.hpf`", so the reader accepts a metadata element or an
    /// attribute that names it. The tests record the assumption.
    public let isDistributionDocument: Bool

    public init(items: [String: Item] = [:], spine: [String] = [], isDistributionDocument: Bool = false) {
        self.items = items
        self.spine = spine
        self.isDistributionDocument = isDistributionDocument
    }

    /// The part the manifest gives under `id`.
    public func item(_ id: String) -> Item? {
        items[id]
    }

    /// The path of the part the manifest gives under `id`.
    public func path(_ id: String) -> String? {
        items[id]?.path
    }

    /// The identifiers of the parts that carry the body of the document.
    ///
    /// The spine names the body parts in order. A package that also lists the
    /// header in the spine, as the reference packages do, keeps only the
    /// parts that are not the header.
    public var bodyIDs: [String] {
        spine.filter { !isHeader(items[$0]) }
    }

    /// Whether a part is the header of the package.
    ///
    /// The header carries the shared definitions and not body text, so it is
    /// never a body section, however the spine names it. A package names the
    /// header by the path it resolves to, by an identifier that says so, or
    /// by a media type that says so. The href text alone does not decide it:
    /// the same part is named `header.xml` by one package and
    /// `Contents/header.xml` by another.
    func isHeader(_ item: Item?) -> Bool {
        guard let item else { return false }
        if resolvedPath(of: item) == Self.headerPartPath { return true }
        if Self.headerIdentifiers.contains(item.id.lowercased()) { return true }
        if Self.headerMediaTypes.contains(item.mediaType.lowercased()) { return true }
        return false
    }

    /// The path of a part inside the package, as the reader resolves it.
    ///
    /// The manifest gives the path of a part relative to the folder the
    /// manifest sits in, which is `Contents/`. A package that gives the path
    /// relative to the root of the package is read the same way.
    func resolvedPath(of item: Item) -> String {
        let href = item.path
        if href.hasPrefix(Self.contentsFolder + "/") { return href }
        if href.hasPrefix("/") { return String(href.dropFirst()) }
        return Self.contentsFolder + "/" + href
    }

    /// The binary items of the package, by identifier.
    ///
    /// A binary item is a part the manifest marks as embedded. A manifest
    /// that marks nothing as embedded falls back to the parts under
    /// `BinData/`, which is where the format keeps its images.
    public func binaryItems() -> [String: Item] {
        var result: [String: Item] = [:]
        for (id, item) in items where item.isEmbedded {
            result[id] = item
        }
        if result.isEmpty {
            for (id, item) in items where item.path.hasPrefix("BinData/") {
                result[id] = item
            }
        }
        return result
    }
}

/// Reads the manifest of a package. Section 5, rule 5.
struct PackageManifestParser {
    /// The elements the manifest holds, by local name in the OPF namespace.
    private static let knownElements: Set<String> = [
        "package", "metadata", "manifest", "item", "spine", "itemref", "meta"
    ]

    /// The names that mark the package as a distribution document.
    ///
    /// The specification says only that a distribution document is "marked as a
    /// distribution document in `content.hpf`". The reader accepts a
    /// metadata element or an attribute whose name carries that word, and a
    /// metadata element whose value says the package is a distribution
    /// document. The tests record the assumption.
    private static let distributionNames: Set<String> = [
        "distribution", "distribution-document", "distributionDocument",
        "is-distribution", "isDistribution", "distribution-doc"
    ]

    /// The document the manifest describes.
    ///
    /// - Throws: `HwpxError.malformedSection` when the manifest is not the
    ///   XML the reader expects.
    func parse(data: Data, xml: XMLParsing) throws -> PackageManifest {
        var items: [String: PackageManifest.Item] = [:]
        var spine: [String] = []
        var isDistributionDocument = false
        var inManifest = false
        var inSpine = false
        var unknownDepth = 0

        try xml.parse(data, maximumDepth: 64) { event in
            switch event {
            case .start(let element):
                if unknownDepth > 0 {
                    if !Self.knownElements.contains(element.localName) { unknownDepth += 1 }
                    return
                }
                guard element.namespace == HWPXNamespace.opf else {
                    // An element outside the manifest namespace is not part of
                    // the manifest. Its subtree is skipped.
                    unknownDepth += 1
                    return
                }
                switch element.localName {
                case "package", "metadata":
                    break
                case "manifest":
                    inManifest = true
                case "spine":
                    inSpine = true
                case "item":
                    guard inManifest else { return }
                    guard let id = element.attribute("id"), !id.isEmpty else { return }
                    let path = element.attribute("href") ?? ""
                    let mediaType = element.attribute("media-type") ?? ""
                    let embedded = Self.isEmbedded(element)
                    items[id] = PackageManifest.Item(
                        id: id,
                        path: path,
                        mediaType: mediaType,
                        isEmbedded: embedded
                    )
                case "itemref":
                    guard inSpine else { return }
                    guard let idref = element.attribute("idref"), !idref.isEmpty else { return }
                    spine.append(idref)
                case "meta":
                    // A metadata element that names a distribution document
                    // marks the package as one.
                    let name = (element.attribute("name") ?? "").lowercased()
                    let value = (element.attribute("content") ?? "").lowercased()
                    if Self.distributionNames.contains(name) {
                        isDistributionDocument = true
                    } else if Self.namesDistribution(value) {
                        isDistributionDocument = true
                    }
                default:
                    unknownDepth += 1
                }
            case .end(let element):
                if unknownDepth > 0 {
                    if !Self.knownElements.contains(element.localName) { unknownDepth -= 1 }
                    return
                }
                guard element.namespace == HWPXNamespace.opf else { return }
                switch element.localName {
                case "manifest": inManifest = false
                case "spine": inSpine = false
                default: break
                }
            case .text:
                break
            }
        }

        return PackageManifest(
            items: items,
            spine: spine,
            isDistributionDocument: isDistributionDocument
        )
    }

    /// Whether a metadata value says the package is a distribution document.
    private static func namesDistribution(_ value: String) -> Bool {
        guard !value.isEmpty else { return false }
        let lowered = value.lowercased()
        guard lowered.contains("distribution") else { return false }
        // A value that turns the flag off is not a marker.
        return lowered != "false" && lowered != "0" && lowered != "none" && lowered != "no"
    }

    /// Whether the manifest marks the part as embedded in the package.
    ///
    /// The attribute is spelled `isEmbeded` in the format, without the second
    /// `d`. A package that spells it the other way is read the same.
    private static func isEmbedded(_ element: XMLElement) -> Bool {
        for name in ["isEmbeded", "isEmbedded"] {
            if let value = element.attribute(name) {
                return value == "1" || value.lowercased() == "true"
            }
        }
        return false
    }
}
