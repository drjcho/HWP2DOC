// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// A reference from a section to a header or a footer part.
public struct HeaderFooterReference: Equatable, Sendable {
    /// Whether the reference names a header or a footer.
    public enum Kind: String, Equatable, Sendable {
        case header
        case footer
    }

    /// Whether the reference names a header or a footer.
    public var kind: Kind
    /// The identifier the reference carries.
    public var id: Int
    /// The path of the part inside the package.
    public var partName: String

    public init(kind: Kind, id: Int = 0, partName: String = "") {
        self.kind = kind
        self.id = id
        self.partName = partName
    }
}
