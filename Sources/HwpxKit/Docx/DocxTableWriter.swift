// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The grid of a table. Section 7.
///
/// The solver is shared with the layout engine, so the DOCX writer and the
/// PDF engine agree on the columns of a table. The grid of the DOCX writer
/// counts in twips and the shared grid counts in HWP units, so the widths
/// are converted here.
public struct DocxTableGrid {
    /// The width of each column, in twips.
    public var widths: [Int]
    /// The number of columns.
    public var columnCount: Int

    public init(widths: [Int], columnCount: Int) {
        self.widths = widths
        self.columnCount = columnCount
    }

    /// The grid of a table, in twips.
    public static func solve(for table: Table) -> DocxTableGrid {
        let grid = TableGrid.solve(for: table)
        return DocxTableGrid(
            widths: grid.widths.map { DocxUnits.twips(fromHwp: $0) },
            columnCount: grid.columnCount
        )
    }
}

/// The table writer of the DOCX writer. Section 7.
///
/// A table in the format nests in a paragraph, WordprocessingML does not.
/// The body writer splits the paragraph around the table and the table
/// writer writes the grid, the rows and the cells.
public enum DocxTableWriter {
    /// Writes a table.
    ///
    /// - Parameters:
    ///   - writer: the writer of the body.
    ///   - table: the table to write.
    ///   - document: the document the table belongs to.
    ///   - context: the state of the writer.
    public static func write(
        _ writer: inout XmlWriter,
        _ table: Table,
        document: Document,
        context: DocxContext,
        hostAlignment: TextAlignment? = nil,
        hostIndent: Int = 0
    ) {
        let grid = DocxTableGrid.solve(for: table)
        context.tables += 1
        let laidOut = isLaidOut(table)
        if !table.anchor.isInline, !laidOut {
            // The specification asks for a warning: the table keeps its place in
            // the text, so nothing is lost, but the float is gone.
            context.warnings.append("table floats on the page and is written inline")
        }
        // The caption above the table comes before it, the caption below it
        // comes after it.
        writeCaptions(&writer, table.captions[.top], keepsNext: true, document: document, context: context)
        writer.begin("w:tbl")
        // A table in the text sits where its paragraph puts it, and a
        // floating table sits where its own setting puts it.
        var across: String?
        if table.anchor.isInline {
            switch hostAlignment {
            case .some(.center): across = "center"
            case .some(.right): across = "right"
            default: across = nil
            }
        } else {
            switch table.anchor.horizontalAlign {
            case "CENTER": across = "center"
            case "RIGHT", "OUTSIDE": across = "right"
            default: across = nil
            }
        }
        var indent = laidOut && across == nil && !table.placement.isInline
            ? DocxUnits.twips(fromHwp: table.placement.outerMargin.left.hwpUnits)
            : nil
        // A table in the text of a paragraph that is not laid out starts at
        // the left indent of the paragraph, as Hangul draws it.
        if !laidOut, across == nil, table.anchor.isInline, hostIndent != 0 {
            indent = DocxUnits.twips(fromHwp: hostIndent)
        }
        context.layout.tables.append(frame(for: table, laidOut: laidOut, alignment: across, context: context))
        defer { context.layout.tables.removeLast() }
        writeTableProperties(&writer, table, grid: grid, document: document, alignment: across, indent: indent)
        writeGrid(&writer, grid)
        // The rows come from the cells, because the row count of the model
        // counts the header row of the format as a row of its own.
        let rows = rowNumbers(of: table)
        let headerRows = headerRows(of: table)
        // The caption below the table stays with the last row of the table,
        // so that row keeps with what follows it.
        let lastRow = rows.last
        let hasBottomCaption = !(table.captions[.bottom] ?? []).isEmpty
        for row in rows {
            writeRow(
                &writer, table, row: row, grid: grid,
                headerRows: headerRows, document: document, context: context,
                keepsNext: keepsNext(table: table, row: row, lastRow: lastRow, hasBottomCaption: hasBottomCaption)
            )
        }
        writer.end()
        writeCaptions(&writer, table.captions[.bottom], keepsNext: false, document: document, context: context)
    }

    /// Whether the paragraphs of a row stay with what follows the row.
    ///
    /// Two rules ask for the rule. The none break mode keeps the paragraphs
    /// of the whole table with the table, so a page break does not cut the
    /// table from the paragraph that follows it. The caption below a table
    /// stays with the table, so the last row of the table keeps with the
    /// caption that comes after it.
    private static func keepsNext(
        table: Table,
        row: Int,
        lastRow: Int?,
        hasBottomCaption: Bool
    ) -> Bool {
        if table.pageBreak == .none { return true }
        return hasBottomCaption && row == lastRow
    }

    /// The height of a row, in twips.
    ///
    /// The height of a row is the height of its tallest cell. The rule is
    /// `atLeast`, so the row grows when the content needs more room.
    private static func rowHeight(_ table: Table, row: Int) -> Int? {
        var height = 0
        // A cell merged over rows is as tall as all of them, so only the
        // cells of one row give the height of the row; a row that has none
        // takes its share of the merged cells.
        let single = table.cells(inRow: row).filter { $0.rowSpan <= 1 }
        for cell in single {
            let twips = DocxUnits.twips(fromHwp: cell.height.hwpUnits)
            if twips > height { height = twips }
        }
        if single.isEmpty {
            for cell in table.cells where cell.row <= row && row < cell.row + cell.rowSpan {
                let twips = DocxUnits.twips(fromHwp: cell.height.hwpUnits / max(1, cell.rowSpan))
                if twips > height { height = twips }
            }
        }
        return height > 0 ? height : nil
    }

    /// Whether a row is a header row.
    ///
    /// A row is a header row when its cells say so, or when it is the
    /// first row of a table that repeats its header and the cells do not
    /// say otherwise.
    private static func isHeaderRow(_ table: Table, row: Int) -> Bool {
        let cells = table.cells(inRow: row)
        if cells.isEmpty { return row == 0 }
        if cells.contains(where: { $0.isHeader }) { return true }
        return row == 0 && !cells.contains(where: { !$0.isHeader })
    }

    /// The rows that carry the header of a table.
    ///
    /// Word repeats the header of a table on every page when the leading
    /// rows carry `w:tblHeader`. A row further down the table cannot be a
    /// header row, so the header is the run of leading rows whose cells
    /// say they are header cells.
    private static func headerRows(of table: Table) -> Set<Int> {
        guard table.repeatHeader else { return [] }
        var rows = Set<Int>()
        for row in rowNumbers(of: table) {
            guard isHeaderRow(table, row: row) else { break }
            rows.insert(row)
        }
        return rows
    }

    /// The numbers of the rows that have cells.
    ///
    /// The model counts the header row of the format as a row of its own,
    /// so the writer takes the rows from the cells, which carry the truth.
    /// A row a cell merges down reaches has no cell of its own, so it comes
    /// from the span of that cell.
    private static func rowNumbers(of table: Table) -> [Int] {
        var numbers = Set(table.cells.map { $0.row })
        for cell in table.cells where cell.rowSpan > 1 {
            for extra in 1..<cell.rowSpan {
                numbers.insert(cell.row + extra)
            }
        }
        return numbers.sorted()
    }

    /// The width of the table, in twips.
    ///
    /// The document gives the width of the table or the widths of its
    /// columns, so the writer takes the sum of the columns when the table
    /// itself has no width.
    private static func tableWidth(_ table: Table, grid: DocxTableGrid) -> Int {
        let given = DocxUnits.twips(fromHwp: table.width.hwpUnits)
        if given > 0 { return given }
        return grid.widths.reduce(0, +)
    }

    /// The paragraphs of a caption.
    ///
    /// The caption above a table stays with the table, so it carries
    /// `w:keepNext`. The caption below a table is kept with the table by
    /// the rule on the last row of the table, so it carries nothing itself.
    private static func writeCaptions(
        _ writer: inout XmlWriter,
        _ paragraphs: [Paragraph]?,
        keepsNext: Bool,
        document: Document,
        context: DocxContext
    ) {
        guard let paragraphs, !paragraphs.isEmpty else { return }
        let bodyWriter = DocxBodyWriter(document: document, context: context)
        if paragraphs.contains(where: { !$0.lineSegments.isEmpty }) {
            bodyWriter.writeParagraphs(&writer, paragraphs)
            return
        }
        for paragraph in paragraphs {
            var props = document.writtenParaProps(of: paragraph) ?? ParaProps(id: 0)
            if keepsNext { props.keepWithNext = true }
            bodyWriter.writeParagraph(
                &writer,
                inlines: paragraph.inlines,
                paragraphProperties: props,
                styleID: paragraph.properties.styleID
            )
        }
    }

    /// The properties of the table.
    private static func writeTableProperties(
        _ writer: inout XmlWriter,
        _ table: Table,
        grid: DocxTableGrid,
        document: Document,
        alignment: String? = nil,
        indent: Int? = nil
    ) {
        var properties = DocxProperties(name: "w:tblPr", order: DocxSchema.tableProperties)
        if let alignment {
            properties.add("w:jc", "<w:jc w:val=\"\(alignment)\"/>")
        }
        if let indent {
            properties.add("w:tblInd", "<w:tblInd w:w=\"\(indent)\" w:type=\"dxa\"/>")
        }
        let width = tableWidth(table, grid: grid)
        properties.add("w:tblW", "<w:tblW w:w=\"\(max(1, width))\" w:type=\"dxa\"/>")
        properties.add("w:tblLayout", "<w:tblLayout w:type=\"fixed\"/>")
        if let borderFillID = table.borderFillID, let fill = document.borderFills[borderFillID] {
            if hasBorder(fill) {
                let borders = borderElement(name: "w:tblBorders", order: DocxSchema.tableBorders, fill: fill)
                properties.add("w:tblBorders", borders)
            }
            if let color = fill.fillColor {
                properties.add("w:shd", "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(DocxRunWriter.fill(color))\"/>")
            }
        }
        properties.add("w:tblCellMar", marginElement(name: "w:tblCellMar", table.innerMargin))
        writer.writeRaw(properties.xml)
    }

    /// The margin element of a set of sides.
    ///
    /// The name is `w:tblCellMar` for the margin of every cell of a table,
    /// and `w:tcMar` for the margin of one cell.
    private static func marginElement(name: String, _ margin: Insets) -> String {
        var element = DocxProperties(name: name, order: ["w:top", "w:left", "w:bottom", "w:right"])
        element.add("w:top", "<w:top w:w=\"\(DocxUnits.twips(fromHwp: margin.top.hwpUnits))\" w:type=\"dxa\"/>")
        element.add("w:left", "<w:left w:w=\"\(DocxUnits.twips(fromHwp: margin.left.hwpUnits))\" w:type=\"dxa\"/>")
        element.add("w:bottom", "<w:bottom w:w=\"\(DocxUnits.twips(fromHwp: margin.bottom.hwpUnits))\" w:type=\"dxa\"/>")
        element.add("w:right", "<w:right w:w=\"\(DocxUnits.twips(fromHwp: margin.right.hwpUnits))\" w:type=\"dxa\"/>")
        return element.xml
    }

    /// The grid of the table.
    private static func writeGrid(_ writer: inout XmlWriter, _ grid: DocxTableGrid) {
        writer.begin("w:tblGrid")
        for width in grid.widths {
            writer.element("w:gridCol", "", [("w:w", String(width))])
        }
        writer.end()
    }

    /// One row of the table.
    private static func writeRow(
        _ writer: inout XmlWriter,
        _ table: Table,
        row: Int,
        grid: DocxTableGrid,
        headerRows: Set<Int>,
        document: Document,
        context: DocxContext,
        keepsNext: Bool
    ) {
        writer.begin("w:tr")
        var properties = DocxProperties(name: "w:trPr", order: DocxSchema.rowProperties)
        switch table.pageBreak {
        case .cell:
            // The cell break mode breaks the table inside a cell, so a row
            // must stay whole on a page.
            properties.add("w:cantSplit", "<w:cantSplit/>")
        case .none:
            // The none break mode does not break the table at all, so a row
            // must stay whole and the paragraphs of the table must stay
            // with it.
            properties.add("w:cantSplit", "<w:cantSplit/>")
        case .table:
            // The table break mode breaks the table between its rows, so
            // Word needs no rule.
            break
        }
        if let frame = context.layout.tables.last, frame.laidOut, let laid = frame.rowHeights[row], laid.height > 0 {
            // The fixed layout: the height the editor gave the row, exact
            // when the content of every cell fits in it.
            let rule = laid.exact ? "exact" : "atLeast"
            properties.add("w:trHeight", "<w:trHeight w:val=\"\(DocxUnits.twips(fromHwp: laid.height))\" w:hRule=\"\(rule)\"/>")
        } else if let height = rowHeight(table, row: row) {
            // The height of the row is the height of its tallest cell, and
            // the row grows when the content needs more room.
            properties.add("w:trHeight", "<w:trHeight w:val=\"\(height)\" w:hRule=\"atLeast\"/>")
        }
        if headerRows.contains(row) {
            // The leading rows of a table that repeats its header repeat on
            // every page. A row further down is not a header row, so it
            // does not carry the rule.
            properties.add("w:tblHeader", "<w:tblHeader/>")
        }
        if !properties.isEmpty {
            writer.writeRaw(properties.xml)
        }
        writeCells(
            &writer, table, row: row, grid: grid, document: document, context: context,
            keepsNext: keepsNext
        )
        writer.end()
    }

    /// The cells of a row.
    ///
    /// Every row accounts for every grid column. A column a cell of the row
    /// does not reach is covered by a cell of the row above that merges
    /// down, so the row takes an empty cell that continues the merge.
    private static func writeCells(
        _ writer: inout XmlWriter,
        _ table: Table,
        row: Int,
        grid: DocxTableGrid,
        document: Document,
        context: DocxContext,
        keepsNext: Bool
    ) {
        let cells = table.cells(inRow: row).sorted { $0.column < $1.column }
        // The columns the cells of the rows above cover with a merge.
        let covered = coveredColumns(of: table, aboveRow: row)
        var column = 0
        var index = 0
        while column < grid.columnCount {
            if covered.contains(column) {
                // The column belongs to a cell of the row above that merges
                // down, so the row takes an empty cell that continues it.
                writeCell(
                    &writer,
                    table: table,
                    row: row,
                    cell: nil,
                    column: column,
                    grid: grid,
                    document: document,
                    context: context,
                    isVerticalMergeContinuation: true,
                    keepsNext: keepsNext
                )
                column += 1
                continue
            }
            guard index < cells.count else {
                // The row has no cell for the column. Word needs a cell for
                // every column of the grid, so the row takes an empty one.
                writeCell(
                    &writer,
                    table: table,
                    row: row,
                    cell: nil,
                    column: column,
                    grid: grid,
                    document: document,
                    context: context,
                    isVerticalMergeContinuation: false,
                    keepsNext: keepsNext
                )
                column += 1
                continue
            }
            let cell = cells[index]
            index += 1
            writeCell(
                &writer,
                table: table,
                row: row,
                cell: cell,
                column: column,
                grid: grid,
                document: document,
                context: context,
                isVerticalMergeContinuation: false,
                keepsNext: keepsNext
            )
            column += cell.columnSpan
        }
    }

    /// The columns the cells of the rows above cover with a vertical merge.
    ///
    /// A cell that merges down covers its columns in the rows below it, and
    /// every one of those rows needs an empty cell that continues the merge.
    private static func coveredColumns(of table: Table, aboveRow row: Int) -> Set<Int> {
        var covered = Set<Int>()
        for cell in table.cells where cell.rowSpan > 1 {
            guard row > cell.row, row < cell.row + cell.rowSpan else { continue }
            for offset in 0..<cell.columnSpan {
                covered.insert(cell.column + offset)
            }
        }
        return covered
    }

    /// One cell of a row.
    private static func writeCell(
        _ writer: inout XmlWriter,
        table: Table,
        row: Int,
        cell: TableCell?,
        column: Int,
        grid: DocxTableGrid,
        document: Document,
        context: DocxContext,
        isVerticalMergeContinuation: Bool,
        keepsNext: Bool
    ) {
        // The counts follow the reader: a cell of the document counts once,
        // and a cell the writer adds for the grid of Word does not count.
        let isDocumentCell = cell != nil && !isVerticalMergeContinuation
        if isDocumentCell { context.cells += 1 }
        if let cell, isDocumentCell, cell.columnSpan > 1 || cell.rowSpan > 1 {
            context.mergedCells += 1
        }
        writer.begin("w:tc")
        var properties = DocxProperties(name: "w:tcPr", order: DocxSchema.cellProperties)
        let width = cell.map { DocxUnits.twips(fromHwp: $0.width.hwpUnits) } ?? grid.widths[column]
        var widthXML = "<w:tcW w:w=\"\(max(1, width))\" w:type=\"dxa\"/>"
        if let cell, cell.columnSpan > 1 {
            // A cell that merges over columns spans them in the grid.
            widthXML = "<w:tcW w:w=\"\(max(1, width))\" w:type=\"dxa\"/>"
            properties.add("w:gridSpan", "<w:gridSpan w:val=\"\(cell.columnSpan)\"/>")
        }
        properties.add("w:tcW", widthXML)
        if isVerticalMergeContinuation {
            // The cell continues the merge of the row above.
            properties.add("w:vMerge", "<w:vMerge/>")
        } else if let cell, cell.rowSpan > 1 {
            properties.add("w:vMerge", "<w:vMerge w:val=\"restart\"/>")
        }
        // A cell that continues a merge carries the borders of the cell it
        // continues: Word draws the sides of every cell of a merge.
        let bordered = cell ?? (isVerticalMergeContinuation ? coveringCell(of: table, row: row, column: column) : nil)
        if let bordered, let borderFillID = bordered.borderFillID, let fill = document.borderFills[borderFillID] {
            let sides = cellBorders(bordered, fill: fill, table: table, row: row, document: document)
            if hasBorder(sides) {
                properties.add("w:tcBorders", borderElement(name: "w:tcBorders", order: DocxSchema.cellBorders, fill: sides))
            }
        }
        if let cell, let borderFillID = cell.borderFillID, let fill = document.borderFills[borderFillID] {
            if let color = fill.fillColor {
                properties.add("w:shd", "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(DocxRunWriter.fill(color))\"/>")
            }
        }
        if let cell {
            let frame = context.layout.tables.last
            // In a laid out table of known row heights the content of a cell
            // starts where the editor put it: Word cannot center content
            // that, with the spacing of its last line, is taller than the
            // cell, so the place is the top margin of the cell.
            let placed = frame.flatMap { $0.laidOut ? placedMargin(cell, frame: $0) : nil }
            let shared = frame.flatMap { $0.laidOut ? $0.rowMarginTops[cell.row] : nil }
            if placed == nil {
                switch cell.verticalAlign {
                case .top: break
                case .center: properties.add("w:vAlign", "<w:vAlign w:val=\"center\"/>")
                case .bottom: properties.add("w:vAlign", "<w:vAlign w:val=\"bottom\"/>")
                }
            }
            if let frame, frame.laidOut {
                var margin = cellMargin(cell, frame: frame)
                if let shared { margin.top = .hwp(shared) }
                // Word adds the bottom margin of a cell to a row of exact
                // height. The layout places the content from the top, so a
                // laid out cell needs no bottom margin.
                margin.bottom = .hwp(0)
                properties.add("w:tcMar", marginElement(name: "w:tcMar", margin))
            } else if let margin = cell.margin {
                // The cell has a margin of its own, which takes the place of
                // the margin of the table for that cell.
                properties.add("w:tcMar", marginElement(name: "w:tcMar", margin))
            }
        } else if let frame = context.layout.tables.last, frame.laidOut {
            // A cell the writer adds has no content, and its bottom margin
            // would make Word grow the row as well.
            var margin = frame.innerMargin
            margin.bottom = .hwp(0)
            properties.add("w:tcMar", marginElement(name: "w:tcMar", margin))
        }
        writer.writeRaw(properties.xml)
        writeCellContent(
            &writer,
            cell: isVerticalMergeContinuation ? nil : cell,
            document: document,
            context: context,
            keepsNext: keepsNext
        )
        writer.end()
    }

    /// The content of a cell.
    ///
    /// Every cell holds at least one paragraph, because Word rejects a cell
    /// without one. A cell that holds a nested table ends with an empty
    /// paragraph, because Word needs a paragraph after a table in a cell.
    private static func writeCellContent(
        _ writer: inout XmlWriter,
        cell: TableCell?,
        document: Document,
        context: DocxContext,
        keepsNext: Bool
    ) {
        let bodyWriter = DocxBodyWriter(document: document, context: context)
        guard let cell, !cell.paragraphs.isEmpty else {
            // A paragraph Word needs, not a paragraph of the document.
            writer.begin("w:p")
            writer.end()
            return
        }
        if let frame = context.layout.tables.last, frame.laidOut {
            // The fixed layout: the lines of the cell at the places the
            // editor gave them, in a container of their own.
            let margin = cell.margin ?? frame.innerMargin
            let column = min(cell.column, max(0, frame.columnLefts.count - 1))
            let span = frame.columnWidths.dropFirst(column).prefix(max(1, cell.columnSpan)).reduce(0, +)
            let left = (frame.columnLefts.isEmpty ? 0 : frame.columnLefts[column]) + margin.left.hwpUnits
            let width = max(0, span - margin.left.hwpUnits - margin.right.hwpUnits)
            let top = frame.rowTops[cell.row].map { $0 + margin.top.hwpUnits }
            context.layout.enter(pageTop: top, pageLeft: left, width: width)
            let lead = Self.lead(of: cell, frame: frame)
            if lead > 0 { context.layout.advance(to: -lead) }
            bodyWriter.writeParagraphs(&writer, cell.paragraphs, keepsNext: keepsNext)
            context.layout.leave()
            let endsWithTable = cell.paragraphs.last?.inlines.contains { inline in
                if case .table = inline { return true }
                return false
            } ?? false
            if endsWithTable {
                // Word needs a paragraph after a table in a cell; this one
                // takes no room.
                writer.writeRaw(
                    "<w:p><w:pPr><w:spacing w:before=\"0\" w:after=\"0\" w:line=\"2\" w:lineRule=\"exact\"/>"
                        + "<w:rPr><w:sz w:val=\"2\"/><w:szCs w:val=\"2\"/></w:rPr></w:pPr></w:p>"
                )
            }
            return
        }
        var holdsTable = false
        for paragraph in cell.paragraphs {
            let props = document.writtenParaProps(of: paragraph)
            let hasTable = paragraph.inlines.contains { if case .table = $0 { return true } else { return false } }
            holdsTable = holdsTable || hasTable
            // The none break mode keeps the paragraphs of the table with
            // the table, and the caption under a table keeps the last row
            // of the table with it, so a page break does not cut the table
            // from the paragraph that follows it.
            var keep = props ?? ParaProps(id: 0)
            if keepsNext { keep.keepWithNext = true }
            bodyWriter.writeParagraph(
                &writer,
                inlines: paragraph.inlines,
                paragraphProperties: keep,
                styleID: paragraph.properties.styleID
            )
        }
        if holdsTable {
            // A table in a cell must be followed by a paragraph, so Word
            // does not reject the cell.
            writer.begin("w:p")
            writer.end()
        }
    }

    /// The border element of a fill.
    ///
    /// The width of a border is `mm * 2.83465 * 8` eighths of a point, with
    /// a minimum of two.
    ///
    /// A side of kind NONE is written as `w:val="nil"`. Word takes the
    /// side of a table style when the border says nothing about it, and a
    /// side that says `nil` turns that border off.
    public static func borderElement(name: String, order: [String], fill: BorderFill) -> String {
        var borders = DocxProperties(name: name, order: order)
        // Each border names its side; the format lists them left, right,
        // top and bottom.
        let named: [(String, BorderStyle)] = fill.borders.compactMap { border in
            switch border.side {
            case .left: return ("w:left", border)
            case .right: return ("w:right", border)
            case .top: return ("w:top", border)
            case .bottom: return ("w:bottom", border)
            case .horizontal: return name == "w:tcBorders" ? nil : ("w:insideH", border)
            case .vertical: return name == "w:tcBorders" ? nil : ("w:insideV", border)
            }
        }
        for (side, border) in named {
            if border.kind == .none {
                borders.add(side, "<\(side) w:val=\"nil\"/>")
                continue
            }
            let width = DocxUnits.borderEighthPoints(millimeters: border.width)
            // The name of the side carries the prefix of the namespace
            // already, so it is written as it is.
            let value = "<\(side) w:val=\"\(borderValue(border.kind))\" w:sz=\"\(width)\""
                + " w:space=\"0\" w:color=\"\(DocxRunWriter.color(border.color))\"/>"
            borders.add(side, value)
        }
        return borders.xml
    }

    /// The four sides of a border, in the order of the format.
    private static let sides = ["w:top", "w:left", "w:bottom", "w:right"]

    /// Whether a fill draws a border at all.
    ///
    /// A fill whose sides are all NONE draws nothing, so the element of the
    /// border is left out.
    public static func hasBorder(_ fill: BorderFill) -> Bool {
        fill.borders.contains { $0.kind != .none }
    }

    /// The border kind Word writes for the border kind of the format.
    private static func borderValue(_ kind: BorderKind) -> String {
        switch kind {
        case .none: return "none"
        case .solid: return "single"
        case .dotted: return "dotted"
        case .dashed: return "dashed"
        case .double: return "double"
        case .wave: return "wave"
        case .doubleWave: return "doubleWave"
        case .dashDot: return "dotDash"
        case .dashDotDot: return "dotDotDash"
        case .slantDashDot: return "triple"
        case .threeDimensionalEmbossed: return "threeDEmboss"
        case .threeDimensionalEngraved: return "threeDEngrave"
        case .outerShadow: return "shadow"
        }
    }

    // MARK: - Fixed layout

    /// Whether the cells of a table carry the editor's layout.
    static func isLaidOut(_ table: Table) -> Bool {
        table.cells.contains { cell in cell.paragraphs.contains { DocxBodyWriter.isLaidOut($0) } }
    }

    /// The height of a row the editor gave it: the height of its cells that
    /// span one row.
    static func editorHeight(of table: Table, row: Int) -> Int {
        let single = table.cells(inRow: row).filter { $0.rowSpan <= 1 }.map { $0.height.hwpUnits }.filter { $0 > 0 }
        if let lowest = single.min() { return lowest }
        return table.cells(inRow: row).map { $0.height.hwpUnits }.max() ?? 0
    }

    /// The height of a table as the editor laid it out, from its rows.
    static func layoutHeight(of table: Table) -> Int {
        rowNumbers(of: table).reduce(0) { $0 + editorHeight(of: table, row: $1) }
    }

    /// The height the content of a cell takes with its margins, when the
    /// editor laid it out on one page.
    static func contentHeight(_ cell: TableCell, margin: Insets) -> Int? {
        var previous: Int?
        for paragraph in cell.paragraphs {
            guard let first = paragraph.lineSegments.first else { continue }
            if let previous, first.vertPos < previous { return nil }
            previous = paragraph.lineSegments.last?.vertPos
        }
        guard let last = cell.paragraphs.last?.lineSegments.last else { return 0 }
        return last.vertPos + last.vertSize + margin.top.hwpUnits + margin.bottom.hwpUnits
    }

    /// Whether the content of a cell fits in the height the editor gave it,
    /// on one page.
    static func fits(_ cell: TableCell, margin: Insets) -> Bool {
        var previous: Int?
        for paragraph in cell.paragraphs {
            guard let first = paragraph.lineSegments.first else { continue }
            if let previous, first.vertPos < previous { return false }
            previous = paragraph.lineSegments.last?.vertPos
        }
        guard let last = cell.paragraphs.last?.lineSegments.last else { return true }
        let content = last.vertPos + last.vertSize + margin.top.hwpUnits + margin.bottom.hwpUnits
        return content <= cell.height.hwpUnits + 1
    }

    /// The layout of a table: the heights of its rows and where its columns
    /// and rows sit on the page.
    private static func frame(for table: Table, laidOut: Bool, alignment: String?, context: DocxContext) -> DocxLayout.TableFrame {
        var frame = DocxLayout.TableFrame()
        frame.laidOut = laidOut
        frame.innerMargin = table.innerMargin
        guard laidOut else { return frame }
        let layout = context.layout
        let top = layout.pendingTableTop
        layout.pendingTableTop = nil
        let widths = TableGrid.solve(for: table).widths
        frame.columnWidths = widths
        let tableWidth = table.width.hwpUnits > 0 ? table.width.hwpUnits : widths.reduce(0, +)
        let host = layout.state
        var left: Int
        switch alignment {
        case "center": left = host.pageLeft + (host.width - tableWidth) / 2
        case "right": left = host.pageLeft + host.width - tableWidth
        default: left = host.pageLeft + (table.placement.isInline ? 0 : table.placement.outerMargin.left.hwpUnits)
        }
        for width in widths {
            frame.columnLefts.append(left)
            left += width
        }
        let rows = rowNumbers(of: table)
        for row in rows {
            let cells = table.cells(inRow: row).filter { $0.rowSpan <= 1 }
            // The editor grows a row to the content of its cells: a size it
            // stored for a cell may be smaller than the lines it laid out.
            let contents = cells.map { contentHeight($0, margin: $0.margin ?? table.innerMargin) }
            var height = editorHeight(of: table, row: row)
            for case let content? in contents { height = max(height, content) }
            let exact = !cells.isEmpty && contents.allSatisfy { $0 != nil }
            frame.rowHeights[row] = (height, exact)
        }
        // A cell over several rows that holds more than they do grows the
        // last of them.
        for cell in table.cells where cell.rowSpan > 1 {
            guard let content = contentHeight(cell, margin: cell.margin ?? table.innerMargin) else { continue }
            let spanned = (cell.row..<(cell.row + cell.rowSpan)).filter { frame.rowHeights[$0] != nil }
            guard let lastRow = spanned.last, var laid = frame.rowHeights[lastRow] else { continue }
            let total = spanned.reduce(0) { $0 + (frame.rowHeights[$1]?.height ?? 0) }
            if content > total {
                laid.height += content - total
                frame.rowHeights[lastRow] = laid
            }
        }
        var rowTop = top
        for row in rows {
            guard let laid = frame.rowHeights[row] else { continue }
            if let value = rowTop {
                frame.rowTops[row] = value
                rowTop = laid.exact ? value + laid.height : nil
            }
        }
        // LibreOffice gives every cell of a row the top margin of one of
        // them, so the cells of a row share the smallest top margin, and
        // the rest of each cell's margin goes before its first line.
        for row in rowNumbers(of: table) {
            var lowest: Int?
            for cell in table.cells(inRow: row) {
                let top = cellMargin(cell, frame: frame).top.hwpUnits
                lowest = min(lowest ?? top, top)
            }
            if let lowest { frame.rowMarginTops[row] = lowest }
        }
        return frame
    }

    /// The cell of a row above that merges down over a column of a row.
    static func coveringCell(of table: Table, row: Int, column: Int) -> TableCell? {
        table.cells.first { cell in
            cell.rowSpan > 1 && cell.row < row && row < cell.row + cell.rowSpan
                && cell.column <= column && column < cell.column + max(1, cell.columnSpan)
        }
    }

    /// The borders Word should draw for a cell in a row.
    ///
    /// HWP draws a line between two cells when either of them has it; Word
    /// lets a side without a line win. A side without a line therefore
    /// takes the line of the cell next to it. Inside a merge over rows the
    /// top belongs to the first row and the bottom to the last.
    static func cellBorders(_ cell: TableCell, fill: BorderFill, table: Table, row: Int, document: Document) -> BorderFill {
        func line(_ side: BorderStyle.Side, of other: TableCell) -> BorderStyle? {
            guard let id = other.borderFillID, let fill = document.borderFills[id],
                  let border = fill.borders.first(where: { $0.side == side }), border.kind != .none else { return nil }
            return border
        }
        let columns = cell.column..<(cell.column + max(1, cell.columnSpan))
        let rows = cell.row..<(cell.row + max(1, cell.rowSpan))
        func neighbor(_ side: BorderStyle.Side) -> BorderStyle? {
            for other in table.cells where other != cell {
                let otherColumns = other.column..<(other.column + max(1, other.columnSpan))
                let otherRows = other.row..<(other.row + max(1, other.rowSpan))
                let touches: Bool
                let opposite: BorderStyle.Side
                switch side {
                case .top:
                    touches = otherRows.upperBound == rows.lowerBound && otherColumns.overlaps(columns)
                    opposite = .bottom
                case .bottom:
                    touches = otherRows.lowerBound == rows.upperBound && otherColumns.overlaps(columns)
                    opposite = .top
                case .left:
                    touches = otherColumns.upperBound == columns.lowerBound && otherRows.overlaps(rows)
                    opposite = .right
                case .right:
                    touches = otherColumns.lowerBound == columns.upperBound && otherRows.overlaps(rows)
                    opposite = .left
                default:
                    return nil
                }
                if touches, let border = line(opposite, of: other) { return border }
            }
            return nil
        }
        var result = fill
        result.borders = fill.borders.map { border in
            var border = border
            if border.kind == .none, let found = neighbor(border.side) {
                border.kind = found.kind
                border.width = found.width
                border.color = found.color
            }
            // Inside a merge over rows: no top below the first row, no
            // bottom above the last.
            if border.side == .top, row > cell.row { border.kind = .none }
            if border.side == .bottom, cell.rowSpan > 1, row < cell.row + cell.rowSpan - 1 { border.kind = .none }
            return border
        }
        return result
    }


    /// The margin of a cell of a laid out table.
    static func cellMargin(_ cell: TableCell, frame: DocxLayout.TableFrame) -> Insets {
        placedMargin(cell, frame: frame) ?? laidOutMargin(cell, frame: frame)
    }

    /// The part of the top margin of a cell its first line takes as space
    /// before, above the top margin its row shares.
    static func lead(of cell: TableCell, frame: DocxLayout.TableFrame) -> Int {
        guard let shared = frame.rowMarginTops[cell.row] else { return 0 }
        return max(0, cellMargin(cell, frame: frame).top.hwpUnits - shared)
    }

    /// The margin of a centered or bottom aligned cell of a laid out table
    /// whose rows have exact heights, with the content placed by its top
    /// margin, or nil.
    static func placedMargin(_ cell: TableCell, frame: DocxLayout.TableFrame) -> Insets? {
        guard cell.verticalAlign != .top else { return nil }
        var margin = cell.margin ?? frame.innerMargin
        guard let content = contentHeight(cell, margin: Insets()), content > 0 else { return nil }
        let endsWithTable = cell.paragraphs.last?.inlines.contains { inline in
            if case .table = inline { return true }
            return false
        } ?? false
        guard !endsWithTable else { return nil }
        var height = 0
        for row in cell.row..<(cell.row + max(1, cell.rowSpan)) {
            guard let laid = frame.rowHeights[row] else { return nil }
            height += laid.height
        }
        // Only where Word would have no room to center: the content with
        // the spacing of its last line and the margins of the laid out cell
        // is taller than the cell.
        // Word and LibreOffice do not center the lines of exact height the
        // way the editor does, so every centered cell of the fixed layout
        // starts its content where the editor put it.
        let top = margin.top.hwpUnits
        let room = height - top - margin.bottom.hwpUnits - content
        let offset = cell.verticalAlign == .center ? top + room / 2 : top + room
        margin.top = .hwp(max(0, offset))
        margin.bottom = .hwp(0)
        return margin
    }

    /// The margin of a cell in the fixed layout. HWP does not count the
    /// spacing below the last line of a cell, so the bottom margin is
    /// smaller by it; a centred cell gives the rest to its top margin.
    static func laidOutMargin(_ cell: TableCell, frame: DocxLayout.TableFrame) -> Insets {
        var margin = cell.margin ?? frame.innerMargin
        // A table at the end of a cell stands in no line of exact height,
        // so the spacing of its line does not count.
        let endsWithTable = cell.paragraphs.last?.inlines.contains { inline in
            if case .table = inline { return true }
            return false
        } ?? false
        let spacing = endsWithTable ? 0 : (cell.paragraphs.last?.lineSegments.last?.spacing ?? 0)
        let bottom = margin.bottom.hwpUnits
        let cut = min(bottom, spacing)
        margin.bottom = .hwp(bottom - cut)
        if cell.verticalAlign == .center, spacing > cut {
            margin.top = .hwp(margin.top.hwpUnits + spacing - cut)
        }
        return margin
    }
}
