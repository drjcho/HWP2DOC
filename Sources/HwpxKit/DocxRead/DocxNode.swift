// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One element of a part of a Word document, read into a small tree.
///
/// The parts of a DOCX file are small enough to hold whole, and the reader
/// of the Word format looks around an element (the properties before the
/// text of a run, the grid before the rows of a table), so a tree is the
/// plain way to read them. Names and attributes are kept by their local
/// name: the prefixes of WordprocessingML are a convention, not a rule.
final class DocxNode {
    let name: String
    let attributes: [String: String]
    private(set) var children: [DocxNode] = []
    var text = ""
    /// The element that holds this one.
    weak var parent: DocxNode?

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    func append(_ child: DocxNode) {
        child.parent = self
        children.append(child)
    }

    /// The paragraph next to this one among its siblings, before or after.
    func siblingParagraph(after: Bool) -> DocxNode? {
        guard let parent, let index = parent.children.firstIndex(where: { $0 === self }) else { return nil }
        let range = after ? Array(parent.children[(index + 1)...]) : Array(parent.children[..<index].reversed())
        for node in range {
            if node.name == "p" { return node }
            if ["bookmarkStart", "bookmarkEnd", "proofErr", "commentRangeStart", "commentRangeEnd"].contains(node.name) { continue }
            return nil
        }
        return nil
    }

    /// The first child of a local name.
    func child(_ name: String) -> DocxNode? {
        children.first { $0.name == name }
    }

    /// The children of a local name.
    func all(_ name: String) -> [DocxNode] {
        children.filter { $0.name == name }
    }

    /// The first element of a local name anywhere below, depth first.
    func descendant(_ name: String) -> DocxNode? {
        for child in children {
            if child.name == name { return child }
            if let found = child.descendant(name) { return found }
        }
        return nil
    }

    /// An attribute by its local name.
    func attr(_ name: String) -> String? { attributes[name] }

    func int(_ name: String) -> Int? {
        guard let value = attributes[name] else { return nil }
        if let number = Int(value) { return number }
        if let number = Double(value) { return Int(number.rounded()) }
        return nil
    }

    /// The value of a toggle property such as `w:b`: present and not
    /// switched off.
    var isOn: Bool {
        guard let value = attributes["val"] else { return true }
        return !["0", "false", "off", "none"].contains(value.lowercased())
    }

    /// Parses a part into a tree.
    static func parse(_ data: Data) throws -> DocxNode {
        let root = DocxNode(name: "#document", attributes: [:])
        var stack = [root]
        try FoundationXMLParser().parse(data, maximumDepth: 512) { event in
            switch event {
            case .start(let element):
                var attributes: [String: String] = [:]
                for (key, value) in element.attributes {
                    let local = key.split(separator: ":").last.map(String.init) ?? key
                    attributes[local] = value
                }
                let node = DocxNode(name: element.localName, attributes: attributes)
                stack.last?.append(node)
                stack.append(node)
            case .end:
                if stack.count > 1 { stack.removeLast() }
            case .text(let string):
                stack.last?.text += string
            }
        }
        return root
    }
}
