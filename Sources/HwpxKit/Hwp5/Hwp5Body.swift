// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads one `BodyText/Section` stream of a binary HWP 5.0 file into the
/// blocks of a section of the model.
///
/// The stream is a tree of records. A paragraph is a header record with
/// its text, its character shapes, its cached lines and its controls below
/// it. A control is a table, a picture, a section definition and so on, and
/// it may hold lists of paragraphs of its own, which is how a table holds
/// its cells and a cell holds a table.
///
/// The text of a paragraph is UTF 16. A code unit below 32 is a control
/// character. Some stand alone, and some take eight code units and point at
/// the next control record of the paragraph.
struct Hwp5BodyParser {
    /// The header part of the model, for the properties a paragraph names.
    let document: Document
    /// The keys of the binary items, by their place in the `DocInfo` list.
    let binaryKeys: [String]
    /// The name of the stream, for the report.
    let part: String

    /// The page setup the section definition gave.
    var page = PageSetup()
    /// The columns the column definition gave.
    var columns = ColumnSetup()
    /// The headers of the section.
    var headers: [HeaderFooter] = []
    /// The footers of the section.
    var footers: [HeaderFooter] = []
    /// What the reader met and did not carry over, with a count each.
    var notes: [String: Int] = [:]

    private var footnoteNumber = 0
    private var endnoteNumber = 0

    init(document: Document, binaryKeys: [String], part: String) {
        self.document = document
        self.binaryKeys = binaryKeys
        self.part = part
    }

    /// The control characters that take eight code units and point at a
    /// control record.
    private static let extendedControls: Set<UInt16> = [1, 2, 3, 11, 12, 14, 15, 16, 17, 18, 21, 22, 23]
    /// The control characters that take eight code units and stand alone.
    private static let inlineControls: Set<UInt16> = [4, 5, 6, 7, 8, 9, 19, 20]

    // MARK: - Blocks

    /// The blocks of the section.
    mutating func blocks(of root: Hwp5Node) -> [Block] {
        var result: [Block] = []
        for node in root.children where node.tag == Hwp5Tag.paraHeader {
            for paragraph in paragraphs(of: node) {
                result.append(.paragraph(paragraph))
            }
        }
        return result
    }

    /// The paragraphs of a list: every paragraph record in `nodes`.
    private mutating func paragraphs(in nodes: [Hwp5Node]) -> [Paragraph] {
        var result: [Paragraph] = []
        for node in nodes where node.tag == Hwp5Tag.paraHeader {
            result.append(contentsOf: paragraphs(of: node))
        }
        return result
    }

    /// The children of a control, split into lists and other records.
    ///
    /// A list is a list header record followed by its paragraph records,
    /// all on one level. A record that is neither ends the list before it.
    private static func groups(_ children: [Hwp5Node]) -> [(node: Hwp5Node, paragraphs: [Hwp5Node])] {
        var result: [(node: Hwp5Node, paragraphs: [Hwp5Node])] = []
        var inList = false
        for child in children {
            if child.tag == Hwp5Tag.listHeader {
                result.append((child, []))
                inList = true
            } else if child.tag == Hwp5Tag.paraHeader, inList, !result.isEmpty {
                result[result.count - 1].paragraphs.append(child)
            } else {
                result.append((child, []))
                inList = false
            }
        }
        return result
    }

    // MARK: - Paragraphs

    /// One paragraph record as paragraphs of the model.
    ///
    /// The result is more than one paragraph when the paragraph holds a
    /// picture with a caption: the caption paragraphs come before or after
    /// the paragraph of the picture, the same as the HWPX reader places
    /// them.
    private mutating func paragraphs(of node: Hwp5Node) -> [Paragraph] {
        let header = node.data
        let paraShapeID = header.u16(8)
        let styleID = header.u8(10)
        let breakKind = header.u8(11)

        var text: [UInt16] = []
        var controls: [Hwp5Node] = []
        var shapes: [(position: Int, id: Int)] = []
        var segments: [LineSegment] = []
        for child in node.children {
            switch child.tag {
            case Hwp5Tag.paraText:
                text = child.data.allUnits()
            case Hwp5Tag.paraCharShape:
                var offset = 0
                while offset + 8 <= child.data.count {
                    shapes.append((child.data.u32(offset), child.data.u32(offset + 4)))
                    offset += 8
                }
            case Hwp5Tag.paraLineSeg:
                var offset = 0
                while offset + 36 <= child.data.count {
                    segments.append(
                        LineSegment(
                            textPos: child.data.u32(offset),
                            vertPos: child.data.i32(offset + 4),
                            vertSize: child.data.i32(offset + 8),
                            textHeight: child.data.i32(offset + 12),
                            baseline: child.data.i32(offset + 16),
                            spacing: child.data.i32(offset + 20),
                            horzPos: child.data.i32(offset + 24),
                            horzSize: child.data.i32(offset + 28),
                            flags: child.data.u32(offset + 32)
                        )
                    )
                    offset += 36
                }
            case Hwp5Tag.paraRangeTag:
                note("a range tag of a paragraph, such as a highlight, is not read from a binary file")
            case Hwp5Tag.ctrlHeader:
                controls.append(child)
            default:
                break
            }
        }

        var inlines: [Inline] = []
        var leading: [Paragraph] = []
        var trailing: [Paragraph] = []
        var buffer: [UInt16] = []
        var shapeIndex = 0
        var currentShape = shapes.first?.id ?? 0
        var controlIndex = 0
        var index = 0
        // The place in the visible text of every code unit of the paragraph,
        // so the line starts of the cached layout can be found in it.
        var visibleAt = [Int](repeating: -1, count: text.count + 1)

        while index < text.count {
            visibleAt[index] = Paragraph.visibleLength(of: inlines) + buffer.count
            // A new character shape starts a new run.
            while shapeIndex < shapes.count, shapes[shapeIndex].position <= index {
                flush(&buffer, shape: currentShape, into: &inlines)
                currentShape = shapes[shapeIndex].id
                shapeIndex += 1
            }
            let unit = text[index]
            if unit >= 32 {
                buffer.append(unit)
                index += 1
                continue
            }
            if Self.extendedControls.contains(unit) {
                flush(&buffer, shape: currentShape, into: &inlines)
                let control = controlIndex < controls.count ? controls[controlIndex] : nil
                controlIndex += 1
                index += 8
                guard let control else { continue }
                apply(
                    control,
                    shape: currentShape,
                    inlines: &inlines,
                    leading: &leading,
                    trailing: &trailing
                )
                continue
            }
            if Self.inlineControls.contains(unit) {
                flush(&buffer, shape: currentShape, into: &inlines)
                if unit == 9 { inlines.append(.tab) }
                index += 8
                continue
            }
            switch unit {
            case 10:
                flush(&buffer, shape: currentShape, into: &inlines)
                inlines.append(.lineBreak)
            case 24:
                buffer.append(0x2D)
            case 30:
                buffer.append(0xA0)
            case 31:
                buffer.append(0x20)
            default:
                // The end of the paragraph and the unused characters.
                break
            }
            index += 1
        }
        flush(&buffer, shape: currentShape, into: &inlines)
        visibleAt[text.count] = Paragraph.visibleLength(of: inlines)

        var props = document.paraProps[paraShapeID] ?? ParaProps(id: paraShapeID)
        // Bit two of the break kind is a page break before the paragraph,
        // bit three a column break.
        if breakKind & 0x04 != 0 { props.pageBreakBefore = true }
        if breakKind & 0x08 != 0 { props.columnBreakBefore = true }
        var built = Paragraph(
            properties: ParagraphProperties(
                paraProps: props,
                styleName: document.styles[styleID]?.name,
                styleID: styleID
            ),
            inlines: inlines,
            lineSegments: segments
        )
        built.lineStarts = segments.map { segment -> Int in
            var position = min(max(0, segment.textPos), text.count)
            while position > 0, visibleAt[position] < 0 { position -= 1 }
            return max(0, visibleAt[position])
        }
        return leading + [built] + trailing
    }

    /// Hands the text collected so far to the paragraph as one run.
    private func flush(_ buffer: inout [UInt16], shape: Int, into inlines: inout [Inline]) {
        guard !buffer.isEmpty else { return }
        let text = String(decoding: buffer, as: UTF16.self)
        buffer.removeAll(keepingCapacity: true)
        inlines.append(.text(Run(text: text, charProps: document.charProps[shape] ?? CharProps(id: shape))))
    }

    private mutating func note(_ message: String) {
        notes[message, default: 0] += 1
    }

    // MARK: - Controls

    /// The four characters that name a control. The format stores them as
    /// a number, so they read backwards in the bytes.
    private static func identifier(of control: Hwp5Node) -> String {
        let data = control.data
        let bytes = [data.u8(3), data.u8(2), data.u8(1), data.u8(0)].map { UInt8(truncatingIfNeeded: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private mutating func apply(
        _ control: Hwp5Node,
        shape: Int,
        inlines: inout [Inline],
        leading: inout [Paragraph],
        trailing: inout [Paragraph]
    ) {
        let identifier = Self.identifier(of: control)
        switch identifier {
        case "secd":
            applySectionDefinition(control)
        case "cold":
            // Bits two through nine of the flags are the number of columns.
            let flags = control.data.u16(4)
            let count = (flags >> 2) & 0xFF
            columns = ColumnSetup(
                count: max(1, count),
                gap: .hwp(control.data.u16(6)),
                isEqualWidth: flags & (1 << 12) != 0
            )
        case "tbl ":
            inlines.append(.table(table(control)))
        case "gso ":
            let object = drawingObject(control)
            inlines.append(contentsOf: object.inlines)
            leading.append(contentsOf: object.leading)
            trailing.append(contentsOf: object.trailing)
        case "eqed":
            var script = ""
            if let record = control.firstChild(tag: Hwp5Tag.equation) {
                script = record.data.lengthString(4).text
            }
            inlines.append(.unsupported(UnsupportedObject(elementName: "hp:equation", text: script)))
        case "atno":
            // The number the editor counted for a picture, a table or an
            // equation. It is written as text with the look of its place.
            let number = String(control.data.u16(8))
            inlines.append(
                .text(Run(text: number, charProps: document.charProps[shape] ?? CharProps(id: shape)))
            )
        case "head", "foot":
            let listed = Self.groups(control.children)
                .filter { $0.node.tag == Hwp5Tag.listHeader }
                .flatMap { $0.paragraphs }
            let content = HeaderFooter(paragraphs: paragraphs(in: listed))
            if identifier == "head" {
                headers.append(content)
            } else {
                footers.append(content)
            }
        case "fn  ", "en  ":
            let listed = Self.groups(control.children)
                .filter { $0.node.tag == Hwp5Tag.listHeader }
                .flatMap { $0.paragraphs }
            let text = paragraphs(in: listed).map(\.plainText).joined(separator: "\n")
            if identifier == "fn  " {
                footnoteNumber += 1
                inlines.append(.footnote(Footnote(number: footnoteNumber, text: text)))
            } else {
                endnoteNumber += 1
                inlines.append(.endnote(Endnote(number: endnoteNumber, text: text)))
            }
        case "%hlk":
            // The text of the link is text of the paragraph and stays. The
            // address is in the control and is not carried over yet.
            note("the address of a hyperlink is not read from a binary file, its text is kept")
        case "pgnp":
            note("the place of the page number is not carried over")
        case "tcmt":
            note("a hidden comment is not carried over")
        case "form", "ole ":
            inlines.append(.unsupported(UnsupportedObject(elementName: "hp:" + identifier.trimmingCharacters(in: .whitespaces))))
        default:
            // A field, a bookmark, a new number and the other controls
            // that carry no content of their own. The text of a field is
            // text of the paragraph, so nothing is lost by passing by.
            if identifier == "%%me" {
                note("a memo is not read from a binary file")
            }
        }
    }

    /// The page of the section, from the page definition record below the
    /// section definition: the paper size, then the left, right, top and
    /// bottom margin, the header and footer distance and the gutter.
    private mutating func applySectionDefinition(_ control: Hwp5Node) {
        guard let record = control.firstChild(tag: Hwp5Tag.pageDef) else { return }
        let data = record.data
        let width = data.u32(0)
        let height = data.u32(4)
        let isLandscape = data.u32(36) & 0x1 != 0
        var setup = PageSetup()
        setup.width = .hwp(isLandscape ? height : width)
        setup.height = .hwp(isLandscape ? width : height)
        setup.orientation = isLandscape ? .landscape : .portrait
        setup.marginLeft = .hwp(data.u32(8))
        setup.marginRight = .hwp(data.u32(12))
        setup.marginTop = .hwp(data.u32(16))
        setup.marginBottom = .hwp(data.u32(20))
        setup.headerMargin = .hwp(data.u32(24))
        setup.footerMargin = .hwp(data.u32(28))
        setup.gutterMargin = .hwp(data.u32(32))
        page = setup
    }

    // MARK: - Objects

    /// The name of a wrap mode of an object, as an HWPX file writes it.
    private static func wrapMode(_ value: Int) -> String {
        switch value {
        case 1: return "TOP_AND_BOTTOM"
        case 2: return "BEHIND_TEXT"
        case 3: return "IN_FRONT_OF_TEXT"
        default: return "SQUARE"
        }
    }

    /// The place of an object across the page, as an HWPX file writes it.
    private static func horizontalAlign(_ value: Int) -> String {
        switch value {
        case 1: return "CENTER"
        case 2: return "RIGHT"
        case 3: return "INSIDE"
        case 4: return "OUTSIDE"
        default: return "LEFT"
        }
    }

    /// The place of an object that is not a character of the text, from
    /// the common part of its control record: the flags, the offsets and
    /// the room around it.
    private static func placement(_ common: Hwp5Bytes) -> Placement {
        let flags = common.u32(4)
        var result = Placement()
        result.isInline = flags & 0x1 != 0
        switch (flags >> 3) & 0x3 {
        case 0: result.verticalReference = "PAPER"
        case 1: result.verticalReference = "PAGE"
        default: result.verticalReference = "PARA"
        }
        result.verticalAlign = ["TOP", "CENTER", "BOTTOM", "INSIDE", "OUTSIDE"][min(4, (flags >> 5) & 0x7)]
        switch (flags >> 8) & 0x3 {
        case 0: result.horizontalReference = "PAPER"
        case 1: result.horizontalReference = "PAGE"
        case 2: result.horizontalReference = "COLUMN"
        default: result.horizontalReference = "PARA"
        }
        result.horizontalAlign = horizontalAlign((flags >> 10) & 0x7)
        result.wrap = wrapMode((flags >> 21) & 0x7)
        result.verticalOffset = common.i32(8)
        result.horizontalOffset = common.i32(12)
        result.outerMargin = Insets(
            left: .hwp(common.u16(28)),
            right: .hwp(common.u16(30)),
            top: .hwp(common.u16(32)),
            bottom: .hwp(common.u16(34))
        )
        return result
    }

    /// The gap and the width of a caption, from its list header.
    private static func captionBox(_ list: Hwp5Node, into placement: inout Placement) {
        placement.captionGap = list.data.u16(16)
        placement.captionWidth = list.data.u32(18)
        placement.captionAbove = (list.data.u32(8) & 0x3) == 2
    }

    /// Where a caption sits. The format knows left, right, top and bottom,
    /// and the model knows top and bottom, so only the bottom one is below.
    private static func captionPosition(_ list: Hwp5Node) -> CaptionPosition {
        (list.data.u32(8) & 0x3) == 3 ? .bottom : .top
    }

    /// A table control.
    ///
    /// The control record carries the size and the place of the table. Its
    /// children are the caption lists, then the table record, then one list
    /// per cell. The list header of a cell carries the place, the span, the
    /// size, the margin and the border fill of the cell.
    private mutating func table(_ control: Hwp5Node) -> Table {
        let common = control.data
        let flags = common.u32(4)
        var result = Table()
        result.width = .hwp(common.u32(16))
        result.height = .hwp(common.u32(20))
        result.anchor = Anchor(isInline: flags & 0x1 != 0, wrapMode: Self.wrapMode((flags >> 21) & 0x7))
        result.anchor.horizontalAlign = Self.horizontalAlign((flags >> 10) & 0x7)
        result.outerMargin = Insets(
            left: .hwp(common.u16(28)),
            right: .hwp(common.u16(30)),
            top: .hwp(common.u16(32)),
            bottom: .hwp(common.u16(34))
        )
        result.placement = Self.placement(common)

        var captions: [CaptionPosition: [Paragraph]] = [:]
        var cells: [TableCell] = []
        var sawTableRecord = false
        for group in Self.groups(control.children) {
            let data = group.node.data
            if group.node.tag == Hwp5Tag.table {
                sawTableRecord = true
                let tableFlags = data.u32(0)
                switch tableFlags & 0x3 {
                case 1: result.pageBreak = .cell
                case 2: result.pageBreak = .table
                default: result.pageBreak = .none
                }
                result.repeatHeader = tableFlags & 0x4 != 0
                result.rowCount = data.u16(4)
                result.columnCount = data.u16(6)
                result.innerMargin = Insets(
                    left: .hwp(data.u16(10)),
                    right: .hwp(data.u16(12)),
                    top: .hwp(data.u16(14)),
                    bottom: .hwp(data.u16(16))
                )
                let borderFillID = data.u16(18 + 2 * result.rowCount)
                result.borderFillID = borderFillID == 0 ? nil : borderFillID
            } else if group.node.tag == Hwp5Tag.listHeader, !sawTableRecord {
                let position = Self.captionPosition(group.node)
                Self.captionBox(group.node, into: &result.placement)
                var caption = paragraphs(in: group.paragraphs)
                for index in caption.indices { caption[index].isCaption = true }
                captions[position, default: []].append(contentsOf: caption)
            } else if group.node.tag == Hwp5Tag.listHeader {
                let listFlags = data.u32(4)
                var cell = TableCell(
                    row: data.u16(10),
                    column: data.u16(8),
                    rowSpan: max(1, data.u16(14)),
                    columnSpan: max(1, data.u16(12)),
                    width: .hwp(data.u32(16)),
                    height: .hwp(data.u32(20))
                )
                switch (listFlags >> 5) & 0x3 {
                case 1: cell.verticalAlign = .center
                case 2: cell.verticalAlign = .bottom
                default: cell.verticalAlign = .top
                }
                // Bit 16 says the cell has a margin of its own. Without
                // it the margin of the table holds.
                if listFlags & (1 << 16) != 0 {
                    cell.margin = Insets(
                        left: .hwp(data.u16(24)),
                        right: .hwp(data.u16(26)),
                        top: .hwp(data.u16(28)),
                        bottom: .hwp(data.u16(30))
                    )
                }
                cell.isHeader = listFlags & (1 << 18) != 0
                let borderFillID = data.u16(32)
                cell.borderFillID = borderFillID == 0 ? nil : borderFillID
                cell.paragraphs = paragraphs(in: group.paragraphs)
                cells.append(cell)
            }
        }
        result.cells = cells
        let lastRow = cells.map { $0.row + $0.rowSpan }.max() ?? 0
        let lastColumn = cells.map { $0.column + $0.columnSpan }.max() ?? 0
        result.rowCount = max(result.rowCount, lastRow)
        result.columnCount = max(result.columnCount, lastColumn)
        result.captions = captions
        if let below = captions[.bottom], !below.isEmpty {
            result.caption = Caption(
                text: below.map(\.plainText).joined(),
                position: .bottom,
                paragraphs: below
            )
        } else if let above = captions[.top], !above.isEmpty {
            result.caption = Caption(
                text: above.map(\.plainText).joined(),
                position: .top,
                paragraphs: above
            )
        }
        return result
    }

    /// A drawing object control: a picture, a group of pictures, or a
    /// shape.
    ///
    /// A picture becomes a picture of the model. The caption of the object
    /// becomes paragraphs before or after the paragraph of the object. The
    /// text inside a shape, such as a text box, becomes paragraphs after
    /// it, so no text is lost, and the shape itself is reported.
    private mutating func drawingObject(
        _ control: Hwp5Node
    ) -> (inlines: [Inline], leading: [Paragraph], trailing: [Paragraph]) {
        let common = control.data
        let flags = common.u32(4)
        let isInline = flags & 0x1 != 0
        var inlines: [Inline] = []
        var leading: [Paragraph] = []
        var trailing: [Paragraph] = []

        // The caption is a list directly below the control.
        var shapeRoots: [Hwp5Node] = []
        var objectPlacement = Self.placement(common)
        for group in Self.groups(control.children) {
            if group.node.tag == Hwp5Tag.listHeader {
                Self.captionBox(group.node, into: &objectPlacement)
                var caption = paragraphs(in: group.paragraphs)
                for index in caption.indices { caption[index].isCaption = true }
                if Self.captionPosition(group.node) == .top {
                    leading.append(contentsOf: caption)
                } else {
                    trailing.append(contentsOf: caption)
                }
            } else {
                shapeRoots.append(group.node)
            }
        }

        // The pictures and the text below the shape records.
        var pictureNodes: [(node: Hwp5Node, parent: Hwp5Node?, isTop: Bool)] = []
        var textLists: [[Hwp5Node]] = []
        var pending: [(node: Hwp5Node, parent: Hwp5Node?, isTop: Bool)] = []
        for root in shapeRoots.reversed() {
            pending.append((node: root, parent: nil, isTop: true))
        }
        while let item = pending.popLast() {
            if item.node.tag == Hwp5Tag.shapePicture {
                pictureNodes.append((node: item.node, parent: item.parent, isTop: item.isTop))
            }
            for group in Self.groups(item.node.children) where group.node.tag == Hwp5Tag.listHeader {
                textLists.append(group.paragraphs)
            }
            let isShape = item.node.tag == Hwp5Tag.shapeComponent
            for child in item.node.children.reversed() where child.tag != Hwp5Tag.paraHeader {
                let parent: Hwp5Node? = isShape ? item.node : item.parent
                let isTop: Bool = isShape ? (item.parent == nil) : item.isTop
                pending.append((node: child, parent: parent, isTop: isTop))
            }
        }

        for item in pictureNodes {
            let place = item.node.data.u16(71)
            let key = place >= 1 && place <= binaryKeys.count ? binaryKeys[place - 1] : ""
            var width = common.u32(16)
            var height = common.u32(20)
            if pictureNodes.count > 1, let parent = item.parent {
                // A picture inside a group has its own size in its shape
                // record. The record of the outermost shape names its kind
                // twice, so its size sits four bytes later.
                let base = item.isTop ? 28 : 24
                width = parent.data.u32(base)
                height = parent.data.u32(base + 4)
            }
            var picture = Picture(
                binaryID: key,
                width: .hwp(width),
                height: .hwp(height),
                isAnchored: !isInline,
                wrapMode: Self.wrapMode((flags >> 21) & 0x7)
            )
            picture.horizontalAlign = Self.horizontalAlign((flags >> 10) & 0x7)
            picture.placement = objectPlacement
            if pictureNodes.count > 1 {
                // A picture of a group is placed by the group, so it is a
                // character of the text in the paragraph of the group.
                picture.placement.isInline = true
            }
            inlines.append(.picture(picture))
        }
        if pictureNodes.count > 1 {
            note("a group of pictures is written as pictures one after another")
        }

        for list in textLists {
            trailing.append(contentsOf: paragraphs(in: list))
        }
        if pictureNodes.isEmpty {
            if textLists.isEmpty {
                inlines.append(.unsupported(UnsupportedObject(elementName: "hp:drawing")))
            } else {
                note("a text box is written as paragraphs, its frame is not drawn")
            }
        }
        return (inlines, leading, trailing)
    }
}
