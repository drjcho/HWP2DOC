// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The XML writer of the DOCX writer. Section 7.
///
/// The writer produces text only. Element names and attribute names are
/// written by the writer itself and are never escaped, so a caller cannot
/// inject a name. Attribute values and text are escaped and stripped of the
/// characters XML 1.0 does not allow.
public struct XmlWriter {
    private var out = ""
    private var stack: [Frame] = []

    private struct Frame {
        let name: String
        /// Whether the element holds a child element or text.
        var hasContent: Bool
        /// Whether the opening tag is closed already.
        var closed: Bool
    }

    public init() {}

    /// The text written so far.
    public var text: String { out }

    /// Opens an element. The element stays open until `end` is called.
    public mutating func begin(_ name: String, _ attributes: [(String, String)] = []) {
        flushOpenTag()
        out += "<" + name
        for (key, value) in attributes {
            out += " " + key + "=\"" + Self.escapeAttribute(value) + "\""
        }
        stack.append(Frame(name: name, hasContent: false, closed: false))
    }

    /// Closes the open element.
    ///
    /// An element without children is written as an empty element, so the
    /// output stays short and Word reads it the same.
    public mutating func end() {
        guard let frame = stack.popLast() else { return }
        if frame.hasContent {
            out += "</" + frame.name + ">"
        } else if frame.closed {
            out += "</" + frame.name + ">"
        } else {
            out += "/>"
        }
        markParent()
    }

    /// Writes an element with text inside.
    ///
    /// An empty value leaves the element without content, so it is written
    /// as an empty element.
    public mutating func element(_ name: String, _ value: String, _ attributes: [(String, String)] = []) {
        begin(name, attributes)
        if !value.isEmpty {
            writeText(value)
        }
        end()
    }

    /// Writes XML that was built elsewhere, without escaping it.
    ///
    /// The text must be XML the writer produced. It is used to place a
    /// finished element inside another one.
    public mutating func writeRaw(_ value: String) {
        flushOpenTag()
        out += value
        markParent()
    }

    /// Writes text inside the open element.
    public mutating func writeText(_ value: String) {
        flushOpenTag()
        out += Self.escapeText(value)
        if !value.isEmpty {
            markParent()
        }
    }

    /// Writes a text element that keeps its leading and trailing spaces.
    public mutating func textElement(_ value: String) {
        let keep = value.hasPrefix(" ") || value.hasSuffix(" ")
        begin("w:t", keep ? [("xml:space", "preserve")] : [])
        writeText(value)
        end()
    }

    /// Writes the document around the body text.
    ///
    /// The body is the text written before the call, so the caller writes the
    /// body first and names the root element at the end. When the body
    /// already carries the root element, the root is written around the
    /// content of that element, so the part holds one root and not two.
    @discardableResult
    public mutating func wrapRoot(_ name: String, _ namespaces: [(String, String)]) -> String {
        let body = out
        if let range = body.range(of: "<\(name)"),
           let open = body[range.lowerBound...].range(of: ">"),
           let close = body.range(of: "</\(name)>", options: .backwards) {
            // The head is the opening tag without its closing bracket, so
            // the root is written once and not twice.
            let head = String(body[range.lowerBound..<open.lowerBound])
            let content = String(body[open.upperBound..<close.lowerBound])
            let result = buildRoot(content, name, namespaces, head: head)
            out = result
            return result
        }
        let result = buildRoot(body, name, namespaces)
        out = result
        return result
    }

    /// The document around a body.
    ///
    /// - Parameter head: the opening tag of the root, when the body already
    ///   carries one. The namespaces of the root are then the ones the
    ///   caller gave with the tag.
    private func buildRoot(
        _ body: String,
        _ name: String,
        _ namespaces: [(String, String)],
        head: String? = nil
    ) -> String {
        var result = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
        if let head {
            result += head + ">"
        } else {
            result += "<" + name
            for (prefix, uri) in namespaces {
                result += " xmlns:" + prefix + "=\"" + Self.escapeAttribute(uri) + "\""
            }
            result += ">"
        }
        result += body
        result += "</" + name + ">"
        return result
    }

    /// Writes the closing bracket of the opening tag of the open element.
    ///
    /// The bracket is written only when content follows, so an element that
    /// never takes content becomes an empty element.
    private mutating func flushOpenTag() {
        guard !stack.isEmpty, !stack[stack.count - 1].closed else { return }
        out += ">"
        stack[stack.count - 1].closed = true
    }

    /// Marks the parent of the open element as holding a child.
    private mutating func markParent() {
        guard !stack.isEmpty else { return }
        stack[stack.count - 1].hasContent = true
    }

    /// Escapes a text value for XML.
    public static func escapeText(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.count)
        for character in value.unicodeScalars {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            default:
                if isLegal(character) {
                    out.unicodeScalars.append(character)
                }
            }
        }
        return out
    }

    /// Escapes an attribute value for XML.
    public static func escapeAttribute(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.count)
        for character in value.unicodeScalars {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&apos;"
            default:
                if isLegal(character) {
                    out.unicodeScalars.append(character)
                }
            }
        }
        return out
    }

    /// Whether a scalar is legal in XML 1.0.
    ///
    /// XML 1.0 allows the characters of the document, tab, carriage return
    /// and line feed. Every other code point is illegal, including the
    /// surrogate range and the control characters below space.
    public static func isLegal(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x9, 0xA, 0xD:
            return true
        case 0x20...0xD7FF:
            return true
        case 0xE000...0xFFFD:
            return true
        case 0x10000...0x10FFFF:
            return true
        default:
            return false
        }
    }
}
