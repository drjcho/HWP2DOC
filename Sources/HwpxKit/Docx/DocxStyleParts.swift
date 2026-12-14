// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The styles, settings, font table and numbering of the package. Section 7.
public enum DocxStyleParts {
    /// The styles part.
    ///
    /// The styles of the document are written as named styles, so a
    /// paragraph that names a style keeps the name.
    ///
    /// The context collects the warnings of the run properties, so a
    /// character width or a letter spacing that the scripts disagree on
    /// leaves a warning behind.
    public static func styles(document: Document, context: DocxContext) -> String {
        var writer = XmlWriter()
        writer.begin("w:styles", [("xmlns:w", DocxNamespaces.word)])
        writeDefaults(&writer, document, context: context)
        for style in document.styles.values.sorted(by: { $0.id < $1.id }) {
            writeStyle(&writer, style, document, context: context)
        }
        writer.end()
        return writer.wrapRoot("w:styles", [])
    }

    /// The identifier of a style in the package.
    ///
    /// The identifier is the letter `s` and the identifier of the format,
    /// so the identifier of a style of the format never collides with the
    /// identifier of a style of Word.
    public static func styleIdentifier(of style: Style) -> String {
        "s\(style.id)"
    }

    /// The document defaults: the paragraph and character properties the
    /// document sets for everything.
    private static func writeDefaults(_ writer: inout XmlWriter, _ document: Document, context: DocxContext) {
        var defaults = DocxProperties(name: "w:docDefaults", order: DocxSchema.documentDefaults)
        var runDefault = DocxProperties(name: "w:rPrDefault", order: ["w:rPr"])
        var run = DocxProperties(name: "w:rPr", order: DocxSchema.runProperties)
        if let base = document.charProps.values.min(by: { $0.id < $1.id }) {
            if let warning = DocxRunWriter.addRunProperties(&run, base, document, context) {
                context.warnings.append(warning)
            }
        }
        // Section 7: the document defaults set the East Asian language to
        // Korean. Word then treats the Hangul text of the document as
        // Korean and not as Chinese.
        run.add("w:lang", "<w:lang w:eastAsia=\"ko-KR\"/>")
        if !run.isEmpty {
            runDefault.add("w:rPr", run.xml)
        }
        if !runDefault.isEmpty {
            defaults.add("w:rPrDefault", runDefault.xml)
        }
        var paragraphDefault = DocxProperties(name: "w:pPrDefault", order: ["w:pPr"])
        var paragraph = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
        let base = document.paraProps.values.min(by: { $0.id < $1.id })
        if var base {
            // A paragraph writes these only when it sets them, so the
            // defaults must not set them for every paragraph.
            base.keepWithNext = false
            base.keepLines = false
            base.pageBreakBefore = false
            base.columnBreakBefore = false
            DocxRunWriter.addParagraphProperties(&paragraph, base, document)
        }
        // Section 7: the automatic spacing between Korean and Latin text,
        // and between Korean text and digits, is a paragraph property. HWP
        // adds the space only where the paragraph asks for it; each
        // paragraph that differs from the first says so itself.
        paragraph.replace("w:autoSpaceDE", "<w:autoSpaceDE w:val=\"\((base?.autoSpaceLatin ?? false) ? 1 : 0)\"/>")
        paragraph.replace("w:autoSpaceDN", "<w:autoSpaceDN w:val=\"\((base?.autoSpaceDigits ?? false) ? 1 : 0)\"/>")
        if !paragraph.isEmpty {
            paragraphDefault.add("w:pPr", paragraph.xml)
        }
        if !paragraphDefault.isEmpty {
            defaults.add("w:pPrDefault", paragraphDefault.xml)
        }
        if !defaults.isEmpty {
            writer.writeRaw(defaults.xml)
        }
    }

    /// One style of the document.
    ///
    /// The identifier of the style is the letter `s` and the identifier of
    /// the format, so the two never collide, and the body style of the
    /// format becomes the default paragraph style of Word.
    private static func writeStyle(_ writer: inout XmlWriter, _ style: Style, _ document: Document, context: DocxContext) {
        var element = DocxProperties(name: "w:style", order: DocxSchema.style)
        // The kind, the identifier and the default flag are attributes of
        // `w:style` in the schema. As children Word reads no identifier, so
        // no `w:pStyle` reference resolves.
        let kind = style.kind == "CHARACTER" ? "character" : "paragraph"
        element.attribute("w:type", kind)
        element.attribute("w:styleId", styleIdentifier(of: style))
        if style.kind == "PARAGRAPH", style.id == 0 {
            // The body style of the format is the default paragraph style
            // of Word.
            element.attribute("w:default", "1")
        }
        element.add("w:name", "<w:name w:val=\"\(XmlWriter.escapeAttribute(style.name))\"/>")
        if let basedOn = style.basedOn, let parent = document.styles[basedOn], parent.id != style.id {
            element.add("w:basedOn", "<w:basedOn w:val=\"\(styleIdentifier(of: parent))\"/>")
        }
        if let linked = style.linkedWith, let other = document.styles[linked], other.id != style.id {
            element.add("w:link", "<w:link w:val=\"\(styleIdentifier(of: other))\"/>")
        }
        if let charPropsID = style.charPropsID, let props = document.charProps[charPropsID] {
            var run = DocxProperties(name: "w:rPr", order: DocxSchema.runProperties)
            if let warning = DocxRunWriter.addRunProperties(&run, props, document, context) {
                context.warnings.append(warning)
            }
            if !run.isEmpty {
                element.add("w:rPr", run.xml)
            }
        }
        if let paraPropsID = style.paraPropsID, let props = document.paraProps[paraPropsID] {
            var paragraph = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
            DocxRunWriter.addParagraphProperties(&paragraph, props, document)
            if !paragraph.isEmpty {
                element.add("w:pPr", paragraph.xml)
            }
        }
        writer.writeRaw(element.xml)
    }

    /// The settings part.
    ///
    /// The settings hold no timestamp and no random identifier, so two runs
    /// of the writer produce the same bytes.
    public static func settings() -> String {
        var writer = XmlWriter()
        writer.begin("w:settings", [("xmlns:w", DocxNamespaces.word)])
        writer.element("w:defaultTabStop", "", [("w:val", "720")])
        writer.element("w:characterSpacingControl", "", [("w:val", "compressPunctuation")])
        var compatibility = DocxProperties(name: "w:compat", order: DocxSchema.compatibility)
        compatibility.add("w:compatSetting", "<w:compatSetting w:name=\"compatibilityMode\" w:uri=\"http://schemas.microsoft.com/office/word\" w:val=\"15\"/>")
        writer.writeRaw(compatibility.xml)
        writer.end()
        return writer.wrapRoot("w:settings", [])
    }

    /// The font table part.
    ///
    /// The fonts are the ones the document names, in a stable order, so the
    /// part is the same in two runs. With a resolver the names of the table
    /// are the names that were written, so the table and the runs agree.
    public static func fontTable(document: Document, context: DocxContext) -> String {
        var writer = XmlWriter()
        writer.begin("w:fonts", [("xmlns:w", DocxNamespaces.word)])
        var names = Set<String>()
        // The name the document uses for the East Asian script, so the
        // face of the Hangul text keeps it as the alternative name.
        var eastAsiaName: String?
        for faces in document.fonts.values {
            for face in faces.values {
                names.insert(face.name)
            }
        }
        for props in document.charProps.values {
            for (script, identifier) in props.fonts {
                guard let name = document.fontName(forScript: script, identifier: identifier) else { continue }
                names.insert(name)
                if eastAsiaName == nil, script == .hangul {
                    eastAsiaName = name
                }
            }
        }
        for bullet in document.bullets.values where !bullet.fontName.isEmpty {
            // The bullet names a font by its identifier, as the character
            // properties do.
            let identifier = bullet.fontName
            let name = document.fonts.values.lazy.compactMap { $0[Int(identifier) ?? -1]?.name }.first
            names.insert(name ?? identifier)
        }
        var written = Set<String>()
        // Section 10: the table lists the face that was written, with the
        // name the document asked for as `w:altName`. A reader that has the
        // original face then shows the document as it was.
        //
        // Several names of the document can reach one face, and the schema
        // of `w:font` holds one `w:altName`. The name the map itself
        // placed in the family of the face is the one that belongs there,
        // because it is the name the map names the face after. The name of
        // the East Asian script comes next, because that is the face the
        // Hangul text of the document uses. The first name in the order of
        // the table is the one when neither of the two applies, so the
        // part is the same in two runs.
        var originals: [String: String] = [:]
        for name in names.sorted() {
            // The name of the document is written untouched when there is no
            // resolver, and replaced by the face that was chosen when there
            // is one.
            let resolved = context.fontName(name, weight: .regular)
            let face = resolved ?? name
            written.insert(face)
            if face != name {
                let current = originals[face]
                if current == nil || isMappedName(name, for: face) {
                    originals[face] = name
                }
            }
        }
        // The substitutions the runs made are in the resolver, and they
        // carry the original name too.
        for substitution in context.fontResolver?.substitutions ?? [] {
            if substitution.resolvedName != substitution.requestedName {
                let current = originals[substitution.resolvedName]
                if current == nil || isMappedName(substitution.requestedName, for: substitution.resolvedName) {
                    originals[substitution.resolvedName] = substitution.requestedName
                }
            }
        }
        // The face of the Hangul text keeps the name the document uses for
        // the East Asian script.
        if let eastAsiaName,
           let face = context.fontName(eastAsiaName, weight: .regular),
           face != eastAsiaName {
            originals[face] = eastAsiaName
        }
        for name in written.sorted() {
            if let original = originals[name] {
                writer.begin("w:font", [("w:name", name)])
                writer.element("w:altName", "", [("w:val", original)])
                writer.end()
            } else {
                writer.element("w:font", "", [("w:name", name)])
            }
        }
        writer.end()
        return writer.wrapRoot("w:fonts", [])
    }

    /// Whether the font map names the face after the name of the document.
    ///
    /// The map lists the names of a family in the order they are preferred.
    /// The name of the document belongs to the family of the face when the
    /// map lists it there, and that name is the one the map names the face
    /// after.
    private static func isMappedName(_ name: String, for face: String) -> Bool {
        guard let map = try? FontMapReader.bundled() else { return false }
        for family in map.families.values where family.contains(face) {
            if family.contains(name) { return true }
        }
        return false
    }

    /// The numbering part.
    ///
    /// The bullets of the document become the list levels, and the private
    /// use code points become the plain bullet characters Word reads. The
    /// numbering definitions of the document become the numbered lists.
    public static func numbering(document: Document, context: DocxContext) -> String {
        var writer = XmlWriter()
        writer.begin("w:numbering", [("xmlns:w", DocxNamespaces.word)])
        // Only the bullets a paragraph of the document uses are written, so
        // the numbering part holds no list the document never shows.
        let bullets = document.bullets.values
            .filter { context.numberingIDs[$0.id] != nil }
            .sorted(by: { $0.id < $1.id })
        for definition in document.numberings.values.sorted(by: { $0.id < $1.id }) {
            writeNumberingDefinition(&writer, definition, document: document)
        }
        for bullet in bullets {
            writeAbstractNumber(&writer, bullet, document)
        }
        for bullet in bullets {
            let number = context.numberingID(for: bullet.id)
            writer.begin("w:num", [("w:numId", String(number))])
            writer.element("w:abstractNumId", "", [("w:val", String(bullet.id))])
            writer.end()
        }
        // The numbering definitions of the document get a number of their
        // own, after the bullets.
        for definition in document.numberings.values.sorted(by: { $0.id < $1.id }) {
            let number = context.numberingID(for: definition.id)
            writer.begin("w:num", [("w:numId", String(number))])
            writer.element("w:abstractNumId", "", [("w:val", String(definition.id))])
            writer.end()
        }
        writer.end()
        return writer.wrapRoot("w:numbering", [])
    }

    /// One numbering definition of the document.
    ///
    /// A numbered list of the format becomes an abstract numbering with a
    /// level for every level of the definition.
    private static func writeNumberingDefinition(
        _ writer: inout XmlWriter,
        _ definition: Numbering,
        document: Document
    ) {
        writer.begin("w:abstractNum", [("w:abstractNumId", String(definition.id))])
        writer.element("w:multiLevelType", "", [("w:val", "hybridMultilevel")])
        for (index, level) in definition.levels.enumerated() {
            var element = DocxProperties(name: "w:lvl", order: DocxSchema.listLevel)
            element.attribute("w:ilvl", String(index))
            element.add("w:start", "<w:start w:val=\"1\"/>")
            element.add("w:numFmt", "<w:numFmt w:val=\"decimal\"/>")
            element.add("w:lvlText", "<w:lvlText w:val=\"\(XmlWriter.escapeAttribute(level.text))\"/>")
            element.add("w:lvlJc", "<w:lvlJc w:val=\"left\"/>")
            var paragraph = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
            // The indent of Word is a pair of attributes, not of children.
            var indent = DocxProperties(name: "w:ind", order: [])
            indent.attribute("w:left", String(max(0, DocxUnits.twips(fromHwp: level.indent))))
            indent.attribute("w:hanging", String(max(0, DocxUnits.twips(fromHwp: level.margin))))
            if !indent.isEmpty {
                paragraph.add("w:ind", indent.xml)
            }
            if !paragraph.isEmpty {
                element.add("w:pPr", paragraph.xml)
            }
            writer.writeRaw(element.xml)
            _ = index
        }
        writer.end()
    }

    /// One abstract numbering definition.
    private static func writeAbstractNumber(
        _ writer: inout XmlWriter,
        _ bullet: BulletDefinition,
        _ document: Document
    ) {
        writer.begin("w:abstractNum", [("w:abstractNumId", String(bullet.id))])
        writer.element("w:multiLevelType", "", [("w:val", "singleLevel")])
        var level = DocxProperties(name: "w:lvl", order: DocxSchema.listLevel)
        level.attribute("w:ilvl", "0")
        level.add("w:start", "<w:start w:val=\"1\"/>")
        level.add("w:numFmt", "<w:numFmt w:val=\"bullet\"/>")
        level.add("w:lvlText", "<w:lvlText w:val=\"\(XmlWriter.escapeAttribute(DocxBullets.text(of: bullet)))\"/>")
        level.add("w:lvlJc", "<w:lvlJc w:val=\"left\"/>")
        // A space after the bullet, as HWP draws it, and not a tab to the
        // next stop. A bullet that indents the lines after the first is
        // followed by a tab to the hanging indent, where those lines start.
        level.add("w:suff", "<w:suff w:val=\"\(bullet.autoIndent ? "tab" : "space")\"/>")
        var paragraph = DocxProperties(name: "w:pPr", order: DocxSchema.paragraphProperties)
        var indent = DocxProperties(name: "w:ind", order: [])
        indent.attribute("w:left", "0")
        indent.attribute("w:firstLine", "0")
        if !indent.isEmpty {
            paragraph.add("w:ind", indent.xml)
        }
        if !paragraph.isEmpty {
            level.add("w:pPr", paragraph.xml)
        }
        writer.writeRaw(level.xml)
        writer.end()
    }
}

/// The bullets of the document. Section 7.
///
/// A bullet the format stores as a private use code point becomes the plain
/// bullet character Word reads, because Word has no glyph for the private
/// use area.
public enum DocxBullets {
    /// The code point of the square bullet of the private use area.
    public static let squareCodePoint = 0xF0A7
    /// The code point of the round bullet of the private use area.
    public static let roundCodePoint = 0xF09F
    /// The plain square bullet.
    public static let squareCharacter = "\u{25AA}"
    /// The plain round bullet.
    public static let roundCharacter = "\u{2022}"

    /// The text of a bullet, with the private use code points mapped.
    ///
    /// - Parameter bullet: the bullet of the document.
    /// - Returns: the text Word reads.
    public static func text(of bullet: BulletDefinition) -> String {
        if let codePoint = bullet.codePoint {
            let mapped = character(for: codePoint)
            if !mapped.isEmpty { return mapped }
        }
        return bullet.text
    }

    /// The plain character for a private use code point.
    ///
    /// - Parameter codePoint: the code point of the bullet.
    /// - Returns: the character Word reads. A code point that is not one of
    ///   the two the format uses has no plain character, so the caller keeps
    ///   the text of the bullet.
    public static func character(for codePoint: Int) -> String {
        switch codePoint {
        case squareCodePoint: return squareCharacter
        case roundCodePoint: return roundCharacter
        default: return ""
        }
    }
}
