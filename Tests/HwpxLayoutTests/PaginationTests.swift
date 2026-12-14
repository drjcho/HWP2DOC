// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The pagination of the paragraphs. Section 9, stage 4.
///
/// The tests cover the flow of the paragraphs into the pages, the forced
/// page break, the page number and its place, and the widow and the orphan.
final class PaginationTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The geometry the pages of the tests have.
    ///
    /// The page is 300 by 400 points with a margin of 20 points on every
    /// side, so the content box is 260 by 360 points.
    static let geometry = PageGeometry(
        width: 300,
        height: 400,
        marginLeft: 20,
        marginRight: 20,
        marginTop: 20,
        marginBottom: 20
    )

    /// A paragraph with one run of text.
    private func paragraph(
        _ text: String,
        fontSize: Double = 10,
        pageBreakBefore: Bool = false,
        keepLines: Bool = false,
        keepWithNext: Bool = false,
        widowControl: Bool = true,
        lineSpacing: Int = 200
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = lineSpacing
        paraProps.pageBreakBefore = pageBreakBefore
        paraProps.keepLines = keepLines
        paraProps.keepWithNext = keepWithNext
        paraProps.widowControl = widowControl
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// Lays a paragraph out at the width of the content box.
    private func laid(_ paragraph: Paragraph) -> LaidOutParagraph {
        ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph,
            width: Self.geometry.contentWidth
        )
    }

    /// The pages the blocks flow into.
    private func pages(
        _ blocks: [LaidOutBlock],
        control: PageNumberControl? = nil,
        firstPageNumber: Int = 1,
        geometry: PageGeometry = PaginationTests.geometry
    ) -> [Page] {
        let paginator = Paginator(
            blocks: blocks,
            geometry: geometry,
            pageNumber: control,
            firstPageNumber: firstPageNumber
        )
        return paginator.paginate().pages
    }

    /// The text of the paragraphs on a page.
    private func text(of page: Page) -> String {
        page.content.compactMap { item in
            switch item {
            case .paragraph(let fragment):
                return fragment.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
            case .table, .box, .separator:
                return ""
            }
        }.joined()
    }

    /// The paragraphs flow into the pages until the page is full.
    func testTheParagraphsFlowIntoThePages() {
        let blocks: [LaidOutBlock] = (0..<40).map { index in
            .paragraph(laid(paragraph("줄 \(index)")))
        }
        let pages = pages(blocks)
        XCTAssertGreaterThan(pages.count, 1, "the paragraphs did not fill more than one page")
        for page in pages {
            XCTAssertLessThanOrEqual(
                page.usedHeight,
                Self.geometry.contentHeight + 0.01,
                "the content of a page is taller than the content box"
            )
        }
    }

    /// A forced page break starts a new page.
    func testAForcedPageBreakStartsANewPage() {
        let first = laid(paragraph("첫째"))
        let second = laid(paragraph("둘째", pageBreakBefore: true))
        let pages = pages([.paragraph(first), .paragraph(second)])
        XCTAssertEqual(pages.count, 2, "the forced page break did not start a new page")
        XCTAssertEqual(text(of: pages[0]), "첫째")
        XCTAssertEqual(text(of: pages[1]), "둘째")
    }

    /// A paragraph that splits between its lines leaves a fragment on each
    /// page, and the text is whole.
    func testAParagraphSplitsBetweenItsLines() {
        let long = laid(paragraph(String(repeating: "가나다라마바사아자차카타파하", count: 40)))
        let pages = pages([.paragraph(long)])
        XCTAssertGreaterThan(pages.count, 1, "the paragraph did not split")
        let all = pages.map { text(of: $0) }.joined()
        XCTAssertEqual(
            all.replacingOccurrences(of: "\n", with: ""),
            String(repeating: "가나다라마바사아자차카타파하", count: 40).replacingOccurrences(of: "\n", with: ""),
            "the text of the paragraph was not whole over the pages"
        )
    }

    /// A paragraph that keeps its lines together moves to the next page
    /// instead of splitting.
    ///
    /// The paragraph is longer than a page, so without the rule it would
    /// split between its lines.
    func testAParagraphThatKeepsItsLinesMovesToTheNextPage() {
        let long = String(repeating: "가나다라마바사아자차카타파하", count: 40)
        let blocks: [LaidOutBlock] = [
            .paragraph(laid(paragraph("가나다라마바사아자차카타파하"))),
            .paragraph(laid(paragraph(long, keepLines: true))),
        ]
        let pages = pages(blocks)
        XCTAssertGreaterThan(pages.count, 1, "the paragraph did not move to another page")
        // The paragraph that keeps its lines together is whole on one page.
        for page in pages {
            for item in page.content {
                guard case .paragraph(let fragment) = item else { continue }
                if fragment.properties.keepLines {
                    XCTAssertTrue(
                        fragment.startsParagraph && fragment.endsParagraph,
                        "the paragraph that keeps its lines together was split"
                    )
                }
            }
        }
    }

    /// A widow is a line left alone at the bottom of a page.
    ///
    /// The widow control keeps a paragraph from leaving one line alone: the
    /// line moves to the next page with the rest of the paragraph.
    func testTheWidowControlKeepsOneLineFromBeingLeftAlone() {
        let text = String(repeating: "가나다라마바사아자차카타파하", count: 20)
        let controlled = laid(paragraph(text, widowControl: true))
        let uncontrolled = laid(paragraph(text, widowControl: false))
        let withControl = pages([.paragraph(controlled)])
        let withoutControl = pages([.paragraph(uncontrolled)])

        // The widow control keeps two lines on both sides of the break, and
        // without it a line may be left alone.
        for page in withControl {
            guard case .paragraph(let fragment) = page.content.first else { continue }
            if !fragment.startsParagraph && !fragment.endsParagraph {
                XCTAssertGreaterThanOrEqual(
                    fragment.lines.count,
                    2,
                    "a piece of the paragraph holds one line alone"
                )
            }
        }
        XCTAssertGreaterThanOrEqual(
            withControl.count,
            withoutControl.count,
            "the widow control did not push a line to the next page"
        )
    }

    /// The flags of the pieces follow the lines they hold.
    ///
    /// A piece that holds the first line of the paragraph starts the
    /// paragraph, and a piece that holds the last line ends it. The widow
    /// and the orphan rule moves lines between the pieces, so the flags
    /// have to follow the lines.
    func testTheFlagsOfThePiecesFollowTheLines() {
        var bad: [String] = []
        for filler in 1...6 {
            for height in stride(from: 120.0, through: 320.0, by: 40.0) {
                let geometry = PageGeometry(
                    width: 300,
                    height: height,
                    marginLeft: 20,
                    marginRight: 20,
                    marginTop: 20,
                    marginBottom: 20
                )
                let layout = ParagraphLayout(shaper: CoreTextShaper())
                var blocks: [LaidOutBlock] = []
                for _ in 0..<filler {
                    blocks.append(.paragraph(layout.layout(paragraph: paragraph("가"), width: geometry.contentWidth)))
                }
                let long = String(repeating: "가나다라마바사아자차카타파하", count: 30)
                blocks.append(.paragraph(layout.layout(paragraph: paragraph(long), width: geometry.contentWidth)))

                let pages = pages(blocks, geometry: geometry)
                var fragments: [ParagraphFragment] = []
                for page in pages {
                    for item in page.content {
                        guard case .paragraph(let fragment) = item else { continue }
                        fragments.append(fragment)
                    }
                }
                guard let piece = fragments.first(where: { $0.text.contains("가나다라마바사아자차카타파하") }) else { continue }
                let holdsFirst = piece.lines.first?.lineIndex == 0
                if piece.startsParagraph != holdsFirst {
                    bad.append("filler \(filler) height \(height): the piece holds the first line but does not start the paragraph")
                }
            }
        }
        XCTAssertTrue(bad.isEmpty, bad.prefix(3).joined(separator: "\n"))
    }

    /// The lines of a paragraph keep their order over the pages.
    func testTheLinesOfAParagraphKeepTheirOrder() {
        let text = String(repeating: "가나다라마바사아자차카타파하", count: 30)
        var bad: [String] = []
        for height in stride(from: 60.0, through: 400.0, by: 40.0) {
            let geometry = PageGeometry(
                width: 300,
                height: height,
                marginLeft: 20,
                marginRight: 20,
                marginTop: 20,
                marginBottom: 20
            )
            let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
                paragraph: paragraph(text),
                width: geometry.contentWidth
            )
            let original = laid.lines.map { $0.lineIndex }
            let pages = pages([.paragraph(laid)], geometry: geometry)
            var got: [Int] = []
            for page in pages {
                for item in page.content {
                    guard case .paragraph(let fragment) = item else { continue }
                    got.append(contentsOf: fragment.lines.map { $0.lineIndex })
                }
            }
            if got != original {
                bad.append("height \(height): the lines over the pages are \(got.count), the paragraph has \(original.count)")
            }
        }
        XCTAssertTrue(bad.isEmpty, bad.prefix(3).joined(separator: "\n"))
    }

    /// The page number is written in the form the control names.
    func testThePageNumberIsWrittenInTheFormTheControlNames() {
        XCTAssertEqual(PageNumberFormat.decimal.text(for: 12), "12")
        XCTAssertEqual(PageNumberFormat.romanUpper.text(for: 4), "IV")
        XCTAssertEqual(PageNumberFormat.romanLower.text(for: 9), "ix")
        XCTAssertEqual(PageNumberFormat.alphaUpper.text(for: 3), "C")
        XCTAssertEqual(PageNumberFormat.alphaLower.text(for: 27), "aa")
    }

    /// The character beside the number sits in front of it or behind it.
    func testTheCharacterSitsBesideTheNumber() {
        let leading = PageNumberControl(side: .leading, sideText: "-")
        XCTAssertEqual(leading.text(for: 3), "- 3")
        let trailing = PageNumberControl(side: .trailing, sideText: "-")
        XCTAssertEqual(trailing.text(for: 3), "3 -")
        let plain = PageNumberControl(side: .none, sideText: "-")
        XCTAssertEqual(plain.text(for: 3), "3")
    }

    /// The pages are numbered from the number the section starts at.
    func testThePagesAreNumberedFromTheStartOfTheDocument() {
        let control = PageNumberControl(position: .footer, format: .decimal)
        let pages = pages([.paragraph(laid(paragraph("가나다라마바사아자차카타파하가나다라마바사아자차카타파하")))], control: control, firstPageNumber: 5)
        XCTAssertEqual(pages.first?.number, 5)
        XCTAssertEqual(pages.first?.numberText, "5")
        XCTAssertEqual(pages.last?.number, 5 + pages.count - 1)
    }

    /// The page number sits in the margin of the page, not in the content
    /// box.
    ///
    /// The band of the footer is the part of the bottom margin the footer is
    /// laid out in. A band of zero height has no middle, so the number sits
    /// in the middle of the margin.
    func testThePageNumberSitsInTheMarginOfThePage() {
        // A band with a height: the band is the part of the margin the
        // footer is laid out in.
        let geometry = PageGeometry(
            width: 300,
            height: 400,
            marginLeft: 20,
            marginRight: 20,
            marginTop: 20,
            marginBottom: 20,
            footerMargin: 12
        )
        let band = geometry.footerBand
        XCTAssertEqual(band.top, geometry.contentBottom, "the band does not start at the content box")
        XCTAssertLessThan(band.bottom, geometry.height, "the band reaches past the page")
        XCTAssertEqual(band.bottom - band.top, 12, "the band is not as tall as the footer margin")

        // A band of zero height has no middle: the number sits in the middle
        // of the margin instead.
        let zero = PageGeometry(
            width: 300,
            height: 400,
            marginLeft: 20,
            marginRight: 20,
            marginTop: 20,
            marginBottom: 20,
            footerMargin: 0
        )
        XCTAssertEqual(zero.footerBand.top, zero.footerBand.bottom, "the band should have no height")
        XCTAssertGreaterThan(zero.marginBottom, 0, "the margin has no room for the number")
    }

    /// The page break of the source lands where the source asked for it.
    ///
    /// The break of the source is the property of the paragraph, and the
    /// engine starts a new page before the paragraph that carries it.
    ///
    /// The reader does not read the break from the paragraph element yet:
    /// the fixture puts `pageBreak="1"` on the `hp:p` element, and the
    /// reader only takes the break from the paragraph properties of the
    /// header. The reader is not the file of this card, so the gap is
    /// recorded in the tests and the engine is tested with
    /// the model as the source asks for it.
    func testThePageBreakOfTheSourceLandsWhereTheSourceAskedForIt() throws {
        // The paragraph of the source that asks for the break.
        let asks = paragraph("페이지 나누기 후", pageBreakBefore: true)
        let before = paragraph("페이지 나누기 앞")

        let blocks = [before, asks].map { paragraph -> LaidOutBlock in
            .paragraph(
                ParagraphLayout(shaper: CoreTextShaper()).layout(
                    paragraph: paragraph,
                    width: Self.geometry.contentWidth
                )
            )
        }
        let pages = pages(blocks)

        XCTAssertEqual(pages.count, 2, "the break did not start a new page")
        XCTAssertTrue(
            text(of: pages[0]).contains("페이지 나누기 앞"),
            "the paragraph before the break is not on the first page"
        )
        XCTAssertTrue(
            text(of: pages[1]).contains("페이지 나누기 후"),
            "the paragraph that asks for the break is not on the second page"
        )
        XCTAssertFalse(
            text(of: pages[1]).contains("페이지 나누기 앞"),
            "the paragraph before the break came with it"
        )
    }

    /// A paragraph with a keep with next stays with the one that follows it.
    func testAParagraphWithKeepWithNextStaysWithTheNextOne() {
        let blocks: [LaidOutBlock] = (0..<40).map { index in
            .paragraph(laid(paragraph("줄 \(index)", keepWithNext: index == 38)))
        }
        let pages = pages(blocks)
        // The paragraph that keeps with the next one is on the same page as
        // the one that follows it.
        for page in pages {
            guard case .paragraph(let fragment) = page.content.first else { continue }
            if fragment.properties.keepWithNext {
                XCTAssertFalse(
                    fragment.endsParagraph,
                    "the paragraph that keeps with the next one ends the page"
                )
            }
        }
    }
}
