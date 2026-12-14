// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Records the elements and the attributes the reader did not know.
/// Section 6.3 and 6.4.
///
/// An unknown element or attribute never fails the read. The subtree of an
/// unknown element is skipped, and the element is recorded once per distinct
/// name, with a count of how many times it occurred and the part plus the
/// element path. No line number: the XML parser does not give one that
/// survives a round trip.
///
/// The recorder is a reference type so that a parser can fill it from inside
/// an escaping closure.
public final class UnknownElementRecorder {
    private var occurrences: [String: Occurrence] = [:]
    private var order: [String] = []
    private var attributeOccurrences: [String: AttributeOccurrence] = [:]
    private var attributeOrder: [String] = []

    /// One distinct unknown element.
    public struct Occurrence: Equatable, Sendable {
        /// The name of the element, with its namespace prefix.
        public let elementName: String
        /// The package part the element was found in.
        public let part: String
        /// The path of the element inside the part.
        public let path: String
        /// How many times the element occurred.
        public var count: Int
    }

    /// One distinct unknown attribute.
    public struct AttributeOccurrence: Equatable, Sendable {
        /// The name of the attribute, with its namespace prefix when it has
        /// one.
        public let attributeName: String
        /// The name of the element the attribute was found on.
        public let elementName: String
        /// The package part the attribute was found in.
        public let part: String
        /// The path of the element inside the part.
        public let path: String
        /// How many times the attribute occurred.
        public var count: Int
    }

    public init() {}

    /// Records one occurrence of an unknown element.
    public func record(elementName: String, part: String, path: String) {
        if var existing = occurrences[elementName] {
            existing.count += 1
            occurrences[elementName] = existing
        } else {
            occurrences[elementName] = Occurrence(
                elementName: elementName,
                part: part,
                path: path,
                count: 1
            )
            order.append(elementName)
        }
    }

    /// Records one occurrence of an unknown attribute.
    public func record(attributeName: String, elementName: String, part: String, path: String) {
        if var existing = attributeOccurrences[attributeName] {
            existing.count += 1
            attributeOccurrences[attributeName] = existing
        } else {
            attributeOccurrences[attributeName] = AttributeOccurrence(
                attributeName: attributeName,
                elementName: elementName,
                part: part,
                path: path,
                count: 1
            )
            attributeOrder.append(attributeName)
        }
    }

    /// The distinct unknown elements, in the order they were first seen.
    public var recorded: [Occurrence] {
        order.compactMap { occurrences[$0] }
    }

    /// The distinct unknown attributes, in the order they were first seen.
    public var recordedAttributes: [AttributeOccurrence] {
        attributeOrder.compactMap { attributeOccurrences[$0] }
    }

    /// Whether any unknown element or attribute was recorded.
    public var isEmpty: Bool {
        occurrences.isEmpty && attributeOccurrences.isEmpty
    }

    /// Adds one report entry per distinct unknown element.
    public func addEntries(to report: inout ConversionReport) {
        for occurrence in recorded {
            report.add(
                severity: .warning,
                code: "unknown.element",
                message: "the element \(occurrence.elementName) is not known and was skipped",
                part: occurrence.part,
                path: occurrence.path,
                count: occurrence.count
            )
        }
        for occurrence in recordedAttributes {
            report.add(
                severity: .warning,
                code: "unknown.attribute",
                message: "the attribute \(occurrence.attributeName) on \(occurrence.elementName) is not known and was ignored",
                part: occurrence.part,
                path: occurrence.path,
                count: occurrence.count
            )
        }
    }
}
