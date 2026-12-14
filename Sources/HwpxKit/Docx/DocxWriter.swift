// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The DOCX writer of the neutral model. Section 7.
///
/// The writer turns the document into a DOCX package. The output is
/// deterministic: no timestamp, no random identifier, so two runs produce
/// byte identical files.
public struct DocxWriter {
    private let document: Document
    private let transcoder: ImageTranscoder
    private let fontResolver: FontResolver?

    /// The writer of the document.
    ///
    /// - Parameters:
    ///   - document: the document to write.
    ///   - transcoder: the transcoder of the images.
    ///   - fontResolver: the resolver of the fonts, when the names of the
    ///     document are replaced by the faces that exist. Section 10: the
    ///     writer takes the resolver from the caller and never asks the Mac
    ///     which fonts are installed. Without a resolver the names of the
    ///     document are written untouched.
    public init(
        document: Document,
        transcoder: ImageTranscoder = ImageIOTranscoder(),
        fontResolver: FontResolver? = nil
    ) {
        self.document = document
        self.transcoder = transcoder
        self.fontResolver = fontResolver
    }

    /// The counts of what the writer wrote, and the losses of the
    /// conversion.
    ///
    /// The counts are what the writer put into the package. A count of the
    /// reader that the writer does not reach must have a loss entry, so
    /// nothing is lost quietly.
    public struct Result {
        /// The package of the document.
        public var package: DocxPackage
        /// The counts of what was written.
        public var counts: ConversionReport.Counts
        /// The losses of the conversion.
        public var losses: [String]
        /// The warnings of the conversion.
        public var warnings: [String]
    }

    /// The package of the document, with the counts and the losses.
    public func writeWithCounts() -> Result {
        let context = DocxContext()
        context.fontResolver = fontResolver
        let package = write(context: context)
        return Result(
            package: package,
            counts: context.counts,
            losses: context.losses,
            warnings: context.warnings
        )
    }

    /// The package of the document.
    ///
    /// The parts are in the order of section 7: the content types, the
    /// relationships of the root, the document properties, the document, the
    /// styles, the settings, the font table, the numbering, the comments,
    /// the headers, the footers, the relationships of the document and the
    /// images.
    public func write() -> DocxPackage {
        let context = DocxContext()
        context.fontResolver = fontResolver
        return write(context: context)
    }

    /// The package of the document, written with the given state.
    private func write(context: DocxContext) -> DocxPackage {
        let body = DocxBodyWriter(document: document, context: context).write()

        var parts: [DocxPart] = []
        // The numbering part exists only when a paragraph of the document
        // uses a list, so a document without a list carries no list part.
        let hasNumbering = context.numberingIDs.count > 0
        let hasComments = !context.memoTexts.isEmpty

        parts.append(DocxPart(name: DocxPartNames.document, data: Data(body.utf8)))

        if hasNumbering {
            parts.append(DocxPart(name: DocxPartNames.numbering, data: Data(DocxStyleParts.numbering(document: document, context: context).utf8)))
        }
        if hasComments {
            parts.append(DocxPart(name: DocxPartNames.comments, data: Data(DocxComments.comments(context.memoTexts).utf8)))
        }
        // The headers of the document, in order, and the headers the fixed
        // layout made, which carry no content of the document.
        let documentHeaders = document.sections.flatMap { $0.headers }
        var headerIndex = 0
        for name in context.headerParts {
            if let xml = context.layoutHeaders[name] {
                parts.append(DocxPart(name: name, data: Data(xml.utf8)))
                continue
            }
            guard headerIndex < documentHeaders.count else { continue }
            let header = documentHeaders[headerIndex]
            headerIndex += 1
            parts.append(DocxPart(name: name, data: Data(DocxHeaderFooter.header(header, document: document, context: context).utf8)))
        }
        let documentFooters = document.sections.flatMap { $0.footers }
        var footerIndex = 0
        for name in context.footerParts {
            if let xml = context.layoutFooters[name] {
                parts.append(DocxPart(name: name, data: Data(xml.utf8)))
                continue
            }
            guard footerIndex < documentFooters.count else { continue }
            let footer = documentFooters[footerIndex]
            footerIndex += 1
            parts.append(DocxPart(name: name, data: Data(DocxHeaderFooter.footer(footer, document: document, context: context).utf8)))
        }
        for image in context.imageParts {
            parts.append(DocxPart(name: image.name, data: image.data, isCompressed: false))
        }

        parts.append(DocxPart(name: DocxPartNames.styles, data: Data(DocxStyleParts.styles(document: document, context: context).utf8)))
        parts.append(DocxPart(name: DocxPartNames.settings, data: Data(DocxStyleParts.settings().utf8)))
        parts.append(DocxPart(name: DocxPartNames.fontTable, data: Data(DocxStyleParts.fontTable(document: document, context: context).utf8)))
        parts.append(DocxPart(name: DocxPartNames.coreProperties, data: Data(DocxParts.coreProperties(document.metadata).utf8)))
        parts.append(DocxPart(name: DocxPartNames.appProperties, data: Data(DocxParts.appProperties(document.metadata).utf8)))

        // The relationships of the document part come after the parts they
        // point at.
        // The numbering and the comments parts are known after the body is
        // written, so their relationships are registered then.
        if hasNumbering {
            context.addRelationship(type: DocxRelationshipTypes.numbering, target: "numbering.xml")
        }
        if hasComments {
            context.addRelationship(type: DocxRelationshipTypes.comments, target: "comments.xml")
        }
        parts.append(DocxPart(name: DocxPartNames.documentRels, data: Data(documentRelationships(context: context).utf8)))

        // The content types and the relationships of the root are the first
        // entries of the package.
        let names = parts.map { $0.name }
        var package = DocxPackage()
        package.parts.append(DocxPart(name: DocxPartNames.contentTypes, data: Data(DocxParts.contentTypes(parts: names).utf8)))
        package.parts.append(DocxPart(name: DocxPartNames.rootRels, data: Data(DocxParts.rootRelationships(parts: names).utf8)))
        package.parts.append(contentsOf: parts)
        package.losses = context.losses
        package.warnings = context.warnings
        return package
    }

    /// The name of a part, relative to the folder of the document.
    ///
    /// The relationships of the document part live in `word/_rels`, so a
    /// target of `word/header1.xml` is written as `header1.xml`.
    private func relativeName(of partName: String) -> String {
        guard partName.hasPrefix("word/") else { return partName }
        return String(partName.dropFirst("word/".count))
    }

    /// The relationships of the document part.
    private func documentRelationships(context: DocxContext) -> String {
        var relationships = XmlWriter()
        relationships.begin("Relationships", [("xmlns", DocxNamespaces.relationships)])
        // The context hands out every identifier, so the identifier of a
        // relationship is the same in the body and in this file.
        for relationship in context.relationships {
            relationships.element(
                "Relationship",
                "",
                [
                    ("Id", relationship.id),
                    ("Type", relationship.type),
                    ("Target", relationship.target),
                    ("TargetMode", relationship.isExternal ? "External" : "Internal"),
                ]
            )
        }
        relationships.end()
        return relationships.wrapRoot("Relationships", [])
    }
}
