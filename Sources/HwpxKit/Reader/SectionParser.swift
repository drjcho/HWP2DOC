// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads the body part of a package. Section 6.2.
///
/// The body is a list of paragraphs. Each paragraph holds runs, and a run holds
/// text, controls, tables and pictures. A table holds rows, and a row holds
/// cells, and a cell holds paragraphs, so the reader walks the tree with a
/// stack of what it is inside.
struct SectionParser {
    private let part: String

    init(part: String) {
        self.part = part
    }

    /// The blocks the body part holds, and the unknown elements it found.
    func parse(
        data: Data,
        xml: XMLParsing,
        document: Document,
        unknown: UnknownElementRecorder
    ) throws -> [Block] {
        try parseWithHeaders(data: data, xml: xml, document: document, unknown: unknown).blocks
    }

    /// Parses the section, with the headers and footers Hangul writes
    /// inline in it.
    func parseWithHeaders(
        data: Data,
        xml: XMLParsing,
        document: Document,
        unknown: UnknownElementRecorder
    ) throws -> (blocks: [Block], headers: [HeaderFooter], footers: [HeaderFooter]) {
        var state = SectionState(document: document, part: part, unknown: unknown)
        try xml.parse(data, maximumDepth: 256) { event in
            state.handle(event)
        }
        let blocks = state.finish()
        return (blocks, state.headers, state.footers)
    }
}

/// What the parser is inside right now.
enum Context {
    /// The body of the section.
    case body
    /// A table, with the cells its rows hold.
    case table(Table)
    /// A row of a table.
    case row(Table)
    /// A cell of a table.
    case cell(TableCell)
}

/// The mutable state of one body parse.
struct SectionState {
    var document: Document

    /// The stack of what the parser is inside. The body is at the bottom.
    var contexts: [Context] = [.body]

    /// The paragraphs the parser is inside. A table cell holds paragraphs, so
    /// a paragraph can sit inside another one.
    var paragraphStack: [ParagraphState] = []

    /// The blocks the body holds.
    var bodyBlocks: [Block] = []
    /// The blocks the cell being read holds.
    var cellBlocks: [Block] = []

    /// The rows of the table being read.
    var tableRows: [[TableCell]] = []
    /// The cells of the row being read.
    var rowCells: [TableCell] = []
    /// The paragraphs of the cell being read.
    var cellParagraphs: [Paragraph] = []

    /// The captions of the table being read, by side.
    var captions: [CaptionPosition: [Paragraph]] = [:]
    /// The paragraphs of the caption being read.
    var captionParagraphs: [Paragraph] = []
    /// Where the caption sits.
    var captionSide = CaptionPosition.bottom
    /// Whether the parser is inside a caption.
    var inCaption = false

    /// The margins of the table being read.
    var tableInnerMargin = Insets()
    var tableOuterMargin = Insets()
    /// The margin of the cell being read, gathered from the sides.
    var cellMargin = Insets()
    /// Whether the cell the parser is inside uses a margin of its own. A
    /// real file writes `hasMargin="0"` on a cell that takes the margin of
    /// the table, and the margin values of such a cell mean nothing.
    var cellUsesOwnMargin = true
    /// The flags of the cells around the cell being read: a table in a
    /// cell must not leave its flag to the cell that holds it.
    var cellOwnMarginStack: [Bool] = []
    /// Where the margin sides being read belong.
    var marginTarget: MarginTarget = .none
    /// Whether a margin side has been read for the margin being read.
    var marginSidesRead = false

    /// The open fields.
    var fieldStack: [FieldContext] = []
    /// The kind of the note being read. Nil when no note is being read.
    var noteKind: NoteKind?
    /// The number of the note being read.
    var noteNumber = 0
    /// The text of the note being read.
    var noteText = ""
    /// The elements the reader knows. Anything else is recorded and skipped.
    var knownElements: Set<HWPXNamespace.Name> = KnownBodyElements.names
    /// The unknown elements the reader found.
    var unknown: UnknownElementRecorder
    /// The name of the part being read.
    var part: String
    /// How deep the parser is inside an unknown element.
    var unknownDepth = 0
    /// The memo being read.
    var memoBuffer: MemoBuilder?
    /// The colour of the mark pen in effect.
    var markpenColor: Int?
    /// The text being collected.
    var textBuffer = ""
    /// Whether the parser is inside a text element.
    var inText = false
    /// The depth of the text elements the parser is inside, so a mark pen
    /// inside a text element does not end it.
    var textDepth = 0
    /// The character properties of the run being read.
    var runCharProps: CharProps?
    /// The font names of the run being read, by script.
    var runFonts: [Script: String] = [:]
    /// The properties of the runs around the run being read.
    var runStack: [(CharProps?, [Script: String])] = []
    /// The picture being read. The image it names is inside it, so the
    /// picture joins the paragraph when it closes.
    var pendingPicture: Picture?
    /// The equation being read: it joins the paragraph when it closes, after
    /// its size and its caption.
    var pendingEquation: UnsupportedObject?
    /// The edges of the part of the image the picture being read shows, in
    /// the unit of the image, until its size is known.
    var pendingClip: (left: Int, top: Int, right: Int, bottom: Int)?

    /// The depth of the paragraph that holds the memo being read, in a real
    /// file, where a memo is an `hp:fieldBegin` with its own sublist.
    var realMemoDepth: Int?
    /// The header or footer being read, inline in the section as Hangul
    /// writes it, with the depth of the paragraph that holds it.
    var headerFooterKind: String?
    var headerFooterDepth = 0
    var headerFooterParagraphs: [Paragraph] = []
    /// The headers and footers the section holds.
    var headers: [HeaderFooter] = []
    var footers: [HeaderFooter] = []
    /// The name of the field parameter being read, and its text.
    var parameterName: String?
    var parameterText = ""

    init(document: Document, part: String, unknown: UnknownElementRecorder) {
        self.document = document
        self.part = part
        self.unknown = unknown
    }

    mutating func handle(_ event: XMLEvent) {
        switch event {
        case .start(let element):
            handleStart(element)
        case .text(let text):
            if inText {
                markUnits(text.utf16.count, visibleBefore: textBuffer.utf16.count)
                textBuffer += text
            }
            if parameterName != nil { parameterText += text }
        case .end(let element):
            handleEnd(element)
        }
    }

    // MARK: - Start

    /// Records the attributes the reader does not know. Section 6.3.
    ///
    /// An unknown attribute never fails the read. It is recorded and ignored.
    private mutating func recordUnknownAttributes(of element: XMLElement) {
        let known = HWPXAttributes.known(of: element.xmlName)
        for name in element.attributes.keys.sorted() where !known.contains(name) {
            unknown.record(
                attributeName: name,
                elementName: element.name,
                part: part,
                path: element.path
            )
        }
    }

    private mutating func handleStart(_ element: XMLElement) {
        let known = knownElements.contains(element.xmlName)
        if unknownDepth > 0 {
            // The parser is inside an unknown element. The whole subtree is
            // skipped, so a known element inside it is not read either.
            if !known { unknownDepth += 1 }
            return
        }
        if !known {
            unknown.record(elementName: element.name, part: part, path: element.path)
            // The attributes of an unknown element go with the element: they
            // are part of the subtree the reader skips.
            unknownDepth += 1
            return
        }
        recordUnknownAttributes(of: element)
        switch element.localName {
        case "header", "footer":
            flushText()
            headerFooterKind = element.localName
            headerFooterDepth = paragraphStack.count
            headerFooterParagraphs = []
            return
        case "p":
            paragraphStack.append(
                ParagraphState(
                    styleID: element.intAttribute("styleIDRef"),
                    paraPrID: element.intAttribute("paraPrIDRef")
                )
            )
            // A real file writes a forced break on the paragraph itself.
            paragraphStack[paragraphStack.count - 1].pageBreak =
                element.attribute("pageBreak", default: "0") == "1"
            paragraphStack[paragraphStack.count - 1].columnBreak =
                element.attribute("columnBreak", default: "0") == "1"
        case "run":
            // A run inside a memo of this run must give the run back its own
            // properties when it ends.
            runStack.append((runCharProps, runFonts))
            let charPropsID = element.intAttribute("charPrIDRef").flatMap { Int($0) }
            runCharProps = charPropsID.flatMap { document.charProps[$0] } ?? CharProps(id: 0)
            runFonts = [:]

        case "t":
            inText = true
            textDepth += 1
            textBuffer = ""
        case "tab":
            flushText()
            markUnits(8, visibleBefore: 0)
            appendInline(.tab)
        case "lineBreak":
            flushText()
            markUnits(1, visibleBefore: 0)
            appendInline(.lineBreak)
        case "markpenBegin":
            flushText()
            markpenColor = HeaderParser.optionalColor(element.attribute("color"))
        case "markpenEnd":
            flushText()
            markpenColor = nil
        case "ctrl":
            flushText()
            markUnits(8, visibleBefore: 0)
            handleControl(element)
        case "fieldBegin":
            // A real file: the field is a child element of hp:ctrl. A memo
            // carries its author in hp:parameters and its text in a sublist.
            flushText()
            let fieldType = element.attribute("type", default: "")
            fieldStack.append(FieldContext(type: fieldType))
            if fieldType == "MEMO" {
                memoBuffer = MemoBuilder()
                realMemoDepth = paragraphStack.count
            }
        case "stringParam":
            parameterName = element.attribute("name", default: "")
            parameterText = ""
        case "autoNum":
            // The number of a picture or a table in its caption. The file
            // stores the number the editor counted, so it is written as
            // text with the look of the run it sits in.
            flushText()
            let number = element.attribute("num", default: "")
            if !number.isEmpty {
                appendInline(.text(Run(text: number, charProps: runCharProps ?? CharProps(id: 0), fonts: runFonts)))
            }
        case "pageNum":
            // The place of the page number on the page, not a number in
            // the text. It belongs to the footer, which is not written yet.
            break
        case "imgClip":
            guard pendingPicture != nil else { return }
            pendingClip = (
                element.intAttribute("left", default: 0), element.intAttribute("top", default: 0),
                element.intAttribute("right", default: 0), element.intAttribute("bottom", default: 0)
            )
        case "imgDim":
            // The size of the image: the edges of the clip are measured in
            // it, and the crop of the model in the size of the picture.
            guard var picture = pendingPicture, let clip = pendingClip else { return }
            pendingClip = nil
            let imageWidth = element.intAttribute("dimwidth", default: 0)
            let imageHeight = element.intAttribute("dimheight", default: 0)
            let width = picture.width.hwpUnits, height = picture.height.hwpUnits
            guard imageWidth > 0, imageHeight > 0, width > 0, height > 0,
                  clip.right > clip.left, clip.bottom > clip.top else { return }
            let crop = PictureCrop(
                left: .hwp(clip.left * width / imageWidth),
                top: .hwp(clip.top * height / imageHeight),
                right: .hwp((imageWidth - clip.right) * width / imageWidth),
                bottom: .hwp((imageHeight - clip.bottom) * height / imageHeight)
            )
            if !crop.isEmpty {
                picture.crop = crop
                pendingPicture = picture
            }
        case "curSz", "orgSz":
            guard pendingPicture != nil else { return }
            let width = element.intAttribute("width", default: 0)
            let height = element.intAttribute("height", default: 0)
            let isCurrent = element.localName == "curSz"
            let isUnset = (pendingPicture?.width.hwpUnits ?? 0) == 0
            if width > 0, height > 0, isCurrent || isUnset {
                pendingPicture?.width = .hwp(width)
                pendingPicture?.height = .hwp(height)
            }
        case "sz":
            // The size of an object on the page: of the picture being read,
            // or of the table.
            let width = element.intAttribute("width", default: 0)
            let height = element.intAttribute("height", default: 0)
            if pendingEquation != nil, pendingPicture == nil, !inCaption {
                pendingEquation?.width = .hwp(width)
                pendingEquation?.height = .hwp(height)
            } else if pendingPicture != nil {
                if width > 0, height > 0 {
                    pendingPicture?.width = .hwp(width)
                    pendingPicture?.height = .hwp(height)
                }
            } else if case .table(var table) = contexts.last {
                table.width = .hwp(width)
                table.height = .hwp(height)
                contexts[contexts.count - 1] = .table(table)
            }
        case "pos":
            let isInline = element.attribute("treatAsChar", default: "0") == "1"
            let across = element.attribute("horzAlign", default: "LEFT")
            var place = Placement()
            place.isInline = isInline
            place.verticalReference = element.attribute("vertRelTo", default: "PARA")
            place.horizontalReference = element.attribute("horzRelTo", default: "COLUMN")
            place.verticalAlign = element.attribute("vertAlign", default: "TOP")
            place.horizontalAlign = across
            place.verticalOffset = element.intAttribute("vertOffset", default: 0)
            place.horizontalOffset = element.intAttribute("horzOffset", default: 0)
            if pendingPicture != nil {
                pendingPicture?.isAnchored = !isInline
                pendingPicture?.horizontalAlign = across
                place.wrap = pendingPicture?.wrapMode ?? place.wrap
                place.outerMargin = pendingPicture?.placement.outerMargin ?? Insets()
                pendingPicture?.placement = place
            } else if case .table(var table) = contexts.last {
                table.anchor.isInline = isInline
                table.anchor.horizontalAlign = across
                place.wrap = table.placement.wrap
                place.outerMargin = table.outerMargin
                table.placement = place
                contexts[contexts.count - 1] = .table(table)
            }
        case "tbl":
            flushText()
            markUnits(8, visibleBefore: 0)
            contexts.append(.table(Table(
                rowCount: element.intAttribute("rowCnt", default: 0),
                columnCount: element.intAttribute("colCnt", default: 0),
                borderFillID: element.intAttribute("borderFillIDRef"),
                repeatHeader: element.attribute("repeatHeader", default: "0") == "1",
                pageBreak: Self.tableBreak(element.attribute("pageBreak"))
            )))
            if case .table(var table) = contexts.last {
                table.placement.wrap = element.attribute("textWrap", default: "TOP_AND_BOTTOM")
                contexts[contexts.count - 1] = .table(table)
            }
            tableRows = []
            captions = [:]
            captionParagraphs = []
            captionSide = .bottom
        case "tr":
            contexts.append(.row(Table()))
            rowCells = []
        case "tc":
            contexts.append(.cell(TableCell(
                borderFillID: element.intAttribute("borderFillIDRef"),
                isHeader: element.attribute("header", default: "0") == "1"
            )))
            cellParagraphs = []
            cellOwnMarginStack.append(cellUsesOwnMargin)
            cellUsesOwnMargin = element.attribute("hasMargin", default: "1") != "0"
        case "cellAddr":
            guard var cell = currentCell() else { return }
            cell.column = element.intAttribute("colAddr")
                ?? element.intAttribute("col", default: cell.column)
            cell.row = element.intAttribute("rowAddr")
                ?? element.intAttribute("row", default: cell.row)
            setCurrentCell(cell)
        case "cellSpan":
            guard var cell = currentCell() else { return }
            cell.columnSpan = element.intAttribute("colSpan")
                ?? element.intAttribute("col", default: cell.columnSpan)
            cell.rowSpan = element.intAttribute("rowSpan")
                ?? element.intAttribute("row", default: cell.rowSpan)
            setCurrentCell(cell)
        case "cellSz":
            guard var cell = currentCell() else { return }
            cell.width = .hwp(element.intAttribute("width", default: 0))
            cell.height = .hwp(element.intAttribute("height", default: 0))
            setCurrentCell(cell)
        case "subList":
            // The vertical alignment of a cell sits on the sublist of the
            // cell, not on the cell itself. A sublist that names no
            // alignment leaves the alignment of the cell as it was.
            // The sublist of a caption or of a memo is not the sublist of
            // the cell around it.
            guard !inCaption, realMemoDepth == nil else { return }
            guard var cell = currentCell(),
                  let value = element.attribute("vertAlign") else { return }
            cell.verticalAlign = Self.verticalAlignment(value)
            setCurrentCell(cell)
        case "cellMargin":
            // The margin of a cell. A file gives it as attributes on the
            // element, and a file of the specification gives it as child
            // elements, one per side, each with a margin attribute.
            guard cellUsesOwnMargin else { return }
            let sides = [
                element.intAttribute("left"), element.intAttribute("right"),
                element.intAttribute("top"), element.intAttribute("bottom")
            ]
            // A value past any page is the "not set" mark of the format.
            guard !sides.contains(where: { ($0 ?? 0) < 0 || ($0 ?? 0) > 1_000_000 }) else { return }
            guard var cell = currentCell() else { return }
            if let margin = Self.insets(
                left: element.intAttribute("left"),
                right: element.intAttribute("right"),
                top: element.intAttribute("top"),
                bottom: element.intAttribute("bottom")
            ) {
                cell.margin = margin
                setCurrentCell(cell)
            }
            cellMargin = Insets()
            marginTarget = .cell
            marginSidesRead = false
        case "inMargin":
            // The margin inside the cells of a table.
            guard case .table = contexts.last else { return }
            if let margin = Self.insets(
                left: element.intAttribute("left"),
                right: element.intAttribute("right"),
                top: element.intAttribute("top"),
                bottom: element.intAttribute("bottom")
            ) {
                tableInnerMargin = margin
                setCurrentTableMargin(inner: margin)
            } else {
                tableInnerMargin = Insets()
            }
            marginTarget = .tableInner
            marginSidesRead = false
        case "outMargin":
            // The margin outside a picture or a table.
            if pendingPicture != nil {
                pendingPicture?.placement.outerMargin = Self.insets(
                    left: element.intAttribute("left"),
                    right: element.intAttribute("right"),
                    top: element.intAttribute("top"),
                    bottom: element.intAttribute("bottom")
                ) ?? Insets()
                return
            }
            guard case .table = contexts.last else { return }
            if let margin = Self.insets(
                left: element.intAttribute("left"),
                right: element.intAttribute("right"),
                top: element.intAttribute("top"),
                bottom: element.intAttribute("bottom")
            ) {
                tableOuterMargin = margin
                setCurrentTableMargin(outer: margin)
            } else {
                tableOuterMargin = Insets()
            }
            marginTarget = .tableOuter
            marginSidesRead = false
        case "lef", "right", "top", "bottom":
            // One side of a margin. The side names the element, and the
            // value is in the margin attribute of it.
            let value = element.intAttribute("margin", default: 0)
            switch marginTarget {
            case .none:
                break
            case .cell:
                cellMargin.set(side: element.localName, value: .hwp(value))
                marginSidesRead = true
            case .tableInner:
                tableInnerMargin.set(side: element.localName, value: .hwp(value))
                marginSidesRead = true
            case .tableOuter:
                tableOuterMargin.set(side: element.localName, value: .hwp(value))
                marginSidesRead = true
            }
        case "caption":
            inCaption = true
            captionParagraphs = []
            captionSide = Self.captionSide(element.attribute("side", default: "BOTTOM"))
            let gap = element.intAttribute("gap", default: 0)
            let width = element.intAttribute("lastWidth", default: 0)
            let above = element.attribute("side", default: "BOTTOM") == "TOP"
            if pendingEquation != nil, pendingPicture == nil {
                pendingEquation?.captionGap = gap
            }
            if pendingPicture != nil {
                pendingPicture?.placement.captionGap = gap
                pendingPicture?.placement.captionWidth = width
                pendingPicture?.placement.captionAbove = above
            } else if case .table(var table) = contexts.last {
                table.placement.captionGap = gap
                table.placement.captionWidth = width
                table.placement.captionAbove = above
                contexts[contexts.count - 1] = .table(table)
            }
        case "pic":
            flushText()
            markUnits(8, visibleBefore: 0)
            // The picture names its image in one of two ways: the `img`
            // attribute of the picture itself, or the `binaryItemIDRef` of
            // the `hc:img` element inside it. The reader takes the second
            // when the file gives it. Section 6.2, step 5.
            pendingPicture = Picture(
                binaryID: element.attribute("img", default: ""),
                width: .hwp(element.intAttribute("width", default: 0)),
                height: .hwp(element.intAttribute("height", default: 0)),
                crop: Self.crop(of: element),
                isAnchored: element.attribute("textWrap", default: "around") != "none",
                wrapMode: element.attribute("textWrap", default: "SQUARE")
            )
        case "img":
            // `hc:img` names the binary item that holds the image. The
            // identifier is resolved through the manifest.
            guard element.namespace == HWPXNamespace.core else { return }
            if let reference = element.attribute("binaryItemIDRef"), !reference.isEmpty {
                pendingPicture?.binaryID = reference
            }
        case "lineseg":
            paragraphStack[paragraphStack.count - 1].lineSegments.append(
                LineSegment(
                    // A real file writes these names in lower case.
                    textPos: element.intAttribute("textpos")
                        ?? element.intAttribute("textPos", default: 0),
                    vertPos: element.intAttribute("vertpos")
                        ?? element.intAttribute("vertPos", default: 0),
                    vertSize: element.intAttribute("vertsize")
                        ?? element.intAttribute("vertSize", default: 0),
                    textHeight: element.intAttribute("textheight")
                        ?? element.intAttribute("textHeight", default: 0),
                    baseline: element.intAttribute("baseline", default: 0),
                    spacing: element.intAttribute("spacing", default: 0),
                    horzPos: element.intAttribute("horzpos")
                        ?? element.intAttribute("horzPos", default: 0),
                    horzSize: element.intAttribute("horzsize")
                        ?? element.intAttribute("horzSize", default: 0),
                    flags: element.intAttribute("flags", default: 0)
                )
            )
        case "fieldBegin":
            fieldStack.append(FieldContext(type: element.attribute("type", default: "")))
        case "footNote":
            noteNumber = element.intAttribute("number", default: 0)
            noteText = ""
            noteKind = .footnote
        case "endNote":
            noteNumber = element.intAttribute("number", default: 0)
            noteText = ""
            noteKind = .endnote
        case "hyperlink":
            flushText()
            appendInline(.hyperlink(Hyperlink(url: element.attribute("url", default: ""), text: "")))
        case "equation":
            flushText()
            pendingEquation = UnsupportedObject(
                elementName: element.name,
                text: element.attribute("equation", default: "")
            )
        default:
            break
        }
    }

    // MARK: - Text

    /// Hands the text collected so far to the model.
    ///
    /// The text element stays open while the parser is inside it, because a
    /// mark pen can sit inside the text and split it. Only the text that has
    /// been collected so far is handed over.
    private mutating func flushText() {
        guard inText else { return }
        defer { textBuffer = "" }
        guard !textBuffer.isEmpty else { return }

        if var memo = memoBuffer {
            memo.text += textBuffer
            memoBuffer = memo
            return
        }
        if noteKind != nil {
            noteText += textBuffer
            return
        }
        if case .hyperlink(var link)? = currentInlines().last {
            link.text += textBuffer
            var items = currentInlines()
            items[items.count - 1] = .hyperlink(link)
            setCurrentInlines(items)
            return
        }
        var props = runCharProps ?? CharProps(id: 0)
        if let markpenColor {
            props.shadeColor = markpenColor
        }
        appendInline(.text(Run(text: textBuffer, charProps: props, fonts: runFonts)))
    }

    // MARK: - Controls

    private mutating func handleControl(_ element: XMLElement) {
        flushText()
        let type = element.attribute("type", default: "")
        switch type {
        case "FIELD_BEGIN":
            fieldStack.append(FieldContext(type: element.attribute("fieldType", default: "MEMO")))
        case "FIELD_END":
            closeField()
        case "MEMO":
            memoBuffer = MemoBuilder()
        case "PAGE_NUM":
            appendInline(.field(Field(kind: "PAGE_NUM", text: element.attribute("pageNum", default: ""))))
        case "NEW_NUM":
            appendInline(.field(Field(kind: "NEW_NUM", text: element.attribute("newNum", default: ""))))
        default:
            break
        }
        if !fieldStack.isEmpty {
            fieldStack[fieldStack.count - 1].parameters[element.attribute("name", default: "")] =
                element.attribute("value", default: "")
        }
    }

    // MARK: - End

    private mutating func handleEnd(_ element: XMLElement) {
        let known = knownElements.contains(element.xmlName)
        if unknownDepth > 0 {
            // The parser is inside an unknown element. The end of a known
            // element inside it is not read either.
            if !known { unknownDepth = max(0, unknownDepth - 1) }
            return
        }
        if !known {
            unknownDepth = max(0, unknownDepth - 1)
            return
        }
        switch element.localName {
        case "header", "footer":
            let item = HeaderFooter(paragraphs: headerFooterParagraphs)
            if element.localName == "header" { headers.append(item) } else { footers.append(item) }
            headerFooterKind = nil
            headerFooterParagraphs = []
        case "t":
            textDepth -= 1
            flushText()
            if textDepth <= 0 {
                inText = false
                textDepth = 0
            }
        case "run":
            if let outer = runStack.popLast() {
                runCharProps = outer.0
                runFonts = outer.1
            } else {
                runCharProps = nil
                runFonts = [:]
            }
        case "equation":
            if let equation = pendingEquation {
                appendInline(.unsupported(equation))
            }
            pendingEquation = nil
        case "pic":
            // The picture closes here, so the image it names is known.
            if let picture = pendingPicture {
                appendInline(.picture(picture))
            }
            pendingPicture = nil
        case "p":
            closeParagraph()
        case "tr":
            closeRow()
        case "tc":
            closeCell()
            cellUsesOwnMargin = cellOwnMarginStack.popLast() ?? true
        case "tbl":
            closeTable()
        case "cellMargin":
            // The sides of the margin of the cell, when the file gives them
            // as child elements, are known now. A file that gives the
            // margin as attributes has already set it, so nothing is
            // written over it.
            if marginTarget == .cell, marginSidesRead, var cell = currentCell() {
                cell.margin = cellMargin
                setCurrentCell(cell)
            }
            marginTarget = .none
            marginSidesRead = false
            cellMargin = Insets()
        case "inMargin":
            if marginTarget == .tableInner, marginSidesRead {
                setCurrentTableMargin(inner: tableInnerMargin)
            }
            marginTarget = .none
            marginSidesRead = false
            tableInnerMargin = Insets()
        case "outMargin":
            if marginTarget == .tableOuter, marginSidesRead {
                setCurrentTableMargin(outer: tableOuterMargin)
            }
            marginTarget = .none
            marginSidesRead = false
            tableOuterMargin = Insets()
        case "caption":
            if !captionParagraphs.isEmpty {
                if pendingPicture != nil || pendingEquation != nil, !paragraphStack.isEmpty {
                    // The caption of a picture: its paragraphs stand beside
                    // the paragraph that holds the picture.
                    if captionSide == .top {
                        paragraphStack[paragraphStack.count - 1].leading += captionParagraphs
                    } else {
                        paragraphStack[paragraphStack.count - 1].trailing += captionParagraphs
                    }
                } else {
                    captions[captionSide] = captionParagraphs
                }
            }
            captionParagraphs = []
            inCaption = false
        case "stringParam":
            if realMemoDepth != nil, let name = parameterName {
                if name == "Author" {
                    memoBuffer?.author = parameterText
                } else if name == "CreateDateTime" {
                    memoBuffer?.date = parameterText
                }
            }
            parameterName = nil
            parameterText = ""
        case "fieldBegin":
            // The end of the memo of a real file: its paragraphs are read.
            if realMemoDepth != nil {
                if var builder = memoBuffer {
                    while builder.text.hasSuffix("\n") {
                        builder.text.removeLast()
                    }
                    appendInline(.memo(builder.build()))
                }
                memoBuffer = nil
                realMemoDepth = nil
            }
        case "fieldEnd":
            closeField()
        case "footNote", "endNote":
            closeNote()
        default:
            break
        }
    }

    private mutating func closeParagraph() {
        flushText()
        guard !paragraphStack.isEmpty else { return }
        let state = paragraphStack.removeLast()
        var paraProps = document.paraProps[state.paraPrID ?? -1] ?? ParaProps(id: 0)
        if state.pageBreak { paraProps.pageBreakBefore = true }
        if state.columnBreak { paraProps.columnBreakBefore = true }
        if let depth = realMemoDepth, paragraphStack.count >= depth {
            // A paragraph of a memo of a real file. Its text is in the memo
            // already, and it is not a paragraph of the body.
            if var memo = memoBuffer {
                memo.text += "\n"
                memoBuffer = memo
            }
            return
        }
        var built = Paragraph(
            properties: ParagraphProperties(
                paraProps: paraProps,
                styleName: document.styles[state.styleID ?? -1]?.name,
                styleID: state.styleID
            ),
            inlines: state.inlines,
            lineSegments: state.lineSegments
        )
        built.lineStarts = Self.lineStarts(state)
        built.isCaption = inCaption


        if inCaption {
            // The caption paragraphs belong to the table, not to the body.
            // The counter visits them through the table's captions.
            captionParagraphs.append(built)
            return
        }
        if noteKind != nil {
            // The paragraph belongs to the note. Its text was collected into
            // the note while it was read.
            return
        }
        if headerFooterKind != nil, paragraphStack.count >= headerFooterDepth {
            switch contexts.last {
            case .body, nil:
                headerFooterParagraphs.append(contentsOf: state.leading + [built] + state.trailing)
                return
            default:
                break
            }
        }
        for paragraph in state.leading + [built] + state.trailing {
            switch contexts.last {
            case .cell:
                cellParagraphs.append(paragraph)
            case .row, .table:
                break
            case .body, nil:
                bodyBlocks.append(.paragraph(paragraph))
            }
        }
    }

    /// Counts code units of the paragraph text, after a checkpoint of where
    /// the visible text stands. `visibleBefore` is the visible text that is
    /// collected but not yet handed to the paragraph.
    mutating func markUnits(_ count: Int, visibleBefore: Int) {
        guard !paragraphStack.isEmpty else { return }
        let index = paragraphStack.count - 1
        let visible = Paragraph.visibleLength(of: paragraphStack[index].inlines) + visibleBefore
        paragraphStack[index].checkpoints.append((paragraphStack[index].units, visible))
        paragraphStack[index].units += count
    }

    /// The line starts of the cached layout in the visible text. A line
    /// that starts inside a run of text is found from the checkpoint before
    /// it, one visible unit for each code unit of text.
    static func lineStarts(_ state: ParagraphState) -> [Int] {
        let total = Paragraph.visibleLength(of: state.inlines)
        return state.lineSegments.map { segment -> Int in
            let position = segment.textPos
            guard let checkpoint = state.checkpoints.last(where: { $0.unit <= position }) else { return 0 }
            return min(total, checkpoint.visible + max(0, position - checkpoint.unit))
        }
    }

    /// Appends an inline to the paragraph the parser is inside.
    mutating func appendInline(_ inline: Inline) {
        guard !paragraphStack.isEmpty else { return }
        paragraphStack[paragraphStack.count - 1].inlines.append(inline)
    }

    /// The inlines of the paragraph the parser is inside.
    private func currentInlines() -> [Inline] {
        paragraphStack.last?.inlines ?? []
    }

    private mutating func setCurrentInlines(_ value: [Inline]) {
        guard !paragraphStack.isEmpty else { return }
        paragraphStack[paragraphStack.count - 1].inlines = value
    }

    /// Closes a footnote or an endnote and puts it into the paragraph.
    private mutating func closeNote() {
        let note: Inline
        switch noteKind {
        case .some(.footnote):
            note = .footnote(Footnote(number: noteNumber, text: noteText))
        case .some(.endnote):
            note = .endnote(Endnote(number: noteNumber, text: noteText))
        case .none:
            return
        }
        appendInline(note)
        noteText = ""
        noteKind = nil
    }

    private mutating func closeField() {
        guard let field = fieldStack.popLast() else { return }
        if field.type == "MEMO", var builder = memoBuffer {
            builder.author = field.parameters["author"] ?? builder.author
            builder.date = field.parameters["date"] ?? builder.date
            builder.time = field.parameters["time"] ?? builder.time
            memoBuffer = nil
            appendInline(.memo(builder.build()))
        }
    }

    // MARK: - Result

    /// The blocks the parse produced.
    mutating func finish() -> [Block] {
        flushText()
        return bodyBlocks
    }

    static func captionSide(_ value: String) -> CaptionPosition {
        switch value {
        case "TOP", "LEFT", "RIGHT": return .top
        default: return .bottom
        }
    }

    /// The break mode of a table, from the `pageBreak` attribute of the
    /// table. A file that does not name a mode breaks between its rows, the
    /// mode that needs no rule in Word.
    static func tableBreak(_ value: String?) -> TableBreak {
        switch value {
        case "CELL": return .cell
        case "NONE": return .none
        default: return .table
        }
    }

    /// The vertical alignment of a cell, from the `vertAlign` attribute of
    /// the sublist of the cell.
    static func verticalAlignment(_ value: String?) -> VerticalAlignment {
        switch value {
        case "CENTER": return .center
        case "BOTTOM": return .bottom
        default: return .top
        }
    }

    /// The four sides of a margin, or nil when the file names no side at
    /// all.
    static func insets(
        left: Int?,
        right: Int?,
        top: Int?,
        bottom: Int?
    ) -> Insets? {
        guard left != nil || right != nil || top != nil || bottom != nil else { return nil }
        return Insets(
            left: .hwp(left ?? 0),
            right: .hwp(right ?? 0),
            top: .hwp(top ?? 0),
            bottom: .hwp(bottom ?? 0)
        )
    }

    /// The crop of a picture, from the `imgClip` of the element.
    ///
    /// The `imgClip` attribute holds the four edges of the part of the image
    /// the picture shows, from the left, the top, the right and the bottom,
    /// as four numbers separated by commas. A value that is not four numbers
    /// is not a crop, so the picture shows the whole image.
    ///
    /// The order of the four edges and their unit are not confirmed against
    /// a file that carries a crop. The reference sample has none, so the
    /// reading is defensive: a value the parser cannot read is no crop.
    static func crop(of element: XMLElement) -> PictureCrop? {
        guard let value = element.attribute("imgClip"), !value.isEmpty else { return nil }
        let parts = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 4 else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == 4 else { return nil }
        let crop = PictureCrop(
            left: .hwp(numbers[0]),
            top: .hwp(numbers[1]),
            right: .hwp(numbers[2]),
            bottom: .hwp(numbers[3])
        )
        return crop.isEmpty ? nil : crop
    }

    /// The caption a writer should use: the bottom one when there is one,
    /// otherwise the top one.
    static func primaryCaption(from captions: [CaptionPosition: [Paragraph]]) -> Caption? {
        guard let paragraphs = captions[.bottom] ?? captions[.top], !paragraphs.isEmpty else {
            return nil
        }
        let position = captions[.bottom] != nil ? CaptionPosition.bottom : .top
        return Caption(
            text: paragraphs.compactMap(\.plainText).joined(),
            position: position,
            paragraphs: paragraphs
        )
    }
}
