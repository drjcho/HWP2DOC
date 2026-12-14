// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The namespaces of the format. Section 5.
///
/// The reader matches an element on its namespace URI and its local name,
/// never on its prefix: a file that renames the prefix of the paragraph
/// namespace from `hp` to `zz` is the same file.
public enum HWPXNamespace {
    /// The namespace of the header part.
    public static let head = "http://www.hancom.co.kr/hwpml/2011/head"
    /// The namespace of the body parts.
    public static let paragraph = "http://www.hancom.co.kr/hwpml/2011/paragraph"
    /// The namespace of the section element that wraps a body part.
    public static let section = "http://www.hancom.co.kr/hwpml/2011/section"
    /// The namespace of the core resources, such as the binary items.
    public static let core = "http://www.hancom.co.kr/hwpml/2011/core"
    /// The namespace of the package manifest.
    public static let opf = "http://www.idpf.org/2007/opf/"

    /// The name of an element, in a namespace.
    public struct Name: Hashable, Sendable {
        /// The URI of the namespace, or nil when the element has none.
        public let namespace: String?
        /// The name of the element without its prefix.
        public let localName: String

        public init(namespace: String?, localName: String) {
            self.namespace = namespace
            self.localName = localName
        }

        /// A name in the body namespace.
        static func paragraph(_ localName: String) -> Name {
            Name(namespace: HWPXNamespace.paragraph, localName: localName)
        }

        /// A name in the header namespace.
        static func head(_ localName: String) -> Name {
            Name(namespace: HWPXNamespace.head, localName: localName)
        }

        /// A name in the section namespace.
        static func section(_ localName: String) -> Name {
            Name(namespace: HWPXNamespace.section, localName: localName)
        }

        /// A name in the core namespace.
        static func core(_ localName: String) -> Name {
            Name(namespace: HWPXNamespace.core, localName: localName)
        }
    }
}

