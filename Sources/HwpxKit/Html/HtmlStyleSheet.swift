// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The CSS the writer generates. Section 8.
///
/// One class per character property id and one class per paragraph property
/// id, generated from the header tables. The class names carry the id, so the
/// reader's table and the writer's table stay in step.
public struct HtmlStyleSheet: Equatable, Sendable {
    /// The class name for a character property id.
    public static func charClass(_ id: Int) -> String {
        "c\(id)"
    }

    /// The class name for a paragraph property id.
    public static func paraClass(_ id: Int) -> String {
        "p\(id)"
    }

    /// The class name for a border fill id.
    public static func borderFillClass(_ id: Int) -> String {
        "b\(id)"
    }

    /// One rule of the style sheet: a property id and its declarations.
    public struct Rule: Equatable, Sendable {
        /// The id of the property the rule belongs to.
        public var id: Int
        /// The CSS declarations of the rule.
        public var declarations: [String]

        public init(id: Int, declarations: [String]) {
            self.id = id
            self.declarations = declarations
        }
    }

    /// The rules for the character properties, in id order.
    public var charRules: [Rule]
    /// The rules for the paragraph properties, in id order.
    public var paraRules: [Rule]
    /// The rules for the border fills, in id order.
    public var borderFillRules: [Rule]
    /// The page rules, one set per section.
    public var pageRules: [String]
    /// The rules for the table elements.
    public var tableRules: [String]
    /// The rules for the body of the document.
    public var bodyRules: [String]

    public init(
        charRules: [Rule] = [],
        paraRules: [Rule] = [],
        borderFillRules: [Rule] = [],
        pageRules: [String] = [],
        tableRules: [String] = [],
        bodyRules: [String] = []
    ) {
        self.charRules = charRules
        self.paraRules = paraRules
        self.borderFillRules = borderFillRules
        self.pageRules = pageRules
        self.tableRules = tableRules
        self.bodyRules = bodyRules
    }

    /// Builds the style sheet from the header tables of a document.
    public init(document: Document) {
        var charRules: [Rule] = []
        var paraRules: [Rule] = []
        var borderFillRules: [Rule] = []
        var pageRules: [String] = []
        var bodyRules: [String] = []

        for id in document.charProps.keys.sorted() {
            charRules.append(Rule(id: id, declarations: HtmlStyleSheet.charDeclarations(document.charProps[id]!)))
        }
        for id in document.paraProps.keys.sorted() {
            paraRules.append(Rule(id: id, declarations: HtmlStyleSheet.paraDeclarations(document.paraProps[id]!)))
        }
        for id in document.borderFills.keys.sorted() {
            borderFillRules.append(Rule(id: id, declarations: HtmlStyleSheet.borderFillDeclarations(document.borderFills[id]!)))
        }
        for section in document.sections {
            pageRules.append(contentsOf: HtmlStyleSheet.pageDeclarations(section))
        }
        if let section = document.sections.first {
            bodyRules.append(HtmlStyleSheet.bodyRule(section))
        }

        self.charRules = charRules
        self.paraRules = paraRules
        self.borderFillRules = borderFillRules
        self.pageRules = pageRules
        self.bodyRules = bodyRules
        self.tableRules = [
            // The width of a table comes from its columns. A rule of
            // `width: 100%` would fight the fixed layout and push the last
            // columns off the page, so the table takes the width it needs.
            "table { table-layout: fixed; border-collapse: collapse; }",
            "thead { display: table-header-group; }",
            "tr { break-inside: avoid; }",
            "td, th { vertical-align: top; overflow-wrap: break-word; }",
            // The browser adds a padding inside every cell. It takes room
            // the document did not give, so the last column of a wide table
            // would fall off the page.
            "td, th { padding: 0; }",
            // A picture whose bytes are missing keeps its place on the page
            // as an empty box, so the reader sees that an image was there.
            ".picture-missing { display: inline-block; border: 1px solid #999999; }",
        ]
    }

    /// The declarations for one character property.
    public static func charDeclarations(_ charProp: CharProps) -> [String] {
        var declarations: [String] = []
        if charProp.italic {
            declarations.append("font-style: italic")
        }
        if charProp.bold {
            declarations.append("font-weight: bold")
        }
        if charProp.underlineType != "NONE" {
            declarations.append("text-decoration: underline")
        }
        if charProp.strikeout {
            declarations.append("text-decoration: line-through")
        }
        if charProp.textColor != 0 {
            declarations.append("color: #\(String(format: "%06X", charProp.textColor & 0xFFFFFF))")
        }
        if charProp.height > 0 {
            declarations.append("font-size: \(Double(charProp.height) / 100.0)pt")
        }
        if charProp.verticalAlign == 1 {
            declarations.append("vertical-align: super; font-size: smaller")
        } else if charProp.verticalAlign == 2 {
            declarations.append("vertical-align: sub; font-size: smaller")
        }
        return declarations
    }

    /// The declarations for one paragraph property.
    public static func paraDeclarations(_ paraProp: ParaProps) -> [String] {
        var declarations: [String] = []
        switch paraProp.alignment {
        case .justify:
            declarations.append("text-align: justify")
        case .left:
            declarations.append("text-align: left")
        case .right:
            declarations.append("text-align: right")
        case .center:
            declarations.append("text-align: center")
        case .distribute:
            declarations.append("text-align: justify")
        }
        if paraProp.indentLeft > 0 {
            declarations.append("margin-left: \(Unit.hwp(paraProp.indentLeft).points)pt")
        }
        if paraProp.indentRight > 0 {
            declarations.append("margin-right: \(Unit.hwp(paraProp.indentRight).points)pt")
        }
        if paraProp.indentFirstLine > 0 {
            declarations.append("text-indent: \(Unit.hwp(paraProp.indentFirstLine).points)pt")
        }
        if paraProp.spaceBefore > 0 {
            declarations.append("margin-top: \(Unit.hwp(paraProp.spaceBefore).points)pt")
        }
        if paraProp.spaceAfter > 0 {
            declarations.append("margin-bottom: \(Unit.hwp(paraProp.spaceAfter).points)pt")
        }
        if paraProp.lineSpacingType == .percent, paraProp.lineSpacingValue > 0 {
            declarations.append("line-height: \(String(format: "%.4g", Double(paraProp.lineSpacingValue) / 100.0))")
        }
        return declarations
    }

    /// The declarations for one border fill.
    ///
    /// Every border sits on one side, so each one becomes its own
    /// `border-side` declaration. The two inside borders of a table become
    /// the cell rule, because a cell has no inside of its own.
    public static func borderFillDeclarations(_ borderFill: BorderFill) -> [String] {
        var declarations: [String] = []
        var cellRules: [String] = []
        for border in borderFill.borders {
            guard border.kind != .none else { continue }
            let color = "#\(String(format: "%06X", border.color & 0xFFFFFF))"
            let line = "\(border.kind.cssStyle) \(border.width)mm \(color)"
            switch border.side {
            case .left:
                declarations.append("border-left: \(line)")
            case .right:
                declarations.append("border-right: \(line)")
            case .top:
                declarations.append("border-top: \(line)")
            case .bottom:
                declarations.append("border-bottom: \(line)")
            case .horizontal:
                cellRules.append("border-top: \(line); border-bottom: \(line)")
            case .vertical:
                cellRules.append("border-left: \(line); border-right: \(line)")
            }
        }
        declarations.append(contentsOf: cellRules)
        if let fillColor = borderFill.fillColor, fillColor != 0 {
            declarations.append("background-color: #\(String(format: "%06X", fillColor & 0xFFFFFF))")
        }
        return declarations
    }

    /// The size of A4 in points, and the margins a page gets when the
    /// document says nothing about them.
    static let fallbackPageWidth = 595.28
    static let fallbackPageHeight = 841.89
    static let fallbackMarginTop = 56.69
    static let fallbackMarginRight = 56.69
    static let fallbackMarginBottom = 56.69
    static let fallbackMarginLeft = 56.69

    /// The page declarations of one section.
    ///
    /// A document without a page setup gets the size of A4 with the usual
    /// margins, so the text does not sit against the edge of the paper and
    /// a table has room for its columns.
    public static func pageDeclarations(_ section: Section) -> [String] {
        var declarations: [String] = []
        let width = section.page.width.points
        let height = section.page.height.points
        if width > 0, height > 0 {
            declarations.append("size: \(width)pt \(height)pt")
        } else {
            declarations.append("size: \(fallbackPageWidth)pt \(fallbackPageHeight)pt")
        }
        let top = section.page.marginTop.points
        let right = section.page.marginRight.points
        let bottom = section.page.marginBottom.points
        let left = section.page.marginLeft.points
        if top > 0 || right > 0 || bottom > 0 || left > 0 {
            declarations.append("margin: \(top)pt \(right)pt \(bottom)pt \(left)pt")
        } else {
            declarations.append(
                "margin: \(fallbackMarginTop)pt \(fallbackMarginRight)pt \(fallbackMarginBottom)pt \(fallbackMarginLeft)pt"
            )
        }
        return declarations
    }

    /// The rule for the body of the document.
    ///
    /// The body carries the margins of the page. The browser adds a margin
    /// of its own, which would put the text twice as far from the edge as
    /// the document asked, so the rule replaces it.
    public static func bodyRule(_ section: Section) -> String {
        let top = section.page.marginTop.points
        let right = section.page.marginRight.points
        let bottom = section.page.marginBottom.points
        let left = section.page.marginLeft.points
        guard top > 0 || right > 0 || bottom > 0 || left > 0 else {
            return "body { margin: \(fallbackMarginTop)pt \(fallbackMarginRight)pt \(fallbackMarginBottom)pt \(fallbackMarginLeft)pt; }"
        }
        return "body { margin: \(top)pt \(right)pt \(bottom)pt \(left)pt; }"
    }

    /// The CSS text of the style sheet.
    public var css: String {
        var lines: [String] = []
        if !pageRules.isEmpty {
            lines.append("@page { \(pageRules.joined(separator: "; ")); }")
        }
        lines.append(contentsOf: bodyRules)
        for rule in tableRules {
            lines.append(rule)
        }
        for rule in charRules {
            lines.append(".\(Self.charClass(rule.id)) { \(rule.declarations.joined(separator: "; ")); }")
        }
        for rule in paraRules {
            lines.append(".\(Self.paraClass(rule.id)) { \(rule.declarations.joined(separator: "; ")); }")
        }
        for rule in borderFillRules {
            lines.append(".\(Self.borderFillClass(rule.id)) { \(rule.declarations.joined(separator: "; ")); }")
        }
        lines.append("mark { background-color: #FFFF00; color: inherit; }")
        lines.append("aside { display: block; font-size: 90%; }")
        return lines.joined(separator: "\n")
    }
}

/// The CSS line style of a border kind. Section 5, border styles.
extension BorderKind {
    /// The CSS `border-style` value for the kind.
    public var cssStyle: String {
        switch self {
        case .none: return "none"
        case .solid: return "solid"
        case .dotted: return "dotted"
        case .dashed: return "dashed"
        case .double: return "double"
        case .wave: return "solid"
        case .doubleWave: return "double"
        case .dashDot: return "dashed"
        case .dashDotDot: return "dashed"
        case .slantDashDot: return "dashed"
        case .threeDimensionalEmbossed: return "ridge"
        case .threeDimensionalEngraved: return "groove"
        case .outerShadow: return "solid"
        }
    }
}
