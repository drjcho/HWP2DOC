// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The encryption manifest of a protected package. Section 6.2.
///
/// A protected HWPX keeps its ZIP structure but encrypts the parts. The
/// manifest is the `META-INF/manifest.xml` part, which is never encrypted
/// itself. It lists every encrypted part as a file entry with an encryption
/// data element, in the package encryption form of the OpenDocument
/// standard.
///
/// The reader reads this part before any other part, so a protected package
/// is detected before a part is parsed and fails with a typed error instead
/// of a damaged-XML error.
public struct PackageEncryptionManifest: Equatable, Sendable {
    /// The path of the encryption manifest inside the package.
    public static let partPath = "META-INF/manifest.xml"

    /// The namespace of the OpenDocument manifest elements.
    public static let odfNamespace = "urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"

    /// What the manifest says about one encrypted part.
    public struct Entry: Equatable, Sendable {
        /// The path of the part inside the package.
        public let part: String
        /// The media type of the part.
        public let mediaType: String
        /// The encryption of the part.
        public let descriptor: EncryptionDescriptor
        /// Whether the manifest carries a checksum of the plain text.
        public let hasChecksum: Bool

        public init(
            part: String,
            mediaType: String,
            descriptor: EncryptionDescriptor,
            hasChecksum: Bool
        ) {
            self.part = part
            self.mediaType = mediaType
            self.descriptor = descriptor
            self.hasChecksum = hasChecksum
        }
    }

    /// The encrypted parts of the package, by path.
    public let entries: [String: Entry]

    public init(entries: [String: Entry] = [:]) {
        self.entries = entries
    }

    /// Whether the package declares any encrypted part.
    public var hasEncryptedParts: Bool {
        !entries.isEmpty
    }

    /// What the manifest says about the part at `path`.
    public func entry(for path: String) -> Entry? {
        entries[path]
    }
}

/// Reads the encryption manifest of a package. Section 6.2.
///
/// Every name and every parameter comes from the manifest, which is hostile
/// input: the lengths and the iteration count are checked before any
/// cryptographic call, and the iteration count is capped.
struct PackageEncryptionManifestParser {
    /// The depth the manifest may not pass. The reading seam uses the same
    /// depth for the parts of a package.
    private static let maximumDepth = 64

    /// The URI of the AES 256 cipher in CBC mode.
    private static let aes256CBC = "http://www.w3.org/2001/04/xmlenc#aes256-cbc"
    /// The URI of the SHA 256 digest.
    private static let sha256 = "http://www.w3.org/2000/09/xmldsig#sha256"

    /// Reads the manifest.
    ///
    /// - Throws: `HwpxError.malformedSection` when the manifest is not the
    ///   XML the reader expects.
    func parse(data: Data, xml: XMLParsing) throws -> PackageEncryptionManifest {
        var entries: [String: PackageEncryptionManifest.Entry] = [:]
        var unknownDepth = 0

        // The namespace prefixes the document binds, and the URI each one
        // names. The XML parser resolves the namespace of an element, but it
        // gives an attribute by its qualified name only, so the declarations
        // are read from the same document.
        let declarations = ManifestDeclarations.read(data, maximumDepth: Self.maximumDepth)

        // The state of the file entry the parser is inside.
        var currentPart: String?
        var currentMediaType = ""
        var algorithm = ""
        var keyDerivation = ""
        var checksum = ""
        var cipher = ""
        var salt = Data()
        var initializationVector = Data()
        var iterationCount = 1024
        var keyLength = 32
        var uncompressedSize = 0
        var checksumValue = Data()
        var hasChecksum = false
        var startKeyAlgorithm = ""

        try xml.parse(data, maximumDepth: Self.maximumDepth) { event in
            switch event {
            case .start(let element):
                if unknownDepth > 0 {
                    unknownDepth += 1
                    return
                }
                guard element.namespace == PackageEncryptionManifest.odfNamespace else {
                    unknownDepth += 1
                    return
                }
                // The attributes of the element, matched on the namespace URI
                // and the local name of the attribute, never on its prefix.
                let attributes = ManifestAttributes(
                    element.attributes,
                    declarations: declarations,
                    path: element.path
                )
                switch element.localName {
                case "manifest":
                    break
                case "file-entry":
                    let path = attributes.value("full-path") ?? ""
                    currentPart = path.isEmpty ? nil : path
                    currentMediaType = attributes.value("media-type") ?? ""
                    algorithm = ""
                    keyDerivation = ""
                    checksum = ""
                    cipher = ""
                    salt = Data()
                    initializationVector = Data()
                    iterationCount = 1024
                    keyLength = 32
                    uncompressedSize = 0
                    checksumValue = Data()
                    hasChecksum = false
                    startKeyAlgorithm = ""
                    if let size = attributes.intValue("size") {
                        uncompressedSize = size
                    }
                case "encryption-data":
                    if let type = attributes.value("checksum-type") {
                        checksum = Self.shortChecksumName(type)
                    }
                    if let value = attributes.value("checksum") {
                        checksumValue = Self.decodeBase64(value)
                        hasChecksum = true
                    }
                case "algorithm":
                    let name = attributes.value("algorithm-name") ?? ""
                    if name == Self.aes256CBC {
                        cipher = "AES256-CBC"
                    } else if !name.isEmpty {
                        // An algorithm the reader does not implement. The
                        // name is kept, so the descriptor check rejects it
                        // and names it.
                        cipher = name
                    }
                    if let vector = attributes.value("initialisation-vector") {
                        initializationVector = Self.decodeBase64(vector)
                    }
                case "key-derivation":
                    let name = attributes.value("key-derivation-name") ?? ""
                    if !name.isEmpty {
                        keyDerivation = name
                    }
                    if let value = attributes.intValue("iteration-count") {
                        iterationCount = value
                    }
                    if let value = attributes.intValue("key-size") {
                        keyLength = value
                    }
                    if let value = attributes.value("salt") {
                        salt = Self.decodeBase64(value)
                    }
                case "start-key-generation":
                    startKeyAlgorithm = attributes.value("start-key-generation-name") ?? ""
                default:
                    unknownDepth += 1
                }
            case .end(let element):
                if unknownDepth > 0 {
                    unknownDepth -= 1
                    return
                }
                guard element.namespace == PackageEncryptionManifest.odfNamespace else { return }
                switch element.localName {
                case "encryption-data":
                    // The start key generation names the digest of the
                    // password bytes, which the manifest gives as a URI.
                    if startKeyAlgorithm == Self.sha256 {
                        algorithm = "SHA256"
                    }
                    if let part = currentPart {
                        entries[part] = PackageEncryptionManifest.Entry(
                            part: part,
                            mediaType: currentMediaType,
                            descriptor: EncryptionDescriptor(
                                algorithm: algorithm,
                                keyDerivation: keyDerivation,
                                checksum: checksum,
                                cipher: cipher,
                                salt: salt,
                                initializationVector: initializationVector,
                                iterationCount: iterationCount,
                                keyLength: keyLength,
                                uncompressedSize: uncompressedSize,
                                checksumValue: checksumValue
                            ),
                            hasChecksum: hasChecksum
                        )
                    }
                    currentPart = nil
                case "file-entry":
                    currentPart = nil
                default:
                    break
                }
            case .text:
                break
            }
        }

        return PackageEncryptionManifest(entries: entries)
    }

    /// The short name of a checksum type, as the descriptor uses it.
    ///
    /// The manifest names the checksum with a URI; the descriptor names it
    /// with "SHA256". A checksum the reader does not implement keeps its
    /// URI, so the descriptor check rejects it and names it.
    private static func shortChecksumName(_ uri: String) -> String {
        if uri.hasSuffix("#sha256-1k") || uri.hasSuffix("#sha256") {
            return "SHA256"
        }
        return uri
    }

    /// Decodes a base64 value, ignoring what it cannot read.
    ///
    /// The manifest is hostile input: a value that is not base64 gives empty
    /// bytes, which the descriptor check then rejects with a typed error.
    private static func decodeBase64(_ value: String) -> Data {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Data() }
        return Data(base64Encoded: trimmed, options: [.ignoreUnknownCharacters]) ?? Data()
    }
}

/// The namespace prefixes a manifest declares, and the URI each one names.
///
/// The XML parser resolves the namespace of an element, but it gives an
/// attribute by its qualified name only, and it does not report the
/// namespace declarations at all. The declarations are read from the same
/// document with a parser that reports them, so the prefix of an attribute
/// resolves through the URI the document binds it to.
private struct ManifestDeclarations {
    /// The prefixes each element binds, by the path of the element.
    private let scopes: [String: [String: String]]

    /// Reads the declarations of a manifest.
    ///
    /// The document is hostile input, so the parser reads it the way the
    /// reading seam does: external entities are not resolved, and the
    /// nesting is capped.
    ///
    /// - Parameters:
    ///   - data: the bytes of the manifest.
    ///   - maximumDepth: the depth the document may not pass.
    static func read(_ data: Data, maximumDepth: Int) -> ManifestDeclarations {
        let delegate = DeclarationDelegate(maximumDepth: maximumDepth)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        // Namespace processing is off, so the parser reports the namespace
        // declarations as the attributes they are.
        parser.shouldProcessNamespaces = false
        parser.parse()
        return ManifestDeclarations(scopes: delegate.scopes)
    }

    /// The URI a prefix names at the element the path names, or nil when the
    /// document binds it to none there.
    func uri(for prefix: String, at path: String) -> String? {
        scopes[path]?[prefix]
    }
}

/// The attributes of an element, matched on the namespace URI and the local
/// name of the attribute.
///
/// An attribute without a prefix is in no namespace at all, and an attribute
/// whose prefix the document binds to none is ignored.
private struct ManifestAttributes {
    private let attributes: [String: String]
    private let declarations: ManifestDeclarations
    private let path: String

    init(_ attributes: [String: String], declarations: ManifestDeclarations, path: String) {
        self.attributes = attributes
        self.declarations = declarations
        self.path = path
    }

    /// The value of the attribute in the ODF manifest namespace, or nil when
    /// the element has no such attribute.
    func value(_ localName: String) -> String? {
        for (key, value) in attributes {
            guard let resolved = resolve(key) else { continue }
            guard resolved.namespace == PackageEncryptionManifest.odfNamespace else { continue }
            guard resolved.localName == localName else { continue }
            return value
        }
        return nil
    }

    /// The value of the attribute in the ODF manifest namespace as an
    /// integer, or nil when the element has no such attribute or the value
    /// is not a number.
    func intValue(_ localName: String) -> Int? {
        value(localName).flatMap(Int.init)
    }

    /// The namespace and the local name of an attribute, or nil when the
    /// prefix of the attribute binds to no namespace.
    private func resolve(_ key: String) -> (namespace: String?, localName: String)? {
        guard let colon = key.firstIndex(of: ":") else {
            // An attribute without a prefix is in no namespace at all.
            return (nil, key)
        }
        let prefix = String(key[key.startIndex..<colon])
        let localName = String(key[key.index(after: colon)...])
        guard let uri = declarations.uri(for: prefix, at: path) else { return nil }
        return (uri, localName)
    }
}

/// Reads the namespace declarations of a document and the scope each element
/// sees.
private final class DeclarationDelegate: NSObject, XMLParserDelegate {
    private let maximumDepth: Int
    /// The prefixes each element binds, by the path of the element.
    var scopes: [String: [String: String]] = [:]
    private var stack: [[String: String]] = []
    private var path: [String] = []
    private var depth = 0

    init(maximumDepth: Int) {
        self.maximumDepth = maximumDepth
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        depth += 1
        guard depth <= maximumDepth else {
            parser.abortParsing()
            return
        }
        // A declaration holds for the element that carries it and for
        // everything under it, so the scope of the element is the scope of
        // its parent with the declarations of the element added.
        var scope = stack.last ?? [:]
        for (key, value) in attributeDict {
            guard key == "xmlns" || key.hasPrefix("xmlns:") else { continue }
            let prefix = key == "xmlns" ? "" : String(key.dropFirst("xmlns:".count))
            scope[prefix] = value
        }
        stack.append(scope)
        path.append(elementName)
        scopes[path.joined(separator: "/")] = scope
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        depth -= 1
        if !stack.isEmpty { stack.removeLast() }
        if !path.isEmpty { path.removeLast() }
    }
}
