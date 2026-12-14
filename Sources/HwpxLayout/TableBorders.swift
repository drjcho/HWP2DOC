// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The drawing of the borders and the fills of a table. Section 9, stage 5.
///
/// The rules of section 9:
///
/// - the fills are drawn first, then the content, then the borders;
/// - an edge that two cells share is drawn once, and the wider of the two
///   border definitions is the one that is drawn;
/// - the border styles are solid, dash, dot, dash dot, double and none,
///   and the diagonals are drawn when the definition has them.
enum TableBorders {
    /// One edge of the table that is drawn.
    struct Edge: Equatable, Sendable {
        /// The kind of the edge.
        enum Kind: Equatable, Sendable {
            /// The left edge of a cell.
            case left
            /// The right edge of a cell.
            case right
            /// The top edge of a cell.
            case top
            /// The bottom edge of a cell.
            case bottom
        }

        /// The kind of the edge.
        var kind: Kind
        /// The row the edge belongs to.
        var row: Int
        /// The column the edge belongs to.
        var column: Int
        /// The start of the edge, in points.
        var from: LayoutPoint
        /// The end of the edge, in points.
        var to: LayoutPoint
        /// The border of the edge.
        var border: BorderStyle

        /// The width of the line, in points.
        ///
        /// The width of a border of the document is in millimeters, and
        /// there are 72 points in an inch and 25.4 millimeters in one.
        var lineWidth: Double {
            max(0.1, border.width * 72.0 / 25.4)
        }
    }

    /// The line style of a border.
    static func style(of border: BorderStyle) -> LineStyle {
        switch border.kind {
        case .none:
            return .none
        case .solid:
            return .solid
        case .dotted:
            return .dotted
        case .dashed:
            return .dashed
        case .dashDot, .dashDotDot, .slantDashDot:
            return .dashDot
        case .double, .doubleWave:
            return .double
        case .wave, .threeDimensionalEmbossed, .threeDimensionalEngraved, .outerShadow:
            return .solid
        }
    }

    /// The edges of the table that are drawn.
    ///
    /// An edge is a line of the grid: a vertical edge lives on the
    /// boundary of two columns, a horizontal edge on the boundary of two
    /// rows. The cells that touch a boundary give their border
    /// definitions, and the wider of the two is the one that is drawn, so
    /// an edge that two cells share is drawn once.
    ///
    /// The edge runs from the top of the first row it touches to the
    /// bottom of the last one, so a cell that spans rows gives its edge
    /// the height of the whole span.
    ///
    /// - Parameters:
    ///   - table: the laid out table.
    ///   - document: the document, for the border fills the cells refer to.
    /// - Returns: the edges, in the order they are drawn.
    static func edges(of table: LaidOutTable, document: Document) -> [Edge] {
        // The boundaries of the grid, with the border of each and the rows
        // it covers.
        var verticals: [Int: Boundary] = [:]
        var horizontals: [Int: Boundary] = [:]

        for cell in table.cells {
            guard let fill = fill(of: cell, table: table, document: document) else { continue }
            let lastRow = cell.row + max(1, cell.rowSpan) - 1

            if let left = fill.visibleBorder(.left) {
                keep(
                    boundary: cell.column,
                    border: left,
                    fromRow: cell.row,
                    toRow: lastRow,
                    in: &verticals
                )
            }
            if let right = fill.visibleBorder(.right) {
                keep(
                    boundary: cell.column + cell.columnSpan,
                    border: right,
                    fromRow: cell.row,
                    toRow: lastRow,
                    in: &verticals
                )
            }
            if let top = fill.visibleBorder(.top) {
                keep(
                    boundary: cell.row,
                    border: top,
                    fromColumn: cell.column,
                    toColumn: cell.column + cell.columnSpan - 1,
                    in: &horizontals
                )
            }
            if let bottom = fill.visibleBorder(.bottom) {
                keep(
                    boundary: cell.row + cell.rowSpan,
                    border: bottom,
                    fromColumn: cell.column,
                    toColumn: cell.column + cell.columnSpan - 1,
                    in: &horizontals
                )
            }
        }

        var result: [Edge] = []
        for (column, boundary) in verticals.sorted(by: { $0.key < $1.key }) {
            // The boundary of the columns: the left edge of the column, or
            // the right edge of the table when the boundary is past the
            // last column.
            let x: Double
            if let origin = table.origins[safe: column] {
                x = origin
            } else {
                x = table.gridRight
            }
            let fromY = table.originY(ofRow: boundary.fromRow) ?? 0
            let toY = table.originY(ofRow: boundary.toRow + 1) ?? table.height
            result.append(
                Edge(
                    kind: .left,
                    row: boundary.fromRow,
                    column: column,
                    from: LayoutPoint(x: x, y: fromY),
                    to: LayoutPoint(x: x, y: toY),
                    border: boundary.border
                )
            )
        }
        for (row, boundary) in horizontals.sorted(by: { $0.key < $1.key }) {
            guard let y = table.originY(ofRow: row) else { continue }
            let fromX = table.origins[safe: boundary.fromColumn] ?? 0
            let toX = table.origins[safe: boundary.toColumn + 1] ?? table.width
            result.append(
                Edge(
                    kind: .top,
                    row: row,
                    column: boundary.fromColumn,
                    from: LayoutPoint(x: fromX, y: y),
                    to: LayoutPoint(x: toX, y: y),
                    border: boundary.border
                )
            )
        }
        return result
    }

    /// A boundary of the grid, with the border that is drawn on it.
    struct Boundary {
        /// The border of the boundary.
        var border: BorderStyle
        /// The first row the boundary covers.
        var fromRow: Int
        /// The last row the boundary covers.
        var toRow: Int
        /// The first column the boundary covers.
        var fromColumn: Int
        /// The last column the boundary covers.
        var toColumn: Int
    }

    /// Keeps the wider of the two borders of a boundary, and the rows or
    /// the columns the boundary covers.
    private static func keep(
        boundary: Int,
        border: BorderStyle,
        fromRow: Int,
        toRow: Int,
        in boundaries: inout [Int: Boundary]
    ) {
        var existing = boundaries[boundary] ?? Boundary(
            border: border,
            fromRow: fromRow,
            toRow: toRow,
            fromColumn: 0,
            toColumn: 0
        )
        if border.width > existing.border.width {
            existing.border = border
        }
        existing.fromRow = min(existing.fromRow, fromRow)
        existing.toRow = max(existing.toRow, toRow)
        boundaries[boundary] = existing
    }

    /// Keeps the wider of the two borders of a boundary, and the columns
    /// the boundary covers.
    private static func keep(
        boundary: Int,
        border: BorderStyle,
        fromColumn: Int,
        toColumn: Int,
        in boundaries: inout [Int: Boundary]
    ) {
        var existing = boundaries[boundary] ?? Boundary(
            border: border,
            fromRow: 0,
            toRow: 0,
            fromColumn: fromColumn,
            toColumn: toColumn
        )
        if border.width > existing.border.width {
            existing.border = border
        }
        existing.fromColumn = min(existing.fromColumn, fromColumn)
        existing.toColumn = max(existing.toColumn, toColumn)
        boundaries[boundary] = existing
    }

    /// The border fill of a cell.
    ///
    /// A cell that has no border fill of its own uses the border fill of
    /// the table, so a table that draws its borders reaches every cell of
    /// it.
    static func fill(
        of cell: LaidOutTableCell,
        table: LaidOutTable,
        document: Document
    ) -> BorderFill? {
        if let id = cell.borderFillID, let fill = document.borderFills[id] {
            return fill
        }
        if let id = table.borderFillID, let fill = document.borderFills[id] {
            return fill
        }
        return nil
    }

    /// The fills of the cells of a table.
    ///
    /// The fills are drawn before the content of the cells.
    static func fills(
        of table: LaidOutTable,
        document: Document
    ) -> [(rect: LayoutRect, color: LayoutColor)] {
        var result: [(rect: LayoutRect, color: LayoutColor)] = []
        for cell in table.cells {
            guard let fill = fill(of: cell, table: table, document: document),
                  let color = fill.fillColor else { continue }
            result.append((rect: cell.frame, color: LayoutColor(rgb: color)))
        }
        return result
    }

    /// The diagonals of the cells of a table.
    ///
    /// The diagonal from the top left to the bottom right is the one the
    /// definition calls straight, and the other one is the crooked one.
    static func diagonals(of table: LaidOutTable, document: Document) -> [Edge] {
        var result: [Edge] = []
        for cell in table.cells {
            guard let fill = fill(of: cell, table: table, document: document) else { continue }
            if let down = fill.diagonalDown {
                result.append(
                    Edge(
                        kind: .top,
                        row: cell.row,
                        column: cell.column,
                        from: LayoutPoint(x: cell.originX, y: cell.originY),
                        to: LayoutPoint(x: cell.originX + cell.width, y: cell.originY + cell.height),
                        border: down
                    )
                )
            }
            if let up = fill.diagonalUp {
                result.append(
                    Edge(
                        kind: .top,
                        row: cell.row,
                        column: cell.column,
                        from: LayoutPoint(x: cell.originX + cell.width, y: cell.originY),
                        to: LayoutPoint(x: cell.originX, y: cell.originY + cell.height),
                        border: up
                    )
                )
            }
        }
        return result
    }
}
