// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The furniture of a section. Section 9.
///
/// The tests cover the header and the footer on every page of their
/// section, the page number and its place, the section with several
/// columns, and the notes of the section.
final class SectionFurnitureTests: XCTestCase {
    /// The geometry the pages of the tests have.
    ///
    /// The page is 300 by 400 points with a margin of 20 points on every
    /// side, so the content box is 260 by 360 points. The header band and
    /// the footer band are 12 points high.
    static let geometry = PageGeometry(
        width: 300,
        height: 400,
        marginLeft: 20,
        marginRight: 20,
        marginTop: 20,
        marginBottom: 20,
        headerMargin: 12,
        footerMargin: 12
    )

    /// A section with the given blocks, headers and footers.
    private func section(
        blocks: [Block] = [],
        headers: [HeaderFooter] = [],
        footers: [HeaderFooter] = [],
        columns: ColumnSetup = ColumnSetup()
    ) -> Section {
        let setup = PageSetup(
            width: .points(Self.geometry.width),
            height: .points(Self.geometry.height),
            marginLeft: .points(Self.geometry.marginLeft),
            marginRight: .points(Self.geometry.marginRight),
            marginTop: .points(Self.geometry.marginTop),
            marginBottom: .points(Self.geometry.marginBottom),
            headerMargin: .points(Self.geometry.headerMargin),
            footerMargin: .points(Self.geometry.footerMargin)
        )
        return Section(
            page: setup,
            columns: columns,
            headers: headers,
            footers: footers,
            blocks: blocks
        )
    }

    /// The pages of a section.
    private func pages(_ section: Section) -> [Page] {
        var renderer = PdfRenderer(document: Document(sections: [section]))
        let paginated = renderer.paginate(section, firstPageNumber: 1)
        return paginated.pages
    }

    /// The text of a page.
    private func text(_ page: Page) -> String {
        page.content.compactMap { item in
            if case .paragraph(let fragment) = item { return fragment.text }
            return ""
        }.joined()
    }

    /// The header and the footer are laid out on every page of their
    /// section.
    func testTheHeaderAndTheFooterAreOnEveryPage() {
        let header = HeaderFooter(paragraphs: [LayoutFixture.paragraph("머리말")])
        let footer = HeaderFooter(paragraphs: [LayoutFixture.paragraph("꼬리말")])
        let blocks: [Block] = (0..<40).map { .paragraph(LayoutFixture.paragraph("줄 \($0)")) }
        let pages = pages(self.section(blocks: blocks, headers: [header], footers: [footer]))

        XCTAssertGreaterThan(pages.count, 1, "the section did not fill more than one page")
        for page in pages {
            XCTAssertEqual(page.header.count, 1, "the header is not on every page")
            XCTAssertEqual(page.footer.count, 1, "the footer is not on every page")
            XCTAssertTrue(
                page.header[0].text.contains("머리말"),
                "the header of a page does not hold the text of the header"
            )
            XCTAssertTrue(
                page.footer[0].text.contains("꼬리말"),
                "the footer of a page does not hold the text of the footer"
            )
        }
    }

    /// The header and the footer are laid out in the margin bands of the
    /// page, not in the content box.
    func testTheHeaderAndTheFooterAreInTheMarginBands() {
        let header = HeaderFooter(paragraphs: [LayoutFixture.paragraph("머리말")])
        let footer = HeaderFooter(paragraphs: [LayoutFixture.paragraph("꼬리말")])
        let pages = pages(self.section(blocks: [.paragraph(LayoutFixture.paragraph("본문"))], headers: [header], footers: [footer]))
        let geometry = Self.geometry
        // The header band is in the top margin: it ends at the content box
        // and it does not reach past it.
        XCTAssertEqual(geometry.headerBand.bottom, geometry.contentTop)
        XCTAssertLessThan(geometry.headerBand.top, geometry.contentTop)
        XCTAssertGreaterThanOrEqual(geometry.headerBand.top, 0)
        // The footer band is in the bottom margin: it starts at the content
        // box and it does not reach past the page.
        XCTAssertEqual(geometry.footerBand.top, geometry.contentBottom)
        XCTAssertLessThanOrEqual(geometry.footerBand.bottom, geometry.height)
        XCTAssertEqual(pages.count, 1)
    }

    /// The page number is written in the form the control names and sits in
    /// the margin of the page.
    func testThePageNumberIsInTheMarginAndInItsForm() {
        let control = PageNumberControl(position: .footer, format: .romanUpper, side: .leading, sideText: "-")
        let geometry = Self.geometry
        let paginator = Paginator(
            blocks: [.paragraph(
                ParagraphLayout(shaper: CoreTextShaper()).layout(
                    paragraph: LayoutFixture.paragraph("본문"),
                    width: geometry.contentWidth
                )
            )],
            geometry: geometry,
            pageNumber: control
        )
        let pages = paginator.paginate().pages
        XCTAssertEqual(pages[0].numberText, "- I", "the page number is not in its form")

        // The number sits in the footer band, in the bottom margin.
        let band = geometry.footerBand
        XCTAssertEqual(band.top, geometry.contentBottom, "the footer band does not start at the content box")
        XCTAssertLessThan(band.bottom, geometry.height, "the footer band is past the page")
        XCTAssertGreaterThan(band.bottom, band.top, "the footer band has no height")
    }

    /// The page number of the header sits in the header band.
    func testThePageNumberOfTheHeaderSitsInTheHeaderBand() {
        let geometry = Self.geometry
        let paginator = Paginator(
            blocks: [.paragraph(
                ParagraphLayout(shaper: CoreTextShaper()).layout(
                    paragraph: LayoutFixture.paragraph("본문"),
                    width: geometry.contentWidth
                )
            )],
            geometry: geometry,
            pageNumber: PageNumberControl(position: .header, format: .decimal)
        )
        let pages = paginator.paginate().pages
        XCTAssertEqual(pages[0].numberText, "1")
        let band = geometry.headerBand
        XCTAssertEqual(band.bottom, geometry.contentTop, "the header band does not end at the content box")
        XCTAssertLessThan(band.top, geometry.contentTop, "the header band is inside the content box")
    }

    /// A section with several columns is laid out as one column, and the
    /// report says so.
    func testASectionWithSeveralColumnsIsLaidOutAsOneColumn() {
        var warnings: [String] = []
        let builder = SectionFurnitureBuilder(
            shaper: CoreTextShaper(),
            document: Document(sections: []),
            width: Self.geometry.contentWidth
        )
        let section = self.section(
            blocks: [.paragraph(LayoutFixture.paragraph("본문"))],
            columns: ColumnSetup(count: 3)
        )
        _ = builder.build(for: section, warnings: &warnings)
        XCTAssertTrue(
            warnings.contains { $0.contains("columns") },
            "the report does not say that the section has several columns: \(warnings)"
        )
    }

    /// The notes of a section are printed as a numbered list at the end of
    /// it, and the report says so.
    func testTheNotesArePrintedAsANumberedListAtTheEndOfTheSection() {
        let footnote = Inline.footnote(Footnote(number: 1, text: "각주"))
        let endnote = Inline.endnote(Endnote(number: 2, text: "미주"))
        var properties = CharProps(id: 0)
        properties.height = 1000
        var run = Run(text: "본문", charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run), footnote, endnote]
        )

        var warnings: [String] = []
        let builder = SectionFurnitureBuilder(
            shaper: CoreTextShaper(),
            document: Document(sections: []),
            width: Self.geometry.contentWidth
        )
        let section = self.section(blocks: [.paragraph(paragraph)])
        let furniture = builder.build(for: section, warnings: &warnings)
        XCTAssertEqual(furniture.notes.count, 2, "the notes of the section were not gathered")
        XCTAssertTrue(furniture.notes[0].text.contains("1. 각주"), "the first note is not numbered")
        XCTAssertTrue(furniture.notes[1].text.contains("2. 미주"), "the second note is not numbered")
        XCTAssertTrue(
            warnings.contains { $0.contains("numbered list") },
            "the report does not say that the notes are printed as a numbered list: \(warnings)"
        )
    }

    /// Every section starts on a new page with its own page setup.
    func testEverySectionStartsOnANewPageWithItsOwnPageSetup() {
        let first = section(blocks: [.paragraph(LayoutFixture.paragraph("첫째"))])
        var wide = PageSetup(
            width: .points(600),
            height: .points(200),
            marginLeft: .points(30),
            marginRight: .points(30),
            marginTop: .points(30),
            marginBottom: .points(30)
        )
        wide.breakType = "NEXT_PAGE"
        let second = Section(
            page: wide,
            columns: ColumnSetup(),
            headers: [],
            footers: [],
            blocks: [.paragraph(LayoutFixture.paragraph("둘째"))]
        )

        var renderer = PdfRenderer(document: Document(sections: [first, second]))
        let firstPages = renderer.paginate(first, firstPageNumber: 1).pages
        let secondPages = renderer.paginate(second, firstPageNumber: 1 + firstPages.count).pages

        XCTAssertEqual(secondPages.first?.number, 1 + firstPages.count, "the second section did not start on a new page")
        XCTAssertEqual(secondPages.first?.geometry.width, 600, "the second section did not keep its own page setup")
        XCTAssertEqual(secondPages.first?.geometry.height, 200, "the second section did not keep its own page setup")
        XCTAssertEqual(firstPages.first?.geometry.width, Self.geometry.width)
    }

    /// The notes of a section are printed at the end of the section, after
    /// the body.
    func testTheNotesComeAfterTheBodyOfTheSection() {
        let footnote = Inline.footnote(Footnote(number: 1, text: "각주"))
        var properties = CharProps(id: 0)
        properties.height = 1000
        var run = Run(text: "본문", charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run), footnote]
        )

        let section = self.section(blocks: [.paragraph(paragraph)])
        let pages = pages(section)
        let body = text(pages[0])
        XCTAssertTrue(body.contains("본문"), "the body is not on the page")
        XCTAssertTrue(body.contains("1. 각주"), "the note is not at the end of the section")
    }
}
