// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// The list of the elements and the attributes the reader handles and the
/// ones it skips, in `docs/reader_coverage.md`.
///
/// The list is generated from the tables of the reader itself, so it cannot
/// drift away from the code: the test writes the document from the tables
/// and compares it with the file in the repository. A change in the reader
/// that is not in the document fails this test.
final class ReaderCoverageDocumentTests: XCTestCase {

    /// The path of the document, relative to the root of the package.
    private static let documentPath = "docs/reader_coverage.md"

    func testTheDocumentMatchesTheTablesOfTheReader() throws {
        let root = try packageRoot()
        let path = root.appendingPathComponent(Self.documentPath)
        let expected = ReaderCoverageDocument.render()

        if ProcessInfo.processInfo.environment["HWP2DOC_UPDATE_COVERAGE"] == "1" {
            try expected.write(to: path, atomically: true, encoding: .utf8)
            return
        }

        guard FileManager.default.fileExists(atPath: path.path) else {
            XCTFail("\(Self.documentPath) is missing. Run the test with HWP2DOC_UPDATE_COVERAGE=1 to write it.")
            return
        }
        let actual = try String(contentsOf: path, encoding: .utf8)
        XCTAssertEqual(
            actual,
            expected,
            "\(Self.documentPath) does not match the tables of the reader. Run the test with HWP2DOC_UPDATE_COVERAGE=1 to rewrite it."
        )
    }

    func testTheDocumentNamesEveryElementTheReaderHandles() throws {
        let text = ReaderCoverageDocument.render()
        for name in KnownBodyElements.names.sorted(by: { ($0.localName, "\($0)") < ($1.localName, "\($1)") }) {
            XCTAssertTrue(
                text.contains("`\(ReaderCoverageDocument.displayName(name))`"),
                "the document does not name the element \(ReaderCoverageDocument.displayName(name))"
            )
        }
        for name in HeaderParser.knownElements.sorted(by: { ($0.localName, "\($0)") < ($1.localName, "\($1)") }) {
            XCTAssertTrue(
                text.contains("`\(ReaderCoverageDocument.displayName(name))`"),
                "the document does not name the element \(ReaderCoverageDocument.displayName(name))"
            )
        }
    }

    /// The root of the package, found by walking up from this file.
    private func packageRoot() throws -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 {
            url.deleteLastPathComponent()
            if FileManager.default.fileExists(
                atPath: url.appendingPathComponent("Package.swift").path
            ) {
                return url
            }
        }
        throw NSError(
            domain: "ReaderCoverageDocumentTests",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "the root of the package was not found"]
        )
    }
}

/// Renders the list of the elements and the attributes the reader handles
/// and the ones it skips.
///
/// The document is built from the tables of the reader, so the list is the
/// truth of the code and not a copy of it.
enum ReaderCoverageDocument {

    /// The prefix of each namespace in the files of the format.
    static let prefixes: [String: String] = [
        HWPXNamespace.head: "hh",
        HWPXNamespace.paragraph: "hp",
        HWPXNamespace.section: "hs",
        HWPXNamespace.core: "hc",
    ]

    /// The name of an element with its prefix, for a name in a namespace.
    static func displayName(_ name: HWPXNamespace.Name) -> String {
        guard let namespace = name.namespace else { return name.localName }
        guard let prefix = prefixes[namespace] else { return name.localName }
        return "\(prefix):\(name.localName)"
    }

    /// The namespace of a name, as a title.
    static func namespaceTitle(_ namespace: String?) -> String {
        switch namespace {
        case HWPXNamespace.head: return "The header part (`hh`)"
        case HWPXNamespace.paragraph: return "The body parts (`hp`)"
        case HWPXNamespace.section: return "The section element (`hs`)"
        case HWPXNamespace.core: return "The core resources (`hc`)"
        default: return "Elements with no namespace"
        }
    }

    /// The namespace of a name, as a key that sorts the sections.
    static func namespaceOrder(_ namespace: String?) -> Int {
        switch namespace {
        case HWPXNamespace.head: return 0
        case HWPXNamespace.paragraph: return 1
        case HWPXNamespace.section: return 2
        case HWPXNamespace.core: return 3
        default: return 4
        }
    }

    /// The whole document.
    static func render() -> String {
        var lines: [String] = []
        lines.append("# What the reader handles and what it skips")
        lines.append("")
        lines.append(
            "This is the list of the elements of the HWPX format the reader handles,"
        )
        lines.append(
            "and of the ones it skips. It is generated from the tables of the reader"
        )
        lines.append(
            "itself, so it is the truth of the code and not a copy of it. The test"
        )
        lines.append(
            "`ReaderCoverageDocumentTests` writes this file and compares it with the"
        )
        lines.append("one in the repository, so a change in the reader that is not")
        lines.append("in this list fails the build.")
        lines.append("")
        lines.append(
            "An element the reader does not know is recorded once per distinct name,"
        )
        lines.append(
            "with a count of how many times it occurred, the part it was found in and"
        )
        lines.append(
            "the path inside the part. Its subtree is skipped whole. An attribute the"
        )
        lines.append(
            "reader does not know on an element it knows is recorded the same way and"
        )
        lines.append("ignored. Neither is a failure: the read goes on.")
        lines.append("")

        // The elements, grouped by namespace.
        let headerNames = HeaderParser.knownElements
            .filter { $0.namespace != HWPXNamespace.paragraph }
        let bodyNames = KnownBodyElements.names
            .filter { $0.namespace == HWPXNamespace.paragraph }

        lines.append("## The elements the reader handles")
        lines.append("")
        lines.append(
            "The reader matches an element on its namespace URI and its local name,"
        )
        lines.append(
            "never on its prefix, so a file that renames the prefix of a namespace"
        )
        lines.append("reads the same. The prefix in the list is the one the files of")
        lines.append("the format use.")
        lines.append("")

        lines.append("### \(namespaceTitle(HWPXNamespace.head))")
        lines.append("")
        lines.append("| Element | What the reader takes from it |")
        lines.append("|---|---|")
        // Two names of one local name in different namespaces keep their
        // order from run to run: the full name breaks the tie.
        for name in headerNames.sorted(by: { ($0.localName, "\($0)") < ($1.localName, "\($1)") }) {
            lines.append("| `\(displayName(name))` | \(headerPurpose(name.localName)) |")
        }
        lines.append("")

        lines.append("### \(namespaceTitle(HWPXNamespace.paragraph))")
        lines.append("")
        lines.append("| Element | What the reader takes from it |")
        lines.append("|---|---|")
        for name in bodyNames.sorted(by: { ($0.localName, "\($0)") < ($1.localName, "\($1)") }) {
            lines.append("| `\(displayName(name))` | \(bodyPurpose(name.localName)) |")
        }
        lines.append("")

        lines.append("### \(namespaceTitle(HWPXNamespace.section))")
        lines.append("")
        lines.append("| Element | What the reader takes from it |")
        lines.append("|---|---|")
        lines.append("| `hs:sec` | The body part it wraps, read as one section. |")
        lines.append("")

        lines.append("### \(namespaceTitle(HWPXNamespace.core))")
        lines.append("")
        lines.append("| Element | What the reader takes from it |")
        lines.append("|---|---|")
        lines.append(
            "| `hc:img` | The id of the binary item the picture shows. |"
        )
        lines.append("")

        // The attributes.
        lines.append("## The attributes the reader handles")
        lines.append("")
        lines.append(
            "The table is keyed by the element. An attribute that is not in the row"
        )
        lines.append(
            "of its element is one the reader does not know, and is recorded and"
        )
        lines.append("ignored.")
        lines.append("")

        for namespace in [
            HWPXNamespace.head, HWPXNamespace.paragraph,
            HWPXNamespace.core,
        ] {
            let rows = HWPXAttributes.byElement
                .filter { $0.key.namespace == namespace && !$0.value.isEmpty }
                .sorted { ($0.key.localName, "\($0.key)") < ($1.key.localName, "\($1.key)") }
            if rows.isEmpty { continue }
            lines.append("### \(namespaceTitle(namespace))")
            lines.append("")
            lines.append("| Element | The attributes the reader reads |")
            lines.append("|---|---|")
            for (name, attributes) in rows {
                let list = attributes.sorted().map { "`\($0)`" }.joined(separator: ", ")
                lines.append("| `\(displayName(name))` | \(list) |")
            }
            lines.append("")
        }

        // The elements the reader knows but does not use.
        lines.append("## The elements the reader knows but does not use")
        lines.append("")
        lines.append(
            "These elements are read, so their attributes are not recorded as"
        )
        lines.append(
            "unknown, but nothing in the model comes from them. They are listed here"
        )
        lines.append(
            "so the gap between the format and the model is on the record."
        )
        lines.append("")
        for (element, note) in knownButUnused {
            lines.append("- `\(element)`: \(note)")
        }
        lines.append("")

        // The things the reader does not read at all.
        lines.append("## What the reader does not read")
        lines.append("")
        lines.append(
            "These are the parts of the format the reader does not reach. Each one"
        )
        lines.append(
            "is a gap, not a failure: a document that carries one of them converts,"
        )
        lines.append("and the part is left out.")
        lines.append("")
        for item in notRead {
            lines.append("- \(item)")
        }
        lines.append("")

        return lines.joined(separator: "\n")
    }

    /// The elements the reader knows but takes nothing from.
    static let knownButUnused: [(String, String)] = [
        ("hh:fontScripts", "the scripts of the fonts of the document are not read."),
        ("hh:placeHolder", "the placeholder of the document is not read."),
        ("hh:embeddedFontList", "the fonts the document embeds are not read, so a document that carries its fonts falls back to the table of substitution."),
        ("hh:memoryRecordList", "the memory records are not read."),
        ("hh:forbiddenWordList", "the forbidden word list is not read."),
        ("hh:layoutCompatibility", "the layout compatibility is not read."),
        ("hh:compatibleDocument", "the compatible document is not read."),
        ("hh:docInfo", "the document information is not read."),
        ("hh:summary", "the summary is not read."),
        ("hh:curvesegment", "the curve segment of a drawing is not read."),
        ("hh:curveSegment", "the curve segment of a drawing is not read."),
        ("hh:form", "the form controls are not read."),
        ("hh:checkbox", "the check boxes are not read."),
        ("hh:dropCap", "the drop cap is not read."),
        ("hh:textWrap", "the text wrap of a drawing is not read."),
        ("hp:offset", "the offset of a field is not read."),
        ("hp:hyperlink", "the address of a link is read but no link is written to the DOCX."),
        ("hp:equation", "an equation is read as an unsupported object and is drawn as a box."),
        ("hp:memo", "a memo is counted and its text is kept, but the DOCX writer writes it as a comment."),
        ("hp:bookmark", "a bookmark is not read."),
        ("hp:hiddenText", "hidden text is not read."),
        ("hp:cellAddr", "the address of a cell is read but the grid is built from the rows."),
        ("hp:cellSpan", "the span of a cell is read and the merges are counted."),
        ("hp:cellSz", "the size of a cell is read but the layout uses the grid of the table."),
    ]

    /// The parts of the format the reader does not reach.
    static let notRead: [String] = [
        "The embedded fonts of a document (`hh:embeddedFontList`). A document that carries its fonts falls back to the table of substitution.",
        "The number of the pages of the document that the header declares (`hh:totalPageCount`) is not read, so the page count of the PDF is the count of the engine and not the count of the document.",
        "The drawings of a shape (`hp:rect`, `hp:grid` and the drawing elements of the header) are read as boxes. Their paths, their fills and their strokes are not read.",
        "The fields of the format (`hp:fieldBegin`, `hp:fieldEnd`) are read as a nesting of fields. The type of a field is kept only for the notes and the memos.",
        "The bullets with a private code point are mapped to the plain character the DOCX writer maps them to. The list of the numbering definitions of the document is not written to the DOCX.",
        "The encryption of the legacy ZIP is detected and refused with a typed error. The document is not decrypted.",
        "The footer and the header of a section are read as parts of their own. The page number that the format can ask for (`hp:ctrl` with the name `pageNum`) is not read from the body, so the page number of the PDF comes from the engine.",
    ]

    /// What the reader takes from an element of the header part.
    static func headerPurpose(_ localName: String) -> String {
        switch localName {
        case "head": return "The header of the document: the styles, the fonts and the properties."
        case "beginNum": return "The numbers the notes start at."
        case "refList": return "The list of the references. Nothing is read from it."
        case "fontfaces": return "The list of the fonts of the document."
        case "fontface": return "One font of the document: its name, its type and its scripts."
        case "fontname": return "The name of a font, in the language of the font."
        case "fontScripts": return "The scripts of a font. Nothing is read from it."
        case "font": return "The scripts of a font."
        case "borderfills": return "The list of the fills of the borders."
        case "borderFill": return "One fill of a border: its color, its image and the shape of the border."
        case "slash": return "The shape of a slash of a fill."
        case "left", "right", "top", "bottom", "horizontal", "vertical":
            return "One side of a fill: its color, its width and the kind of its border."
        case "cellMargin": return "The margin of a cell."
        case "charProperties": return "The list of the character properties."
        case "charPr": return "One set of character properties: the font of each script, the size, the weight, the color and the spacing."
        case "tabProperties": return "The list of the tab stops."
        case "tabDef": return "One tab stop: its position and its kind."
        case "tab": return "One tab stop of a set."
        case "numberings": return "The list of the numbering definitions."
        case "numbering": return "One numbering definition: its id and its start."
        case "level": return "One level of a numbering definition: its text, its indent and its margin."
        case "paraProperties": return "The list of the paragraph properties."
        case "paraPr": return "One set of paragraph properties: the alignment, the indents, the spacing and the line spacing."
        case "styles": return "The list of the styles of the document."
        case "style": return "One style: its name, its type, and the properties it points at."
        case "bullets": return "The list of the bullets."
        case "bullet": return "One bullet: its text and its font."
        case "placeHolder": return "The placeholder of the document. Nothing is read from it."
        case "embeddedFontList": return "The fonts the document embeds. Nothing is read from it."
        case "embeddedFont": return "One embedded font. Nothing is read from it."
        case "memoryRecordList": return "The memory records. Nothing is read from it."
        case "forbiddenWordList": return "The forbidden word list. Nothing is read from it."
        case "layoutCompatibility": return "The layout compatibility. Nothing is read from it."
        case "compatibleDocument": return "The compatible document. Nothing is read from it."
        case "docInfo": return "The information of the document. Nothing is read from it."
        case "summary": return "The summary of the document. Nothing is read from it."
        case "title": return "The title of the document."
        case "subject": return "The subject of the document."
        case "author": return "The author of the document."
        case "keywords": return "The keywords of the document."
        case "creationDate": return "The date the document was made."
        case "modificationDate": return "The date the document was changed."
        case "lastPrintedDate": return "The date the document was printed."
        case "revisionNumber": return "The number of the revision of the document."
        case "totalPageCount": return "The number of the pages the document declares. It is not read."
        case "distributeDocInfo": return "The distribution of the document. Nothing is read from it."
        case "conveyorToDocInfo": return "The document the format sent the document to. Nothing is read from it."
        case "editConfig": return "The configuration of the editing. Nothing is read from it."
        case "secPr": return "The properties of the section: the page size, its orientation and its margins."
        case "footNotePr": return "The properties of the footnotes."
        case "endNotePr": return "The properties of the endnotes."
        case "switch": return "The conditional switch of the format."
        case "case": return "One case of the switch."
        case "default": return "The default case of the switch."
        case "margin": return "The margins of a paragraph or of a section."
        case "lineSpacing": return "The line spacing of a paragraph."
        case "rect": return "The rectangle of a drawing."
        case "form": return "A form control. Nothing is read from it."
        case "checkbox": return "A check box. Nothing is read from it."
        case "dropCap": return "A drop cap. Nothing is read from it."
        case "equation": return "An equation of the header. Nothing is read from it."
        case "textWrap": return "The wrap of a drawing. Nothing is read from it."
        case "imgRect": return "The rectangle of a picture."
        default:
            return "The reader knows the element and reads it as part of the tree."
        }
    }

    /// What the reader takes from an element of a body part.
    static func bodyPurpose(_ localName: String) -> String {
        switch localName {
        case "p": return "One paragraph: its style and its properties."
        case "run": return "One run of text: the character properties it points at."
        case "t": return "The text of a run."
        case "tab": return "A tab."
        case "lineBreak": return "A break of the line."
        case "markpenBegin": return "The start of a marked region, with its color."
        case "markpenEnd": return "The end of a marked region."
        case "ctrl": return "A control of the format. The controls of the page number and of the header are read."
        case "tbl": return "One table: its size, its border fill and its break mode."
        case "tr": return "One row of a table."
        case "tc": return "One cell of a table: its border fill and whether it is a header cell."
        case "cellAddr": return "The address of a cell."
        case "cellSpan": return "The span of a cell, which is the merge."
        case "cellSz": return "The size of a cell."
        case "caption": return "The caption of a table, with the side it sits on."
        case "pic": return "One picture: its size and the binary item it shows."
        case "lineseg": return "One segment of a line: the position of the text and its size."
        case "linesegarray": return "The segments of the lines of a paragraph."
        case "subList": return "A list of the items of a cell."
        case "fieldBegin": return "The start of a field."
        case "fieldEnd": return "The end of a field."
        case "footNote": return "A footnote, with its number."
        case "endNote": return "An endnote, with its number."
        case "cellMargin": return "The margin of a cell."
        case "inMargin": return "The inner margin of a table."
        case "outMargin": return "The outer margin of a table."
        case "lef": return "The left margin of a table."
        case "right": return "The right margin of a table."
        case "top": return "The top margin of a table."
        case "bottom": return "The bottom margin of a table."
        case "switch": return "The conditional switch of the format."
        case "case": return "One case of the switch."
        case "default": return "The default case of the switch."
        case "offset": return "The offset of a field. Nothing is read from it."
        case "borderFill": return "The fill of a border."
        case "sz": return "The size of a shape."
        case "shapeComment": return "The comment of a shape."
        case "rect": return "The rectangle of a drawing."
        case "grid": return "The grid of a drawing."
        case "cellList": return "The list of the cells of a row."
        case "secPr": return "The properties of the section."
        case "margin": return "The margins of a paragraph or of a section."
        case "background": return "The background of a section."
        case "pagePr": return "The setup of the page: its size, its orientation and its margins."
        case "footNotePr": return "The properties of the footnotes."
        case "endNotePr": return "The properties of the endnotes."
        case "columnPr": return "The columns of a section."
        case "hyperlink": return "A link, with its address."
        case "equation": return "An equation. It is read as an unsupported object."
        case "memo": return "A memo, with its author, its date and its text."
        case "bookmark": return "A bookmark. Nothing is read from it."
        case "hiddenText": return "Hidden text. Nothing is read from it."
        case "highlight": return "A highlight, with its color."
        case "imgRect": return "The rectangle of a picture."
        default:
            return "The reader knows the element and reads it as part of the tree."
        }
    }
}
