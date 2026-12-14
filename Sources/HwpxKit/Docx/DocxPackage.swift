// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// One part of the DOCX package. Section 7.
public struct DocxPart: Equatable, Sendable {
    /// The path of the part inside the package.
    public var name: String
    /// The bytes of the part.
    public var data: Data
    /// Whether the part is compressed in the ZIP container.
    public var isCompressed: Bool

    public init(name: String, data: Data, isCompressed: Bool = true) {
        self.name = name
        self.data = data
        self.isCompressed = isCompressed
    }
}

/// The parts of the DOCX package. Section 7.
///
/// The package holds the content types, the relationships, the document
/// properties, the document body, the styles, the settings, the font table
/// and, when the document needs them, the numbering, the comments, the
/// headers, the footers and the images.
public struct DocxPackage: Equatable, Sendable {
    /// The parts, in the order they are written into the container.
    public var parts: [DocxPart]
    /// The losses of the conversion, one line each.
    ///
    /// The losses live in the package, so a caller that takes the package
    /// takes the losses with it and cannot drop them.
    public var losses: [String]
    /// The warnings of the conversion, one line each.
    ///
    /// The warnings live in the package next to the losses, so a caller
    /// that takes the package takes the warnings with it.
    public var warnings: [String]

    public init(parts: [DocxPart] = [], losses: [String] = [], warnings: [String] = []) {
        self.parts = parts
        self.losses = losses
        self.warnings = warnings
    }

    /// The path of the part, when the package holds it.
    public func part(named name: String) -> DocxPart? {
        parts.first { $0.name == name }
    }

    /// The names of the parts, in order.
    public var names: [String] {
        parts.map { $0.name }
    }

    /// The bytes of the package, written through the project's own ZIP writer.
    public func build() throws -> Data {
        let writer = ZipWriter()
        for part in parts {
            try writer.addEntry(name: part.name, data: part.data, compress: part.isCompressed)
        }
        return writer.build()
    }
}

/// The names of the parts of the package. Section 7.
public enum DocxPartNames {
    public static let contentTypes = "[Content_Types].xml"
    public static let rootRels = "_rels/.rels"
    public static let coreProperties = "docProps/core.xml"
    public static let appProperties = "docProps/app.xml"
    public static let document = "word/document.xml"
    public static let styles = "word/styles.xml"
    public static let settings = "word/settings.xml"
    public static let fontTable = "word/fontTable.xml"
    public static let numbering = "word/numbering.xml"
    public static let comments = "word/comments.xml"
    public static let documentRels = "word/_rels/document.xml.rels"

    /// The header part with the given number, counted from one.
    public static func header(_ number: Int) -> String {
        "word/header\(number).xml"
    }

    /// The footer part with the given number, counted from one.
    public static func footer(_ number: Int) -> String {
        "word/footer\(number).xml"
    }

    /// The image part with the given number, counted from one.
    public static func image(_ number: Int) -> String {
        "word/media/image\(number).png"
    }
}

/// The relationship types of the package. Section 7.
public enum DocxRelationshipTypes {
    public static let officeDocument = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument"
    public static let coreProperties = "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties"
    public static let extendedProperties = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties"
    public static let styles = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles"
    public static let settings = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings"
    public static let fontTable = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/fontTable"
    public static let numbering = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering"
    public static let comments = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments"
    public static let header = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/header"
    public static let footer = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer"
    public static let image = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/image"
    public static let hyperlink = "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink"
}

/// The namespaces of the WordprocessingML parts. Section 7.
public enum DocxNamespaces {
    public static let word = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    /// The namespace of the root of a `.rels` file.
    public static let relationships = "http://schemas.openxmlformats.org/package/2006/relationships"
    /// The namespace of the `r:` prefix inside a part.
    ///
    /// The `r:id` of a part points at a relationship of the part, and the
    /// namespace of that prefix is the officeDocument one, not the namespace
    /// of the root of the `.rels` file. Word refuses a package whose `r:id`
    /// carries the wrong namespace: the file it points at is not found.
    public static let officeDocumentRelationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    public static let contentTypes = "http://schemas.openxmlformats.org/package/2006/content-types"
    public static let drawing = "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
    public static let drawingMain = "http://schemas.openxmlformats.org/drawingml/2006/main"
    public static let picture = "http://schemas.openxmlformats.org/drawingml/2006/picture"
    public static let wordprocessingShape = "http://schemas.microsoft.com/office/word/2010/wordprocessingShape"
    public static let coreProperties = "http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
    public static let extendedProperties = "http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"
    public static let dc = "http://purl.org/dc/elements/1.1/"
    public static let dcterms = "http://purl.org/dc/terms/"
    public static let xsi = "http://www.w3.org/2001/XMLSchema-instance"
}
