// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The two PDF text checks of section 15.
///
/// The first check compares the text the engine drew with the text of the
/// document: the dump of the drawn text, without the page numbers and
/// without the header rows a table repeats, must equal the text of the
/// document without the text of the memos, in order.
///
/// The second check compares the engine with the PDF file: every line the
/// engine drew on a page must occur in the text PDFKit reads from that
/// page, with all the whitespace taken out.
final class PdfTextChecks: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// A paragraph with one run of text.
    private func paragraph(_ text: String, fontSize: Double = 10) -> Paragraph {
        LayoutFixture.paragraph(text, fontSize: fontSize)
    }

    /// A cell with a text.
    private func cell(
        row: Int,
        column: Int,
        width: Int = 10000,
        height: Int = 0,
        text: String = "",
        isHeader: Bool = false
    ) -> TableCell {
        TableCell(
            row: row,
            column: column,
            rowSpan: 1,
            columnSpan: 1,
            width: .hwp(width),
            height: .hwp(height),
            isHeader: isHeader,
            paragraphs: text.isEmpty ? [] : [paragraph(text)]
        )
    }

    /// A document with one section of the given blocks.
    private func document(blocks: [Block]) -> Document {
        let setup = PageSetup(
            width: .points(300),
            height: .points(400),
            marginLeft: .points(20),
            marginRight: .points(20),
            marginTop: .points(20),
            marginBottom: .points(20)
        )
        let section = Section(
            page: setup,
            columns: ColumnSetup(),
            headers: [],
            footers: [],
            blocks: blocks
        )
        return Document(sections: [section])
    }

    /// The pages of a document, as the engine laid them out.
    private func pages(of document: Document) -> [Page] {
        var renderer = PdfRenderer(document: document)
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        var all: [Page] = []
        var number = 1
        for section in document.sections {
            let paginated = renderer.paginate(
                section,
                firstPageNumber: number,
                memos: &memos,
                losses: &losses
            )
            all.append(contentsOf: paginated.pages)
            number += paginated.pages.count
        }
        return all
    }

    /// Writes a document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-text")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        return url
    }

    /// The text of a page, with all the whitespace taken out.
    private func squeezed(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .joined()
    }

    /// The first check of section 15: the text the engine drew is the text
    /// of the document, without the text of the memos.
    func testTheDrawnTextIsTheTextOfTheDocument() {
        let document = self.document(blocks: [
            .paragraph(paragraph("첫째 문단")),
            .paragraph(paragraph("둘째 문단")),
        ])
        let pages = self.pages(of: document)
        let drawn = TextDump.pages(pages).joined()
        let source = TextDump.sourceText(of: document)
        XCTAssertEqual(
            drawn,
            source,
            "the text the engine drew is not the text of the document"
        )
        XCTAssertTrue(drawn.contains("첫째 문단"), "the dump does not hold the first paragraph")
        XCTAssertTrue(drawn.contains("둘째 문단"), "the dump does not hold the second paragraph")
    }

    /// The first check of section 15 holds for a table as well.
    func testTheDrawnTextIsTheTextOfTheDocumentWithATable() {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, text: "가"),
                cell(row: 0, column: 1, text: "나"),
                cell(row: 1, column: 0, text: "다"),
                cell(row: 1, column: 1, text: "라"),
            ]
        )
        let document = self.document(blocks: [
            .paragraph(paragraph("앞 문단")),
            .table(table),
            .paragraph(paragraph("뒤 문단")),
        ])
        let pages = self.pages(of: document)
        let drawn = TextDump.pages(pages).joined()
        let source = TextDump.sourceText(of: document)
        XCTAssertEqual(
            drawn,
            source,
            "the text the engine drew is not the text of the document"
        )
    }

    /// The text of a memo is not in the dump.
    ///
    /// A memo is a note for the author of the document, and it is not part
    /// of the document itself.
    func testTheTextOfAMemoIsNotInTheDump() {
        let paragraph = Paragraph(inlines: [
            .text(Run(text: "본문")),
            .memo(Memo(author: "홍길동", date: "2026-12-08", time: "10:00", text: "메모의 내용")),
        ])
        let document = self.document(blocks: [.paragraph(paragraph)])
        let pages = self.pages(of: document)
        let drawn = TextDump.pages(pages).joined()
        XCTAssertTrue(drawn.contains("본문"), "the dump does not hold the text of the document")
        XCTAssertFalse(
            drawn.contains("메모의 내용"),
            "the dump holds the text of the memo"
        )
        XCTAssertEqual(
            drawn,
            TextDump.sourceText(of: document),
            "the text the engine drew is not the text of the document"
        )
    }

    /// The header row a table repeats is not in the dump twice.
    ///
    /// The text of the document holds the row once, and the engine draws it
    /// on every continuation page.
    func testARepeatedHeaderRowIsNotInTheDumpTwice() {
        let header = cell(row: 0, column: 0, height: 2000, text: "머리글", isHeader: true)
        let table = Table(
            rowCount: 20,
            columnCount: 1,
            width: .hwp(20000),
            repeatHeader: true,
            pageBreak: .cell,
            cells: [header] + (1..<20).map { row in
                cell(row: row, column: 0, height: 2000, text: "행 \(row)")
            }
        )
        let document = self.document(blocks: [.table(table)])
        let pages = self.pages(of: document)
        XCTAssertGreaterThan(pages.count, 1, "the table did not fill more than one page")
        let drawn = TextDump.pages(pages).joined()
        let occurrences = drawn.components(separatedBy: "머리글").count - 1
        XCTAssertEqual(
            occurrences,
            1,
            "the header row is in the dump \(occurrences) times, the table repeats it on every continuation page"
        )
        XCTAssertEqual(
            drawn,
            TextDump.sourceText(of: document),
            "the text the engine drew is not the text of the document"
        )
    }

    /// The second check of section 15: every line the engine drew on a page
    /// is in the text PDFKit reads from that page.
    func testEveryLineTheEngineDrewIsInTheTextOfThePage() throws {
        let document = self.document(blocks: [
            .paragraph(paragraph("첫째 문단")),
            .paragraph(paragraph("둘째 문단")),
            .paragraph(paragraph("셋째 문단")),
        ])
        let url = try self.write(document, named: "lines")
        guard let pdf = PDFDocument(url: url) else {
            throw NSError(domain: "HWP2DOC", code: 1)
        }
        let pages = self.pages(of: document)
        XCTAssertEqual(pdf.pageCount, pages.count, "the file and the engine do not agree on the pages")
        for index in 0..<pages.count {
            guard let page = pdf.page(at: index) else { continue }
            let read = self.squeezed(page.string ?? "")
            for line in pages[index].content {
                guard case .paragraph(let fragment) = line else { continue }
                for laidOut in fragment.lines {
                    let text = self.squeezed(laidOut.runs.map { $0.run.text }.joined())
                    guard !text.isEmpty else { continue }
                    XCTAssertTrue(
                        read.contains(text),
                        "the line '\(text)' is not in the text of the page \(index + 1), the page holds '\(read)'"
                    )
                }
            }
        }
    }

    /// The second check of section 15 holds for a table as well.
    func testEveryLineOfACellIsInTheTextOfThePage() throws {
        let table = Table(
            rowCount: 2,
            columnCount: 2,
            width: .hwp(20000),
            cells: [
                cell(row: 0, column: 0, text: "가나다"),
                cell(row: 0, column: 1, text: "라마바"),
                cell(row: 1, column: 0, text: "사아자"),
                cell(row: 1, column: 1, text: "차카타"),
            ]
        )
        let document = self.document(blocks: [.table(table)])
        let url = try self.write(document, named: "cells")
        guard let pdf = PDFDocument(url: url) else {
            throw NSError(domain: "HWP2DOC", code: 2)
        }
        guard let page = pdf.page(at: 0) else {
            throw NSError(domain: "HWP2DOC", code: 3)
        }
        let read = self.squeezed(page.string ?? "")
        for text in ["가나다", "라마바", "사아자", "차카타"] {
            XCTAssertTrue(
                read.contains(self.squeezed(text)),
                "the text '\(text)' is not in the text of the page, the page holds '\(read)'"
            )
        }
    }
}
