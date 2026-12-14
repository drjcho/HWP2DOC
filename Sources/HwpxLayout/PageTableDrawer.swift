// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The drawing of the tables of a page. Section 9, the tables.
///
/// The table is drawn row by row and cell by cell. The text of a cell is
/// drawn in the box inside the cell, and the frame of the paragraph of the
/// cell decides where its lines start: the same frame the body uses, in
/// the box of the cell.
///
extension PageDrawer {
    /// Draws a piece of a table and returns the height it took.
    func draw(
        _ fragment: TableFragment,
        at y: Double,
        geometry: PageGeometry,
        on canvas: Canvas,
        warnings: GeometryWarnings? = nil
    ) -> Double {
        var y = y
        for row in fragment.repeatedRows {
            y += draw(row, at: y, geometry: geometry, on: canvas, warnings: warnings)
        }
        for row in fragment.rows {
            y += draw(row, at: y, geometry: geometry, on: canvas, warnings: warnings)
        }
        return y
    }

    /// Draws a row of a table and returns the height it took.
    func draw(
        _ row: LaidOutTableRow,
        at y: Double,
        geometry: PageGeometry,
        on canvas: Canvas,
        warnings: GeometryWarnings? = nil
    ) -> Double {
        let left = geometry.contentLeft
        for cell in row.cells {
            let cellLeft = left + cell.originX
            let cellRight = cellLeft + cell.width
            let cellTop = y
            let cellBottom = y + cell.height
            // The paragraphs of the cell stack: the first one starts at the
            // top of the cell and the next one starts below the lines of the
            // one before it. The content of the cell holds one paragraph
            // after the other, and the layout reserved the room for all of
            // them, so the cell is as tall as its content needs it to be.
            var lineY = cellTop
            for paragraph in cell.paragraphs {
                // The space above the paragraph is the room between the
                // paragraphs of the cell, and the space below it is the
                // room under the last line. The layout counted both in the
                // height of the content, so the drawer counts them too.
                lineY += paragraph.spaceBefore
                // The frame of the paragraph of the cell is the box inside
                // the cell: the margin of the cell is the room the text of
                // the cell does not take. The frame is built from the
                // indents the layout stored, which are the clamped ones, so
                // the drawer and the layout read the same value.
                let frame = LineFrame(
                    indentLeft: paragraph.indentLeft,
                    indentRight: paragraph.indentRight,
                    firstIndent: paragraph.indentFirstLine,
                    alignment: paragraph.alignment,
                    width: max(0, cell.width - cell.margin.left - cell.margin.right)
                )
                let textLeft = cellLeft + cell.margin.left
                let textRight = cellRight - cell.margin.right

                for line in paragraph.lines {
                    // The line starts at the place the frame gives it, the
                    // same way a line of the body starts. The frame wants the
                    // number of the line **in the paragraph**, and the line
                    // carries it, so a cell paragraph the table break mode
                    // cut across a page keeps the frame of the line it is:
                    // the first line of the tail cell is not the first line
                    // of the paragraph.
                    let originX = textLeft + frame.originX(
                        for: line.lineIndex,
                        textWidth: naturalWidth(of: line)
                    )
                    draw(
                        placed(line, at: originX),
                        at: LayoutPoint(x: originX, y: lineY + line.baseline),
                        box: box(
                            left: textLeft,
                            right: textRight,
                            top: lineY,
                            bottom: lineY + line.height
                        ),
                        area: geometry.contentBox,
                        name: "a cell of a table",
                        geometry: geometry,
                        height: geometry.height,
                        on: canvas,
                        warnings: warnings
                    )
                    lineY += line.height
                }
                lineY += paragraph.spaceAfter
            }
        }
        return row.height
    }
}
