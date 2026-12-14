// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// A properties element whose children are written in schema order.
///
/// Section 7: Word rejects a file whose `w:pPr`, `w:rPr`, `w:tblPr`, `w:tcPr`
/// and `w:sectPr` children are out of schema order. The children are collected
/// first and written in the order of the schema table, so a caller cannot
/// write them out of order by accident.
public struct DocxProperties {
    /// The name of the element, for example `w:pPr`.
    public let name: String
    /// The schema order of the children.
    public let order: [String]
    /// The children, each with its name and its XML text.
    private var children: [(name: String, xml: String)]
    /// The attributes of the element, in the order they were added.
    private var attributes: [(name: String, value: String)]

    public init(name: String, order: [String]) {
        self.name = name
        self.order = order
        self.children = []
        self.attributes = []
    }

    /// Adds an attribute to the element.
    ///
    /// Some elements of the schema carry their values as attributes and not
    /// as children: `w:rFonts` holds the four names of the faces, and
    /// `w:style` holds the kind, the identifier and the default flag.
    public mutating func attribute(_ name: String, _ value: String) {
        attributes.append((name: name, value: value))
    }

    /// Adds a child element. A child whose name is not in the schema order
    /// is written last, so an unknown child never breaks the known ones.
    public mutating func add(_ childName: String, _ xml: String) {
        children.append((name: childName, xml: xml))
    }

    /// Puts a child element in the place of the child of the same name, or
    /// adds it when there is none.
    public mutating func replace(_ childName: String, _ xml: String) {
        children.removeAll { $0.name == childName }
        children.append((name: childName, xml: xml))
    }

    /// Removes the child elements of a name.
    public mutating func remove(_ childName: String) {
        children.removeAll { $0.name == childName }
    }

    /// Adds a child element built by a closure.
    public mutating func add(_ childName: String, _ build: (inout XmlWriter) -> Void) {
        var writer = XmlWriter()
        build(&writer)
        add(childName, writer.text)
    }

    /// Whether the element holds a child or an attribute.
    public var isEmpty: Bool { children.isEmpty && attributes.isEmpty }

    /// Whether the element holds a child of a name.
    public func contains(_ childName: String) -> Bool {
        children.contains { $0.name == childName }
    }

    /// The XML of the element, with the children in schema order.
    public var xml: String {
        let ranked = children.enumerated().sorted { left, right in
            let leftRank = rank(of: left.element.name)
            let rightRank = rank(of: right.element.name)
            if leftRank != rightRank { return leftRank < rightRank }
            return left.offset < right.offset
        }.map { $0.element }
        var writer = XmlWriter()
        writer.begin(name, attributes.map { ($0.name, $0.value) })
        for child in ranked {
            writer.writeRaw(child.xml)
        }
        writer.end()
        return writer.text
    }

    private func rank(of childName: String) -> Int {
        order.firstIndex(of: childName) ?? order.count
    }
}
