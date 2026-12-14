// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The state the DOCX writer shares between its parts. Section 7.
///
/// The context holds the relationships of the package, the numbering of the
/// lists, the images and the counts of what was written. It is the only
/// place that hands out an identifier, so two runs of the writer hand out
/// the same identifiers and produce the same bytes.
public final class DocxContext {
    /// One relationship of the package.
    public struct Relationship: Equatable, Sendable {
        public var id: String
        public var type: String
        public var target: String
        public var isExternal: Bool

        public init(id: String, type: String, target: String, isExternal: Bool = false) {
            self.id = id
            self.type = type
            self.target = target
            self.isExternal = isExternal
        }
    }

    /// The relationships of the document part.
    public private(set) var relationships: [Relationship] = []
    /// The header parts, in the order they were written.
    public private(set) var headerParts: [String] = []
    /// The footer parts, in the order they were written.
    public private(set) var footerParts: [String] = []
    /// The image parts, in the order they were written.
    public private(set) var imageParts: [(name: String, data: Data)] = []
    /// The comment parts, in the order they were written.
    public var memoTexts: [Memo] = []
    /// The losses of the conversion.
    public var losses: [String] = []
    /// The warnings of the conversion.
    ///
    /// A warning is not a loss: the conversion kept the content but had to
    /// make a choice the source did not make. The scripts of a run whose
    /// letter spacing or character width differ are the case: the value of
    /// the hangul script is written and the difference is recorded here.
    public var warnings: [String] = []
    /// The resolver of the fonts, when the writer substitutes them.
    ///
    /// Section 10: the writer takes the resolver from the caller and never
    /// asks the Mac which fonts are installed. When there is no resolver the
    /// names of the document are written untouched.
    public var fontResolver: FontResolver?
    /// The fixed layout of the body, from the layout the document carries.
    let layout = DocxLayout()
    /// How the runs of the paragraph being written are laid out, while one
    /// is written.
    var layoutRun: DocxRunLayout?
    /// Whether the run being written is spaces between Korean words, which
    /// LibreOffice draws wider than spaces between Latin words.
    var spacesAmongHangul = false
    /// The header parts the writer makes for the layout, by part name.
    public private(set) var layoutHeaders: [String: String] = [:]
    /// The footers the fixed layout made, by part name.
    public private(set) var layoutFooters: [String: String] = [:]

    /// The number of paragraphs written.
    public var paragraphs = 0
    /// The number of tables written.
    public var tables = 0
    /// The number of cells written.
    public var cells = 0
    /// The number of merged cells written.
    public var mergedCells = 0
    /// The number of pictures written.
    public var pictures = 0
    /// The number of memos written.
    public var memos = 0
    /// The number of runs written.
    public var runs = 0
    /// The number of characters written.
    public var characters = 0
    /// The number of highlighted runs written.
    public var highlights = 0

    private var relationshipCounter = 0
    private var headerNumbers: [String: Int] = [:]
    private var footerNumbers: [String: Int] = [:]
    /// The numbers of the lists, by the identifier of the bullet.
    public private(set) var numberingIDs: [Int: Int] = [:]
    /// The identifiers of the relationships of the header parts.
    private var headerRelationshipIDs: [Int: String] = [:]
    /// The identifiers of the relationships of the footer parts.
    private var footerRelationshipIDs: [Int: String] = [:]

    public init() {
        // The parts of the package that are always there get their
        // relationship first, so the identifiers of the body and of the
        // relationship file are the same.
        addRelationship(type: DocxRelationshipTypes.styles, target: "styles.xml")
        addRelationship(type: DocxRelationshipTypes.settings, target: "settings.xml")
        addRelationship(type: DocxRelationshipTypes.fontTable, target: "fontTable.xml")
    }

    /// Adds a relationship and returns its identifier.
    @discardableResult
    public func addRelationship(type: String, target: String, isExternal: Bool = false) -> String {
        relationshipCounter += 1
        let id = "rId\(relationshipCounter)"
        relationships.append(Relationship(id: id, type: type, target: target, isExternal: isExternal))
        return id
    }

    /// The name to write for a font of the document.
    ///
    /// Section 10: with a resolver the name of the document is resolved to a
    /// face that exists, and every substitution adds one warning per distinct
    /// font name. Without a resolver the name of the document is written
    /// untouched, which is what the `original` mode of the tool does.
    ///
    /// - Parameters:
    ///   - name: the font name of the document.
    ///   - weight: the weight the document asks for.
    ///   - familyType: the `familyType` of the font's `hh:typeInfo`.
    /// - Returns: the name to write, or nil when no face places the name.
    public func fontName(
        _ name: String,
        weight: FontMap.Weight,
        familyType: String? = nil
    ) -> String? {
        guard var resolver = fontResolver else { return name }
        let wasKnown = resolver.substitutedNames.contains(name)
        switch resolver.resolve(name: name, weight: weight, familyType: familyType) {
        case .success(let resolution):
            fontResolver = resolver
            if !resolution.isExact, !wasKnown {
                // One warning per distinct font name.
                if resolution.resolvedWeight != weight {
                    warnings.append(
                        "font \(resolution.requestedName) has no \(weight.rawValue) face, the regular face \(resolution.resolvedName) is written"
                    )
                } else {
                    warnings.append(
                        "font \(resolution.requestedName) is not installed, \(resolution.resolvedName) is written"
                    )
                }
            }
            return resolution.resolvedName
        case .failure(let failure):
            fontResolver = resolver
            if !wasKnown {
                warnings.append(
                    "font \(failure.requestedName) is not installed and no family has it"
                )
            }
            return nil
        }
    }

    /// The identifier of the relationship that points at a part.
    public func relationshipID(for partName: String) -> String {
        relationships.first { $0.target == partName }?.id ?? ""
    }

    /// The number of a header part, counted from one.
    ///
    /// The key names the header, so the same header keeps the same number
    /// and the package is the same in two runs. The relationship of the
    /// part is registered here, so the identifier of the relationship is
    /// known before the body of the document is written.
    public func headerNumber(for key: String) -> Int {
        if let number = headerNumbers[key] { return number }
        let name = DocxPartNames.header(headerParts.count + 1)
        headerParts.append(name)
        let number = headerParts.count
        headerNumbers[key] = number
        headerRelationshipIDs[number] = addRelationship(
            type: DocxRelationshipTypes.header,
            target: relativeName(of: name)
        )
        return number
    }

    /// The number of a footer part, counted from one.
    public func footerNumber(for key: String) -> Int {
        if let number = footerNumbers[key] { return number }
        let name = DocxPartNames.footer(footerParts.count + 1)
        footerParts.append(name)
        let number = footerParts.count
        footerNumbers[key] = number
        footerRelationshipIDs[number] = addRelationship(
            type: DocxRelationshipTypes.footer,
            target: relativeName(of: name)
        )
        return number
    }

    /// The identifier of the relationship of a header part.
    /// A header part the writer makes itself, with its XML, and the
    /// identifier of its relationship.
    public func layoutHeader(key: String, xml: String) -> String {
        let number = headerNumber(for: key)
        layoutHeaders[headerParts[number - 1]] = xml
        return headerRelationshipID(for: number)
    }

    /// A footer the fixed layout makes, and the identifier of its
    /// relationship.
    public func layoutFooter(key: String, xml: String) -> String {
        let number = footerNumber(for: key)
        layoutFooters[footerParts[number - 1]] = xml
        return footerRelationshipID(for: number)
    }

    public func headerRelationshipID(for number: Int) -> String {
        headerRelationshipIDs[number] ?? ""
    }

    /// The identifier of the relationship of a footer part.
    public func footerRelationshipID(for number: Int) -> String {
        footerRelationshipIDs[number] ?? ""
    }

    /// The name of a part, relative to the folder of the document.
    ///
    /// The relationships of the document part live in `word/_rels`, so the
    /// target of a part of the `word` folder is the name of the part and
    /// not its path.
    public func relativeName(of partName: String) -> String {
        guard partName.hasPrefix("word/") else { return partName }
        return String(partName.dropFirst("word/".count))
    }

    /// The number of a list, counted from one.
    public func numberingID(for bulletID: Int) -> Int {
        if let number = numberingIDs[bulletID] { return number }
        numberingIDs[bulletID] = numberingIDs.count + 1
        return numberingIDs[bulletID]!
    }

    /// Adds an image and returns the name of its part.
    ///
    /// The relationship of the image is registered here, so the identifier
    /// of the relationship is known before the body is written.
    @discardableResult
    public func addImage(data: Data, extension pathExtension: String) -> (name: String, relationshipID: String) {
        let number = imageParts.count + 1
        let name = "word/media/image\(number).\(pathExtension)"
        imageParts.append((name, data))
        let relationshipID = addRelationship(
            type: DocxRelationshipTypes.image,
            target: relativeName(of: name)
        )
        return (name, relationshipID)
    }

    /// The counts of what the writer wrote.
    public var counts: ConversionReport.Counts {
        ConversionReport.Counts(
            paragraphs: paragraphs,
            runs: runs,
            characters: characters,
            tables: tables,
            cells: cells,
            mergedCells: mergedCells,
            pictures: pictures,
            memos: memos,
            highlights: highlights
        )
    }
}

extension Document {
    /// The paragraph properties the defaults of the document come from.
    var firstParaProps: ParaProps? {
        paraProps.values.min(by: { $0.id < $1.id })
    }

    /// The paragraph properties the writer uses for a paragraph: the
    /// properties of the header, with the breaks the paragraph itself asks
    /// for. A real file puts a forced page break on the paragraph and not on
    /// the properties it shares with other paragraphs.
    func writtenParaProps(of paragraph: Paragraph) -> ParaProps? {
        let own = paragraph.properties.paraProps
        var props = paraProps[own.id]
        if own.pageBreakBefore || own.columnBreakBefore {
            var merged = props ?? own
            if own.pageBreakBefore { merged.pageBreakBefore = true }
            if own.columnBreakBefore { merged.columnBreakBefore = true }
            props = merged
        }
        return props
    }
}
