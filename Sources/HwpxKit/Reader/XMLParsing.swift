// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The XML parsing seam. Section 4, platform seams.
///
/// The reader parses XML with Foundation's XMLParser. External entity
/// resolution is off, and the nesting depth is capped, so a hostile part
/// cannot exhaust the stack or read the file system.
public protocol XMLParsing {
    /// Parses `data` and calls `handler` for every element, in document order.
    ///
    /// - Throws: `HwpxError.nestingTooDeep` when the document nests deeper
    ///   than the limit.
    func parse(_ data: Data, maximumDepth: Int, handler: @escaping (XMLEvent) -> Void) throws
}

/// One event of an XML document.
public enum XMLEvent {
    /// The start of an element.
    case start(XMLElement)
    /// The end of an element.
    case end(XMLElement)
    /// The text inside an element.
    case text(String)
}

/// One element of an XML document.
public struct XMLElement: Equatable, Sendable {
    /// The name of the element, with its namespace prefix.
    public let name: String
    /// The local name of the element, without its prefix.
    public let localName: String
    /// The URI of the namespace of the element, or nil when it has none.
    public let namespace: String?
    /// The attributes of the element, keyed by their qualified name.
    public let attributes: [String: String]
    /// The path of the element inside the part.
    public let path: String

    public init(
        name: String,
        localName: String,
        namespace: String? = nil,
        attributes: [String: String],
        path: String
    ) {
        self.name = name
        self.localName = localName
        self.namespace = namespace
        self.attributes = attributes
        self.path = path
    }

    /// The name of the element in the namespace it belongs to. This is what
    /// the reader matches on, never the prefix.
    public var xmlName: HWPXNamespace.Name {
        HWPXNamespace.Name(namespace: namespace, localName: localName)
    }

    /// The value of an attribute, or nil when the element has no such one.
    public func attribute(_ name: String) -> String? {
        attributes[name]
    }

    /// The value of an attribute, or the fallback when the element has no
    /// such one.
    public func attribute(_ name: String, default fallback: String) -> String {
        attributes[name] ?? fallback
    }

    /// The value of an attribute as an integer.
    public func intAttribute(_ name: String) -> Int? {
        attributes[name].flatMap(Int.init)
    }

    /// The value of an attribute as an integer, with the fallback.
    public func intAttribute(_ name: String, default fallback: Int) -> Int {
        intAttribute(name) ?? fallback
    }
}

/// The Foundation implementation of the XML parsing seam.
public struct FoundationXMLParser: XMLParsing {
    public init() {}

    public    func parse(_ data: Data, maximumDepth: Int, handler: @escaping (XMLEvent) -> Void) throws {
        let delegate = ParsingDelegate(maximumDepth: maximumDepth, handler: handler)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        // Namespace processing is on, so the reader can match an element on
        // its namespace URI and its local name, never on its prefix.
        parser.shouldProcessNamespaces = true
        guard parser.parse() else {
            if let error = delegate.depthError {
                throw error
            }
            throw HwpxError.malformedSection(parser.parserError?.localizedDescription ?? "the XML is damaged")
        }
        if let error = delegate.depthError {
            throw error
        }
    }
}

private final class ParsingDelegate: NSObject, XMLParserDelegate {
    private let maximumDepth: Int
    private let handler: (XMLEvent) -> Void
    private var depth = 0
    private var path: [String] = []
    private var text = ""
    private var openElements: [XMLElement] = []
    private(set) var depthError: HwpxError?

    init(maximumDepth: Int, handler: @escaping (XMLEvent) -> Void) {
        self.maximumDepth = maximumDepth
        self.handler = handler
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        flushText()
        depth += 1
        if depth > maximumDepth {
            depthError = .nestingTooDeep(maximumDepth)
            parser.abortParsing()
            return
        }
        // With namespace processing on, the parser gives the local name and
        // the namespace URI, and the qualified name keeps the prefix.
        let qualified = qName ?? elementName
        path.append(qualified)
        let element = XMLElement(
            name: qualified,
            localName: elementName,
            namespace: namespaceURI,
            attributes: attributeDict,
            path: path.joined(separator: "/")
        )
        openElements.append(element)
        handler(.start(element))
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        flushText()
        if depthError != nil { return }
        // The end event carries the same element as the start event, so a
        // parser can read the attributes of an element when it closes.
        let element = openElements.popLast() ?? XMLElement(
            name: qName ?? elementName,
            localName: elementName,
            namespace: namespaceURI,
            attributes: [:],
            path: path.joined(separator: "/")
        )
        handler(.end(element))
        if !path.isEmpty { path.removeLast() }
        depth -= 1
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    private func flushText() {
        guard !text.isEmpty else { return }
        let value = text
        text = ""
        handler(.text(value))
    }
}
