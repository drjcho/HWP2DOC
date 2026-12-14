// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Reads the section properties of a body part. Section 5 and 6.2.
///
/// A body part starts with `hp:secPr`, which carries the page setup, the
/// column setup, the margins and the header and footer references.
struct SectionPropertiesParser {
    private let part: String

    init(part: String) {
        self.part = part
    }

    /// The page setup of the section.
    func parse(data: Data, xml: XMLParsing) throws -> PageSetup {
        var setup = PageSetup()
        var inSwitch = false
        var switchBranch = ""
        var caseMargins: (left: Int, right: Int, top: Int, bottom: Int)?
        var defaultMargins: (left: Int, right: Int, top: Int, bottom: Int)?
        // A real file writes the page margins as a plain hp:margin inside
        // hp:pagePr, with no switch around it.
        var plainMargins: (left: Int, right: Int, top: Int, bottom: Int)?
        var plainEdges: (header: Int, footer: Int, gutter: Int)?

        try xml.parse(data, maximumDepth: 256) { event in
            switch event {
            case .start(let element):
                guard element.xmlName.namespace == HWPXNamespace.paragraph else { break }
                switch element.localName {
                case "switch":
                    inSwitch = true
                    switchBranch = ""
                case "case":
                    switchBranch = "case"
                case "default":
                    switchBranch = "default"
                case "pagePr":
                    applyPagePr(&setup, element: element)
                case "pageNum":
                    // The page number the editor draws on every page.
                    let position = element.attribute("pos", default: "NONE")
                    if position != "NONE", setup.pageNumberPosition == nil {
                        setup.pageNumberPosition = position
                        setup.pageNumberSideCharacter = element.attribute("sideChar", default: "")
                    }
                case "margin":
                    let margins = (
                        left: element.intAttribute("left", default: 0),
                        right: element.intAttribute("right", default: 0),
                        top: element.intAttribute("top", default: 0),
                        bottom: element.intAttribute("bottom", default: 0)
                    )
                    guard inSwitch else {
                        plainMargins = margins
                        plainEdges = (
                            header: element.intAttribute("header", default: 0),
                            footer: element.intAttribute("footer", default: 0),
                            gutter: element.intAttribute("gutter", default: 0)
                        )
                        break
                    }
                    if switchBranch == "case" {
                        caseMargins = margins
                    } else if switchBranch == "default" {
                        defaultMargins = margins
                    }
                default:
                    break
                }
            case .text, .end:
                break
            }
        }

        // The switch rule of section 5, quirk 1: the case branch wins. When
        // only the default branch exists, its margin values are halved,
        // because the default branch carries twice the value of the case
        // branch.
        if let edges = plainEdges {
            setup.headerMargin = .hwp(edges.header)
            setup.footerMargin = .hwp(edges.footer)
            setup.gutterMargin = .hwp(edges.gutter)
        }
        let margins = caseMargins ?? plainMargins ?? defaultMargins.map { value in
            (
                left: value.left / 2,
                right: value.right / 2,
                top: value.top / 2,
                bottom: value.bottom / 2
            )
        }
        if let margins {
            setup.marginLeft = .hwp(margins.left)
            setup.marginRight = .hwp(margins.right)
            setup.marginTop = .hwp(margins.top)
            setup.marginBottom = .hwp(margins.bottom)
        }
        return setup
    }

    /// The header and footer references of a section.
    func references(data: Data, xml: XMLParsing) throws -> [HeaderFooterReference] {
        var references: [HeaderFooterReference] = []
        try xml.parse(data, maximumDepth: 256) { event in
            guard case .start(let element) = event else { return }
            guard element.xmlName.namespace == HWPXNamespace.paragraph else { return }
            switch element.localName {
            case "headerReference":
                references.append(
                    HeaderFooterReference(
                        kind: .header,
                        id: element.intAttribute("id", default: 0),
                        partName: element.attribute("partName", default: "")
                    )
                )
            case "footerReference":
                references.append(
                    HeaderFooterReference(
                        kind: .footer,
                        id: element.intAttribute("id", default: 0),
                        partName: element.attribute("partName", default: "")
                    )
                )
            default:
                break
            }
        }
        return references
    }

    /// The page setup of an `hp:pagePr` element.
    ///
    /// The landscape attribute is misleading: `WIDELY` appears on an ordinary
    /// portrait page. The page is rotated only when the attribute is
    /// `NARROWLY`, and then width and height are swapped, so the model always
    /// holds the effective page size.
    private func applyPagePr(_ setup: inout PageSetup, element: XMLElement) {
        let width = element.intAttribute("width", default: 0)
        let height = element.intAttribute("height", default: 0)
        let landscape = element.attribute("landscape", default: "PORTRAIT")
        if landscape == "NARROWLY" {
            setup.width = .hwp(height)
            setup.height = .hwp(width)
            setup.orientation = .landscape
        } else {
            setup.width = .hwp(width)
            setup.height = .hwp(height)
            setup.orientation = .portrait
        }
        setup.marginLeft = .hwp(element.intAttribute("left", default: 0))
        setup.marginRight = .hwp(element.intAttribute("right", default: 0))
        setup.marginTop = .hwp(element.intAttribute("top", default: 0))
        setup.marginBottom = .hwp(element.intAttribute("bottom", default: 0))
        setup.headerMargin = .hwp(element.intAttribute("header", default: 0))
        setup.footerMargin = .hwp(element.intAttribute("footer", default: 0))
        setup.gutterMargin = .hwp(element.intAttribute("gutter", default: 0))
        setup.borderFillID = element.intAttribute("borderFillIDRef")
        setup.breakType = element.attribute("break", default: "CONTINUOUS")
    }
}
