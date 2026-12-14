// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The result of the validity check of a DOCX package. Section 7.
///
/// The check reopens the package with the project's own ZIP reader and XML
/// parser, checks that every part is well formed, that every relationship
/// target exists and recounts the paragraphs, tables, cells, merges, pictures
/// and comments of the document.
public struct DocxValidity: Equatable, Sendable {
    /// A problem the check found.
    public struct Problem: Equatable, Sendable {
        public var code: String
        public var detail: String
        public var part: String?

        public init(code: String, detail: String, part: String? = nil) {
            self.code = code
            self.detail = detail
            self.part = part
        }
    }

    /// The counts the check found in the package.
    public struct Recount: Equatable, Sendable {
        /// The number of paragraphs.
        public var paragraphs: Int
        /// The number of tables.
        public var tables: Int
        /// The number of cells.
        public var cells: Int
        /// The number of merged cells.
        public var mergedCells: Int
        /// The number of pictures.
        public var pictures: Int
        /// The number of comments.
        public var comments: Int
        /// The number of rows.
        public var rows: Int
        /// The number of characters of text.
        public var characters: Int
        /// The number of sections.
        ///
        /// A section is a `w:sectPr`: one in the last paragraph of every
        /// section but the last, and one in the body for the last one. A
        /// section that is not in the document is a page break that should
        /// not be there.
        public var sections: Int

        public init(
            paragraphs: Int = 0,
            tables: Int = 0,
            cells: Int = 0,
            mergedCells: Int = 0,
            pictures: Int = 0,
            comments: Int = 0,
            rows: Int = 0,
            characters: Int = 0,
            sections: Int = 0
        ) {
            self.paragraphs = paragraphs
            self.tables = tables
            self.cells = cells
            self.mergedCells = mergedCells
            self.pictures = pictures
            self.comments = comments
            self.rows = rows
            self.characters = characters
            self.sections = sections
        }
    }

    /// The problems the check found.
    public var problems: [Problem]
    /// The counts the check found.
    public var recount: Recount
    /// The names of the parts the package holds.
    public var partNames: [String]

    public init(problems: [Problem], recount: Recount, partNames: [String]) {
        self.problems = problems
        self.recount = recount
        self.partNames = partNames
    }

    /// Whether the package is valid.
    public var isValid: Bool { problems.isEmpty }
}

/// The validity check of the DOCX writer. Section 7.
///
/// The check opens the package with the project's own ZIP reader, parses
/// every XML part with the project's own XML parser, looks at every
/// relationship and its target, and recounts the content of the document.
public enum DocxValidator {
    /// The validity of a package.
    ///
    /// - Parameter data: the bytes of the DOCX file.
    public static func validate(_ data: Data) throws -> DocxValidity {
        var problems: [DocxValidity.Problem] = []
        let reader = try ZipReader(data: data)
        let names = reader.entryNames
        var parts: [String: Data] = [:]
        for name in names {
            parts[name] = try reader.data(forEntry: name)
        }

        // Every XML part must be well formed.
        var parsed: [String: [XMLElement]] = [:]
        for name in names.sorted() where name.hasSuffix(".xml") || name.hasSuffix(".rels") {
            guard let part = parts[name] else { continue }
            let parser = FoundationXMLParser()
            var elements: [XMLElement] = []
            do {
                try parser.parse(part, maximumDepth: 256) { event in
                    if case .start(let element) = event {
                        elements.append(element)
                    }
                }
                parsed[name] = elements
            } catch {
                problems.append(
                    DocxValidity.Problem(code: "xml.notWellFormed", detail: "\(error)", part: name)
                )
            }
        }

        // Every element of the wordprocessingml namespace must carry a
        // name the writer can write. A name whose prefix was written twice
        // opens the file with a repair prompt, and the XML is well formed
        // all the same, so the parser does not catch it.
        for (name, elements) in parsed.sorted(by: { $0.key < $1.key }) where name.hasSuffix(".xml") {
            for element in elements where DocxSchema.isMalformedName(element.name) {
                problems.append(
                    DocxValidity.Problem(
                        code: "xml.malformedElementName",
                        detail: "\(name) holds \(element.name), whose prefix is written twice",
                        part: name
                    )
                )
            }
        }

        // Every relationship target must exist in the package.
        for (name, elements) in parsed.sorted(by: { $0.key < $1.key }) where name.hasSuffix(".rels") {
            let base = relationshipBase(of: name)
            for element in elements where element.name == "Relationship" {
                let target = element.attribute("Target", default: "")
                if element.attribute("TargetMode", default: "") == "External" { continue }
                let resolved = resolve(target: target, base: base)
                if parts[resolved] == nil {
                    problems.append(
                        DocxValidity.Problem(
                            code: "relationship.targetMissing",
                            detail: "\(name) points at \(target), which is not in the package",
                            part: name
                        )
                    )
                }
            }
        }

        // Every row of a table must account for every column of the grid,
        // and every cell must hold at least one paragraph. Word rejects a
        // file that breaks either rule.
        if let documentData = parts[DocxPartNames.document] {
            checkTables(documentData, problems: &problems)
        }

        // No element whose schema holds no text may carry text. A stray
        // bracket after the start tag of the root is text, and the file
        // opens with a repair prompt.
        for (name, part) in parts.sorted(by: { $0.key < $1.key })
        where name.hasSuffix(".xml") || name.hasSuffix(".rels") {
            checkTextInContainers(part, name: name, problems: &problems)
        }

        // The children of a property container must be the ones of the
        // schema, and they must come in the order of the schema. A child
        // the schema does not know, or a child that comes too early, is a
        // file Word refuses.
        for (name, part) in parts.sorted(by: { $0.key < $1.key })
        where name.hasSuffix(".xml") || name.hasSuffix(".rels") {
            checkPropertyChildren(part, name: name, problems: &problems)
        }

        // Every element must be closed. A writer that opens an element and
        // forgets to close it makes a part that no reader can read.
        for (name, part) in parts.sorted(by: { $0.key < $1.key }) where name.hasSuffix(".xml") {
            checkBalance(part, name: name, problems: &problems)
        }

        // Every identifier of a relationship must be unique, and every
        // reference in the document must name a relationship that exists.
        for (name, elements) in parsed.sorted(by: { $0.key < $1.key }) where name.hasSuffix(".rels") {
            var identifiers = Set<String>()
            for element in elements where element.name == "Relationship" {
                let identifier = element.attribute("Id", default: "")
                if identifiers.contains(identifier) {
                    problems.append(
                        DocxValidity.Problem(
                            code: "relationship.identifierRepeated",
                            detail: "\(name) uses the identifier \(identifier) twice",
                            part: name
                        )
                    )
                }
                identifiers.insert(identifier)
            }
        }
        if let documentData = parts[DocxPartNames.document],
           let rels = parts[DocxPartNames.documentRels] {
            checkReferences(documentData, rels: rels, problems: &problems)
        }

        // The document part must exist.
        if parts[DocxPartNames.document] == nil {
            problems.append(
                DocxValidity.Problem(code: "part.documentMissing", detail: "the package has no document part")
            )
        }

        // The content types part must name every part of the package.
        for (name, elements) in parsed.sorted(by: { $0.key < $1.key }) where name == DocxPartNames.contentTypes {
            var declared = Set<String>()
            for element in elements where element.name == "Override" {
                let partName = element.attribute("PartName", default: "")
                declared.insert(String(partName.dropFirst()))
            }
            for part in parts.keys where part != DocxPartNames.contentTypes && !part.hasSuffix(".rels") {
                let isDefault = part.hasSuffix(".png") || part.hasSuffix(".jpg")
                if !declared.contains(part) && !isDefault {
                    problems.append(
                        DocxValidity.Problem(
                            code: "contentType.missing",
                            detail: "\(part) has no content type",
                            part: part
                        )
                    )
                }
            }
        }

        let recount = count(parts: parts, parsed: parsed)
        return DocxValidity(problems: problems, recount: recount, partNames: names)
    }

    /// The references of the document part, checked against the
    /// relationships of the part.
    ///
    /// A reference that names a relationship the part does not have points
    /// at nothing, and Word drops the thing it names.
    private static func checkReferences(
        _ document: Data,
        rels: Data,
        problems: inout [DocxValidity.Problem]
    ) {
        let parser = FoundationXMLParser()
        var identifiers = Set<String>()
        try? parser.parse(rels, maximumDepth: 256) { event in
            if case .start(let element) = event, element.name == "Relationship" {
                identifiers.insert(element.attribute("Id", default: ""))
            }
        }
        let documentParser = FoundationXMLParser()
        var referenced: [String] = []
        try? documentParser.parse(document, maximumDepth: 512) { event in
            if case .start(let element) = event {
                if let identifier = element.attribute("r:id") {
                    referenced.append(identifier)
                }
                if let identifier = element.attribute("r:embed") {
                    referenced.append(identifier)
                }
            }
        }
        for identifier in referenced where !identifiers.contains(identifier) {
            problems.append(
                DocxValidity.Problem(
                    code: "relationship.referenceUnknown",
                    detail: "the document names the relationship \(identifier), which the part does not have"
                )
            )
        }
    }

    /// The elements of a part, checked for balance.
    ///
    /// A part whose elements are not closed in the right order is not well
    /// formed, and a word processor asks about it.
    private static func checkBalance(_ data: Data, name: String, problems: inout [DocxValidity.Problem]) {
        let parser = FoundationXMLParser()
        var depth = 0
        var deepest = 0
        do {
            try parser.parse(data, maximumDepth: 512) { event in
                switch event {
                case .start:
                    depth += 1
                    deepest = max(deepest, depth)
                case .end:
                    depth -= 1
                case .text:
                    break
                }
            }
        } catch {
            problems.append(
                DocxValidity.Problem(code: "xml.notWellFormed", detail: "\(error)", part: name)
            )
            return
        }
        if depth != 0 {
            problems.append(
                DocxValidity.Problem(
                    code: "xml.elementNotClosed",
                    detail: "\(depth) elements of the part are not closed",
                    part: name
                )
            )
        }
        _ = deepest
    }

    /// The tables of a part, checked against the rules Word enforces.
    ///
    /// Every row of a table must account for every column of the grid, and
    /// every cell must hold at least one paragraph. Word rejects a file that
    /// breaks either rule, and a repair prompt is the sign of it.
    ///
    /// - Parameters:
    ///   - data: the bytes of the part.
    ///   - problems: the problems found, which the caller reports.
    private static func checkTables(_ data: Data, problems: inout [DocxValidity.Problem]) {
        var found: [DocxValidity.Problem] = []
        let parser = FoundationXMLParser()
        var gridColumns = 0
        var rowColumns = 0
        var inRow = false
        var inCell = false
        var cellHasParagraph = false
        var cellSpan = 1
        try? parser.parse(data, maximumDepth: 512) { event in
            switch event {
            case .start(let element):
                switch element.name {
                case "w:tbl":
                    gridColumns = 0
                case "w:gridCol":
                    gridColumns += 1
                case "w:tr":
                    inRow = true
                    rowColumns = 0
                case "w:tc":
                    inCell = true
                    cellHasParagraph = false
                    cellSpan = 1
                case "w:gridSpan":
                    // A cell that merges over columns covers one column for
                    // each column it spans.
                    cellSpan = element.intAttribute("w:val", default: 1)
                case "w:p":
                    if inCell { cellHasParagraph = true }
                default:
                    break
                }
            case .end(let element):
                switch element.name {
                case "w:tr":
                    if gridColumns > 0, rowColumns != gridColumns {
                        found.append(
                            DocxValidity.Problem(
                                code: "table.rowDoesNotReachTheGrid",
                                detail: "a row of the table reaches \(rowColumns) columns of a grid of \(gridColumns)"
                            )
                        )
                    }
                    inRow = false
                case "w:tc":
                    if inRow { rowColumns += cellSpan }
                    if !cellHasParagraph {
                        found.append(
                            DocxValidity.Problem(
                                code: "table.cellWithoutParagraph",
                                detail: "a cell of the table holds no paragraph"
                            )
                        )
                    }
                    inCell = false
                default:
                    break
                }
            case .text:
                break
            }
        }
        problems.append(contentsOf: found)
    }

    /// The elements whose schema holds child elements and never text.
    ///
    /// A part that carries a stray bracket after the start tag of its root
    /// holds that bracket as text inside the root, and Word opens the file
    /// with a repair prompt. The elements below are the containers of the
    /// package: the roots of the parts and the property containers of the
    /// wordprocessingml. The elements that hold text, `w:t` and the leaf
    /// elements of the document properties, are not among them.
    private static let containersWithoutText: Set<String> = [
        // The roots of the parts of the package.
        "Types",
        "Relationships",
        "Properties",
        "cp:coreProperties",
        "w:document",
        "w:styles",
        "w:settings",
        "w:fonts",
        "w:numbering",
        "w:comments",
        "w:hdr",
        "w:ftr",
        // The containers of the document.
        "w:body",
        "w:p",
        "w:r",
        "w:hyperlink",
        "w:sdt",
        "w:sdtContent",
        "w:tr",
        "w:tc",
        "w:tbl",
        "w:comment",
        // The property containers.
        "w:pPr",
        "w:rPr",
        "w:tblPr",
        "w:tcPr",
        "w:trPr",
        "w:sectPr",
        "w:style",
        "w:docDefaults",
        "w:rPrDefault",
        "w:pPrDefault",
        "w:rFonts",
        "w:tabs",
        "w:numPr",
        "w:spacing",
        "w:ind",
        "w:compat",
        "w:compatSetting",
        "w:num",
        "w:abstractNum",
        "w:lvl",
        "w:tblGrid",
        "w:sdtPr",
        "w:tblBorders",
        "w:tcBorders",
    ]

    /// The text of a part, checked against the containers that hold none.
    ///
    /// - Parameters:
    ///   - data: the bytes of the part.
    ///   - name: the name of the part, which the problem carries.
    ///   - problems: the problems found, which the caller reports.
    private static func checkTextInContainers(
        _ data: Data,
        name: String,
        problems: inout [DocxValidity.Problem]
    ) {
        let parser = FoundationXMLParser()
        var stack: [String] = []
        var found: [DocxValidity.Problem] = []
        try? parser.parse(data, maximumDepth: 512) { event in
            switch event {
            case .start(let element):
                stack.append(element.name)
            case .end:
                if !stack.isEmpty { stack.removeLast() }
            case .text(let text):
                // Whitespace between the elements of a container is not
                // text, so only the text that carries something is a
                // problem.
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                guard let container = stack.last, containersWithoutText.contains(container) else { return }
                found.append(
                    DocxValidity.Problem(
                        code: "xml.textInContainer",
                        detail: "\(container) holds the text \"\(text)\", and its schema holds no text",
                        part: name
                    )
                )
            }
        }
        problems.append(contentsOf: found)
    }

    /// The children of the property containers of a part, checked against
    /// the order of the schema.
    ///
    /// A child the schema does not know is a problem, because the file
    /// carries something Word does not read. A child that comes before a
    /// child of a lower rank is a problem too, because Word reads the
    /// children of a property container in the order of the schema and
    /// stops at the first one it does not expect.
    ///
    /// - Parameters:
    ///   - data: the bytes of the part.
    ///   - name: the name of the part, which the problem carries.
    ///   - problems: the problems found, which the caller reports.
    private static func checkPropertyChildren(
        _ data: Data,
        name: String,
        problems: inout [DocxValidity.Problem]
    ) {
        let parser = FoundationXMLParser()
        // The container that is open, the rule the schema gives for it and
        // the children it holds. The rule of a container that the schema
        // does not list is nil, which is not the same as the rule of a
        // container that allows no child at all.
        var stack: [(name: String, rule: DocxSchema.ChildRule?, children: [String])] = []
        var found: [DocxValidity.Problem] = []
        try? parser.parse(data, maximumDepth: 512) { event in
            switch event {
            case .start(let element):
                // Every child is a child of the container that is open, even
                // a child that is a container itself. A child that is not
                // recorded is a child the order and the unknown child check
                // never see, so a misplaced w:rFonts or a w:tblPr after the
                // grid of its table would pass.
                if !stack.isEmpty {
                    stack[stack.count - 1].children.append(element.name)
                }
                stack.append((element.name, DocxSchema.containerChildren[element.name], []))
            case .end:
                if !stack.isEmpty {
                    let open = stack.removeLast()
                    if let rule = open.rule {
                        var problems: [DocxValidity.Problem] = []
                        checkContainerChildren(open.name, rule, open.children, part: name, problems: &problems)
                        found.append(contentsOf: problems)
                    }
                }
            case .text:
                break
            }
        }
        problems.append(contentsOf: found)
    }

    /// The children of a container, checked against the rule of the schema.
    ///
    /// A child the container does not allow is an unknown child. A child
    /// whose place the schema fixes, and that comes after a child of a
    /// later place, is out of order. A container whose children come in
    /// any order has no order to check, so only the unknown child is
    /// reported.
    ///
    /// - Parameters:
    ///   - container: the name of the container.
    ///   - rule: the children the container allows and the order the schema
    ///     fixes for them.
    ///   - children: the names of the children, in the order they come.
    ///   - part: the name of the part, which the problem carries.
    ///   - problems: the problems found, which the caller reports.
    private static func checkContainerChildren(
        _ container: String,
        _ rule: DocxSchema.ChildRule,
        _ children: [String],
        part: String,
        problems: inout [DocxValidity.Problem]
    ) {
        // The rank of the child that came before, and its name.
        var rank = 0
        var previous = ""
        for child in children {
            guard rule.allowed.contains(child) else {
                problems.append(
                    DocxValidity.Problem(
                        code: "schema.unknownChild",
                        detail: "\(container) holds \(child), which the schema does not know",
                        part: part
                    )
                )
                continue
            }
            // A child the container allows but whose place the schema does
            // not fix has no rank, so it never breaks the order.
            guard let childRank = rule.order.firstIndex(of: child) else { continue }
            if childRank < rank {
                problems.append(
                    DocxValidity.Problem(
                        code: "schema.childOutOfOrder",
                        detail: "\(container) holds \(child) after \(previous), and the schema wants \(child) first",
                        part: part
                    )
                )
            }
            if childRank >= rank {
                rank = childRank
                previous = child
            }
        }
    }

    /// The folder a relationship file lives in, for example `word`.
    private static func relationshipBase(of name: String) -> String {
        // "word/_rels/document.xml.rels" lives in "word", so a target of
        // "styles.xml" resolves to "word/styles.xml".
        guard let range = name.range(of: "/_rels/") else { return "" }
        return String(name[name.startIndex..<range.lowerBound])
    }

    /// The path of a relationship target inside the package.
    private static func resolve(target: String, base: String) -> String {
        if target.hasPrefix("/") { return String(target.dropFirst()) }
        if base.isEmpty { return target }
        return base + "/" + target
    }

    /// The counts of the package.
    ///
    /// The counts follow the counts of the reader: a cell that continues a
    /// vertical merge is not a cell of its own, and a cell that merges over
    /// columns or down rows is a merged cell. The paragraph Word needs and
    /// the format does not have, the empty paragraph after a table in a
    /// cell, is not a paragraph of the document, so it is not counted.
    private static func count(parts: [String: Data], parsed: [String: [XMLElement]]) -> DocxValidity.Recount {
        var recount = DocxValidity.Recount()
        guard let documentData = parts[DocxPartNames.document] else { return recount }
        let parser = FoundationXMLParser()

        /// The state of one cell.
        struct Cell {
            var hasGridSpan = false
            var hasVerticalMerge = false
            var isMergeContinuation = false
            /// Whether the cell is one the writer had to add, because the row
            /// of the document has no cell for the column.
            var isFiller = false
            /// Whether the cell holds text or a drawing of its own.
            var hasOwnContent = false
            /// Whether the cell holds a table of its own.
            var holdsTable = false
        }

        var cells: [Cell] = []
        var inCellProperties = false
        var structuralParagraph = false
        try? parser.parse(documentData, maximumDepth: 512) { event in
            switch event {
            case .start(let element):
                switch element.name {
                case "w:p":
                    if structuralParagraph {
                        // The paragraph Word needs after a table in a cell.
                        structuralParagraph = false
                    } else {
                        recount.paragraphs += 1
                    }
                case "w:tbl":
                    recount.tables += 1
                    // A cell that holds a table is not a cell the writer
                    // had to add.
                    if !cells.isEmpty { cells[cells.count - 1].holdsTable = true }
                case "w:tr": recount.rows += 1
                case "w:tc":
                    recount.cells += 1
                    cells.append(Cell())
                case "w:tcPr":
                    inCellProperties = true
                case "w:gridSpan":
                    cells[cells.count - 1].hasGridSpan = true
                case "w:vMerge":
                    cells[cells.count - 1].hasVerticalMerge = true
                    cells[cells.count - 1].isMergeContinuation = element.attribute("w:val", default: "") != "restart"
                case "w:drawing":
                    recount.pictures += 1
                    if !cells.isEmpty { cells[cells.count - 1].hasOwnContent = true }
                case "w:sectPr":
                    // A section of the document. The writer puts one in
                    // the last paragraph of every section but the last, and
                    // one in the body for the last one, so the count of
                    // the package is the count of the document.
                    recount.sections += 1
                default: break
                }
            case .end(let element):
                if element.name == "w:tc", let cell = cells.popLast() {
                    if cell.isMergeContinuation {
                        // The cell continues a vertical merge, so it is not a
                        // cell of its own, and its empty paragraph is not a
                        // paragraph of the document. The merge itself is
                        // counted once, at the cell that starts it.
                        recount.cells -= 1
                        recount.paragraphs -= 1
                    }
                    if cell.isFiller {
                        // The cell is one the writer had to add, because the
                        // row of the document has no cell for the column, so
                        // it is not a cell of the document.
                        recount.cells -= 1
                        recount.paragraphs -= 1
                    }
                    if !cell.hasOwnContent && !cell.holdsTable && !cell.hasVerticalMerge && !cell.hasGridSpan {
                        // The cell holds nothing of its own and is not part
                        // of a merge, so the writer had to add it for the
                        // row to reach every column of the grid. It is not a
                        // cell of the document.
                        recount.cells -= 1
                        recount.paragraphs -= 1
                    }
                    if cell.hasGridSpan { recount.mergedCells += 1 }
                    if cell.hasVerticalMerge && !cell.isMergeContinuation {
                        recount.mergedCells += 1
                    }
                }
                if element.name == "w:tcPr" { inCellProperties = false }
                if element.name == "w:tbl", !cells.isEmpty {
                    // A table in a cell must be followed by a paragraph, so
                    // the paragraph after it is a paragraph Word needs.
                    structuralParagraph = true
                }
                if element.name == "w:tbl", cells.isEmpty {
                    structuralParagraph = false
                }
            case .text(let text):
                if !cells.isEmpty, !inCellProperties {
                    recount.characters += text.count
                    if !text.isEmpty { cells[cells.count - 1].hasOwnContent = true }
                }
            }
        }
        if let comments = parsed[DocxPartNames.comments] {
            for element in comments where element.name == "w:comment" {
                recount.comments += 1
            }
        }
        return recount
    }
}
