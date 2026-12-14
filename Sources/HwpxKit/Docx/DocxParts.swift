// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The parts of the package that are not the document body. Section 7.
///
/// Every part is deterministic: the content types, the relationships and the
/// document properties hold no timestamp and no random identifier, so two
/// runs of the writer produce the same bytes.
public enum DocxParts {
    /// The content types of the package.
    ///
    /// - Parameter parts: the parts the package holds, so every one gets a
    ///   default or an override.
    public static func contentTypes(parts: [String]) -> String {
        var writer = XmlWriter()
        writer.begin("Types", [("xmlns", DocxNamespaces.contentTypes)])
        writer.element(
            "Default",
            "",
            [("Extension", "rels"), ("ContentType", "application/vnd.openxmlformats-package.relationships+xml")]
        )
        writer.element(
            "Default",
            "",
            [("Extension", "xml"), ("ContentType", "application/xml")]
        )
        writer.element(
            "Default",
            "",
            [("Extension", "png"), ("ContentType", "image/png")]
        )
        let overrides: [(String, String)] = [
            (DocxPartNames.document, "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"),
            (DocxPartNames.styles, "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"),
            (DocxPartNames.settings, "application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"),
            (DocxPartNames.fontTable, "application/vnd.openxmlformats-officedocument.wordprocessingml.fontTable+xml"),
            (DocxPartNames.numbering, "application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"),
            (DocxPartNames.comments, "application/vnd.openxmlformats-officedocument.wordprocessingml.comments+xml"),
            (DocxPartNames.coreProperties, "application/vnd.openxmlformats-package.core-properties+xml"),
            (DocxPartNames.appProperties, "application/vnd.openxmlformats-officedocument.extended-properties+xml"),
        ]
        for (name, type) in overrides where parts.contains(name) {
            writer.element("Override", "", [("PartName", "/" + name), ("ContentType", type)])
        }
        for name in parts where name.hasPrefix("word/header") {
            writer.element(
                "Override",
                "",
                [("PartName", "/" + name), ("ContentType", "application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml")]
            )
        }
        for name in parts where name.hasPrefix("word/footer") {
            writer.element(
                "Override",
                "",
                [("PartName", "/" + name), ("ContentType", "application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml")]
            )
        }
        writer.end()
        return writer.wrapRoot("Types", [])
    }

    /// The relationships of the package root.
    ///
    /// - Parameter parts: the parts the package holds, so every one gets a
    ///   relationship.
    public static func rootRelationships(parts: [String]) -> String {
        var writer = XmlWriter()
        writer.begin("Relationships", [("xmlns", DocxNamespaces.relationships)])
        writer.element(
            "Relationship",
            "",
            [("Id", "rId1"), ("Type", DocxRelationshipTypes.officeDocument), ("Target", "word/document.xml")]
        )
        var id = 2
        if parts.contains(DocxPartNames.coreProperties) {
            writer.element(
                "Relationship",
                "",
                [("Id", "rId\(id)"), ("Type", DocxRelationshipTypes.coreProperties), ("Target", "docProps/core.xml")]
            )
            id += 1
        }
        if parts.contains(DocxPartNames.appProperties) {
            writer.element(
                "Relationship",
                "",
                [("Id", "rId\(id)"), ("Type", DocxRelationshipTypes.extendedProperties), ("Target", "docProps/app.xml")]
            )
        }
        writer.end()
        return writer.wrapRoot("Relationships", [])
    }

    /// The document properties of the core part.
    ///
    /// The dates come from the source metadata, never from the clock, so two
    /// runs of the writer produce the same bytes.
    public static func coreProperties(_ metadata: DocumentMetadata) -> String {
        var writer = XmlWriter()
        writer.begin(
            "cp:coreProperties",
            [
                ("xmlns:cp", DocxNamespaces.coreProperties),
                ("xmlns:dc", DocxNamespaces.dc),
                ("xmlns:dcterms", DocxNamespaces.dcterms),
                ("xmlns:xsi", DocxNamespaces.xsi),
            ]
        )
        writer.element("dc:title", metadata.title)
        writer.element("dc:subject", metadata.subject)
        writer.element("dc:creator", metadata.author)
        writer.element("cp:keywords", metadata.keywords)
        writer.element("dc:description", metadata.summary)
        writer.element("cp:lastModifiedBy", metadata.author)
        writeDate(&writer, "dcterms:created", metadata.created)
        writeDate(&writer, "dcterms:modified", metadata.modified)
        writer.end()
        return writer.wrapRoot("cp:coreProperties", [])
    }

    /// The document properties of the extended part.
    public static func appProperties(_ metadata: DocumentMetadata) -> String {
        var writer = XmlWriter()
        writer.begin(
            "Properties",
            [
                ("xmlns", DocxNamespaces.extendedProperties),
                ("xmlns:vt", "http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes"),
            ]
        )
        writer.element("Application", "HWP2DOC")
        writer.element("Company", "")
        writer.element("Manager", "")
        writer.end()
        return writer.wrapRoot("Properties", [])
    }

    /// Writes a date property.
    ///
    /// The value is written as it comes from the source, so the part stays
    /// deterministic. A date the source does not give is left out, because
    /// the clock must never fill it in.
    private static func writeDate(_ writer: inout XmlWriter, _ name: String, _ value: String) {
        guard !value.isEmpty else { return }
        writer.begin(name, [("xsi:type", "dcterms:W3CDTF")])
        writer.writeText(value)
        writer.end()
    }
}
