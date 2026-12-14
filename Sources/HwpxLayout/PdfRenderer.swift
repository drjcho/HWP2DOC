// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// The PDF output. Section 9, stages 7 and 8.
///
/// The renderer writes the pages of a document into a PDF file. The PDF
/// context is a piece of Core Graphics, so the fonts are embedded by Core
/// Graphics and the text stays selectable. The renderer drives the canvas
/// and never touches the context itself.
///
/// The bytes of two runs are not the same: the context writes its own
/// creation date and its own identifier. The geometry of the pages and the
/// text on them are the same, and a test checks that.

/// Writes a document into a PDF file.
public struct PdfRenderer {
    /// The shaper the text is shaped with.
    var shaper: TextShaper
    /// The document that is written.
    var document: Document
    /// The warnings the writing produced.
    var warnings: [String]

    /// Writes a document into a PDF file.
    ///
    /// - Parameters:
    ///   - document: the document that is written.
    public init(document: Document) {
        self.shaper = CoreTextShaper()
        self.document = document
        self.warnings = []
    }

    /// Writes a document into a PDF file, with a shaper of the caller.
    ///
    /// - Parameters:
    ///   - document: the document that is written.
    ///   - shaper: the shaper the text is shaped with.
    init(document: Document, shaper: TextShaper) {
        self.shaper = shaper
        self.document = document
        self.warnings = []
    }

    /// Writes the document into a PDF file.
    ///
    /// - Parameters:
    ///   - url: the file the PDF is written to.
    ///   - metadata: the metadata of the document, for the info dictionary
    ///     of the PDF.
    /// - Returns: the warnings the writing produced.
    @discardableResult
    public mutating func write(
        to url: URL,
        metadata: DocumentMetadata? = nil
    ) -> [String] {
        var report: ConversionReport? = nil
        return write(to: url, metadata: metadata, appendMemos: false, report: &report)
    }

    /// Writes the document into a PDF file, with the report of the writing.
    ///
    /// - Parameters:
    ///   - url: the file the PDF is written to.
    ///   - metadata: the metadata of the document, for the info dictionary
    ///     of the PDF.
    ///   - appendMemos: whether the memos of the document are printed on a
    ///     page of their own. A memo is a note for the author of the
    ///     document, and it is not part of the document itself, so it is not
    ///     drawn by default.
    ///   - report: the report the writing adds its entries to.
    /// - Returns: the warnings the writing produced.
    @discardableResult
    public mutating func write(
        to url: URL,
        metadata: DocumentMetadata? = nil,
        appendMemos: Bool = false,
        report: inout ConversionReport?
    ) -> [String] {
        let info: [String: Any] = [
            "Title": metadata?.title ?? document.metadata.title,
            "Creator": "HWP2DOC",
            "Author": metadata?.author ?? document.metadata.author,
        ]
        var pages: [Page] = []
        var pageNumber = 1
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        for section in document.sections {
            let paginated = paginate(
                section,
                firstPageNumber: pageNumber,
                memos: &memos,
                losses: &losses
            )
            pages.append(contentsOf: paginated.pages)
            pageNumber += paginated.pages.count
        }

        // The media box of the file is the size of the first page. A section
        // with another page size names its own box on every page.
        let box = pages.first.map { page in
            CGRect(x: 0, y: 0, width: page.geometry.width, height: page.geometry.height)
        } ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let file = CoreGraphicsPdfCanvas.file(at: url, box: box, info: info) else {
            warnings.append("The PDF file could not be opened for writing.")
            return warnings
        }

        var drawer = PageDrawer(shaper: shaper, document: document)
        // A line that is taller than the page is a document that asks for
        // it: the drawing goes on, and the report says so.
        var tooTall = GeometryWarnings()
        for page in pages {
            file.beginPage(size: LayoutSize(width: page.geometry.width, height: page.geometry.height))
            drawer.draw(page, on: file, warnings: tooTall)
            file.endPage()
        }

        // The memos are printed on a page of their own when the caller asks
        // for them. The report says how many there are either way.
        if appendMemos, !memos.isEmpty {
            if let page = memoPage(memos, after: pages) {
                file.beginPage(size: LayoutSize(width: page.geometry.width, height: page.geometry.height))
                drawer.draw(page, on: file, warnings: tooTall)
                file.endPage()
            }
        }
        if report != nil {
            report!.add(
                severity: .info,
                code: "memo.count",
                message: "The document holds \(memos.count) memo field\(memos.count == 1 ? "" : "s").",
                part: ""
            )
            // An object the engine cannot draw is a loss: the content of the
            // object is not in the PDF.
            for loss in losses {
                report!.add(
                    severity: .loss,
                    code: "unsupported.\(loss.name)",
                    message: "The object \"\(loss.name)\" is drawn as a gray box, and its content is not in the PDF.",
                    part: "",
                    count: loss.count
                )
            }
            // A line that does not fit in the height of the page is a
            // warning: the document asked for it, and the PDF keeps it.
            for failure in tooTall.failures {
                report!.add(
                    severity: .warning,
                    code: "layout.line.too.tall",
                    message: failure.message,
                    part: ""
                )
            }
        }

        file.close()
        return warnings
    }

    /// The pages of a section.
    ///
    /// The blocks of the section are laid out, and the laid out blocks flow
    /// into the pages of the section.
    mutating func paginate(_ section: Section, firstPageNumber: Int) -> PaginatedSection {
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        return paginate(
            section,
            firstPageNumber: firstPageNumber,
            memos: &memos,
            losses: &losses
        )
    }

    /// The pages of a section, with the memos and the losses of the section.
    mutating func paginate(
        _ section: Section,
        firstPageNumber: Int,
        memos: inout [Memo],
        losses: inout [(name: String, count: Int)]
    ) -> PaginatedSection {
        let geometry = PageGeometry(setup: section.page)
        let layout = ParagraphLayout(shaper: shaper)
        let tableLayout = TableLayout(shaper: shaper)
        let width = geometry.contentWidth

        var blocks: [LaidOutBlock] = []
        var warnings: [String] = []

        for block in section.blocks {
            switch block {
            case .paragraph(let paragraph):
                let laid = layout.layout(paragraph: paragraph, width: width) { warning in
                    warnings.append(warning)
                }
                blocks.append(.paragraph(laid))
                // The content of a paragraph that is not text stands in the
                // flow of the body after the paragraph that holds it.
                for box in boxes(of: paragraph, width: width, memos: &memos, losses: &losses) {
                    blocks.append(.box(box))
                }
            case .table(let table):
                let laid = tableLayout.layout(table: table, document: document, width: width)
                // The caption over the table comes before it and carries its
                // own binding, and the caption under it comes after it and
                // is bound to the last row of the table.
                for caption in table.captions[.top] ?? [] {
                    blocks.append(.caption(laidOut(caption, width: width), .top))
                }
                blocks.append(.table(laid, table))
                for caption in table.captions[.bottom] ?? [] {
                    blocks.append(.caption(laidOut(caption, width: width), .bottom))
                }
            case .picture(let picture):
                // A picture that floats stands in the flow of the body at
                // the place of its anchor.
                if let box = box(for: picture) {
                    blocks.append(.box(box))
                } else {
                    warnings.append("The picture \"\(picture.binaryID)\" has no image and was left out.")
                }
            case .separator:
                blocks.append(.separator)
            }
        }

        // The header and the footer of the section, and the notes of the
        // section, which are printed at the end of it.
        let builder = SectionFurnitureBuilder(shaper: shaper, document: document, width: width)
        let furniture = builder.build(for: section, warnings: &warnings)
        if !furniture.notes.isEmpty {
            for note in furniture.notes {
                blocks.append(.paragraph(note))
            }
        }

        let paginator = Paginator(
            blocks: blocks,
            geometry: geometry,
            pageNumber: pageNumberControl(of: section),
            startPageNumber: section.startPageNumber,
            firstPageNumber: firstPageNumber,
            header: furniture.header,
            footer: furniture.footer
        )
        let result = paginator.paginate()
        self.warnings.append(contentsOf: result.warnings)
        self.warnings.append(contentsOf: warnings)
        return result
    }

    /// Lays a paragraph out at the width of the content box.
    private func laidOut(_ paragraph: Paragraph, width: Double) -> LaidOutParagraph {
        ParagraphLayout(shaper: shaper).layout(paragraph: paragraph, width: width)
    }

    /// The boxes of the content of a paragraph that is not text.
    ///
    /// A picture inside a paragraph and an object the engine cannot draw
    /// are both boxes. A memo is not a box: the memo is collected and, when
    /// the caller asks for it, printed on a page of its own.
    ///
    /// - Parameters:
    ///   - paragraph: the paragraph to walk.
    ///   - width: the width of the content box of the page.
    ///   - memos: the memos of the paragraph are added to it.
    ///   - losses: the objects the engine cannot draw are added to it.
    private func boxes(
        of paragraph: Paragraph,
        width: Double,
        memos: inout [Memo],
        losses: inout [(name: String, count: Int)]
    ) -> [InlineBox] {
        var found: [InlineBox] = []
        for inline in paragraph.inlines {
            switch inline {
            case .picture(let picture):
                if let box = box(for: picture) {
                    found.append(box)
                }
            case .unsupported(let object):
                let name = ContentLayout.name(of: object)
                losses.append((name: name, count: 1))
                found.append(
                    InlineBox(
                        label: name,
                        size: LayoutSize(width: min(width, 120), height: 24)
                    )
                )
            case .memo(let memo):
                memos.append(memo)
            case .group(let group):
                let inner = Paragraph(
                    properties: paragraph.properties,
                    inlines: group
                )
                found.append(
                    contentsOf: boxes(of: inner, width: width, memos: &memos, losses: &losses)
                )
            default:
                break
            }
        }
        return found
    }

    /// The box of a picture.
    ///
    /// The box holds the image of the picture, drawn at the size the
    /// document asks for. The crop of the picture is applied when the
    /// picture shows only a part of its image. A picture whose image is
    /// missing has no box, so the caller says so in a warning.
    private func box(for picture: Picture) -> InlineBox? {
        guard let image = ImageDecoder.data(of: document.binaries[picture.binaryID]) else {
            return nil
        }
        let size = ContentLayout.size(of: picture)
        guard size.width > 0, size.height > 0 else { return nil }
        return InlineBox(
            label: "",
            image: image,
            crop: ContentLayout.crop(of: picture),
            size: size
        )
    }

    /// The page that holds the memos of the document.
    ///
    /// The memos are printed as a numbered list. The page has the size of
    /// the last page of the document, so the file holds one page size.
    func memoPage(_ memos: [Memo], after pages: [Page]) -> Page? {
        guard let last = pages.last else { return nil }
        let geometry = last.geometry
        var content: [PageContent] = []
        var y = geometry.contentTop
        for (index, memo) in memos.enumerated() {
            let text = memoText(index + 1, memo)
            let paragraph = Paragraph(
                properties: ParagraphProperties(paraProps: ParaProps(id: 0)),
                inlines: [.text(Run(text: text))]
            )
            let laid = laidOut(paragraph, width: geometry.contentWidth)
            let fragment = ParagraphFragment(
                lines: laid.lines,
                spaceBefore: index == 0 ? 0 : 6,
                spaceAfter: 0,
                properties: laid.properties,
                alignment: laid.alignment,
                indentLeft: laid.indentLeft,
                indentRight: laid.indentRight,
                indentFirstLine: laid.indentFirstLine,
                startsParagraph: true,
                endsParagraph: true
            )
            content.append(.paragraph(fragment))
            y += fragment.height
            if y > geometry.contentBottom {
                break
            }
        }
        return Page(
            geometry: geometry,
            content: content,
            number: (last.number) + 1,
            sectionNumber: last.sectionNumber + 1,
            numberText: "",
            header: last.header,
            footer: last.footer
        )
    }

    /// The text of one memo, as it is printed on the page of the memos.
    private func memoText(_ number: Int, _ memo: Memo) -> String {
        var parts: [String] = ["\(number)."]
        if !memo.author.isEmpty {
            parts.append(memo.author)
        }
        let date = [memo.date, memo.time].filter { !$0.isEmpty }.joined(separator: " ")
        if !date.isEmpty {
            parts.append(date)
        }
        if !memo.text.isEmpty {
            parts.append(memo.text)
        }
        return parts.joined(separator: " ")
    }

    /// The page number control of a section.
    ///
    /// The control is not in the model yet: the reader does not read the
    /// page number control of a section. A section whose footer carries a
    /// page number field gets the plain number in the footer.
    func pageNumberControl(of section: Section) -> PageNumberControl? {
        let hasNumber = section.footers.contains { footer in
            footer.paragraphs.contains { paragraph in
                paragraph.inlines.contains { inline in
                    if case .field(let field) = inline { return field.kind == "PAGE_NUM" }
                    return false
                }
            }
        }
        guard hasNumber else { return nil }
        return PageNumberControl(position: .footer, format: .decimal, side: .none, sideText: "")
    }
}
