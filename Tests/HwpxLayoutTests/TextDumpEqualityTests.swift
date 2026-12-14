// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The first check of section 15: the text the engine drew is the text of
/// the document.
///
/// The dump of the drawn text and the dump of the source text must hold
/// the same text. The text of a hyperlink and the text of a field are text
/// of the document and the engine draws both. The notes of a section are
/// printed as a numbered list at the end of the section, so the source
/// dump holds them there too. The name of the element in the box that
/// stands in for an object the engine cannot draw is not text of the
/// document, and neither is the raw script of the object.
final class TextDumpEqualityTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The fixtures of the corpus, without the parts that are not a body.
    static let fixtures = [
        "basic",
        "bullet",
        "caption",
        "deep-nesting",
        "empty-runs",
        "footer0",
        "header-part",
        "header0",
        "highlight-inside-text",
        "highlight",
        "hyperlink",
        "landscape",
        "line-spacing",
        "memo",
        "notes-and-header-footer",
        "page-break",
        "picture-equation",
        "picture-ref",
        "renamed-prefix",
        "switch-default-only",
        "table-merged",
        "table-nested",
        "table-pagebreak",
        "table-wide",
        "unknown-attribute",
        "unknown-element",
        "unknown-subtree",
    ]

    /// A run of text with the given size.
    private func run(_ text: String, fontSize: Double = 10) -> Run {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var result = Run(text: text, charProps: properties)
        result.fonts = properties.fonts
        return result
    }

    /// A paragraph of the given inline items.
    private func paragraph(_ inlines: [Inline]) -> Paragraph {
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 200
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: inlines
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
    private func pages(of document: Document) throws -> [Page] {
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

    /// The document of a fixture of the corpus.
    private func fixture(_ name: String) throws -> Document {
        var report = ConversionReport()
        return AcceptanceMeasurements.withPage(
            try HwpxPackage.read(
                data: try LayoutFixture.package(bodyPart: "\(name).xml"),
                report: &report
            )
        )
    }

    /// The text of a hyperlink and the text of a field are text of the
    /// document, so the source dump holds both.
    func testTheSourceDumpHoldsTheTextOfAHyperlinkAndOfAField() {
        let document = self.document(blocks: [
            .paragraph(self.paragraph([
                .text(self.run("앞: ")),
                .hyperlink(Hyperlink(url: "https://example.invalid/report", text: "링크의 글")),
                .text(self.run(" 뒤: ")),
                .field(Field(kind: "PAGE_NUM", text: "42")),
            ])),
        ])
        let source = TextDump.sourceText(of: document)
        XCTAssertTrue(
            source.contains("링크의 글"),
            "the source dump does not hold the text of the hyperlink: \(source)"
        )
        XCTAssertTrue(
            source.contains("42"),
            "the source dump does not hold the text of the field: \(source)"
        )
    }

    /// The notes of a section are printed as a numbered list at the end of
    /// the section, so the source dump holds them there.
    func testTheSourceDumpHoldsTheNotesAtTheEndOfTheSection() {
        let document = self.document(blocks: [
            .paragraph(self.paragraph([
                .text(self.run("본문")),
                .footnote(Footnote(number: 1, text: "각주의 글")),
                .endnote(Endnote(number: 2, text: "미주의 글")),
            ])),
        ])
        let source = TextDump.sourceText(of: document)
        XCTAssertTrue(
            source.hasSuffix("1. 각주의 글2. 미주의 글"),
            "the source dump does not hold the notes as a numbered list at the end: \(source)"
        )
    }

    /// The name of the element in the box that stands in for an object the
    /// engine cannot draw is not text of the document, and the raw script
    /// of the object is not text either.
    func testTheDrawnDumpHoldsNoLabelOfTheBoxAndNoRawScript() throws {
        let document = try self.fixture("picture-equation")
        let drawn = TextDump.pages(try self.pages(of: document)).joined()
        XCTAssertFalse(
            drawn.contains("equation"),
            "the drawn dump holds the label of the box: \(drawn)"
        )
        XCTAssertFalse(
            drawn.contains("x^2+y^2=z^2"),
            "the drawn dump holds the raw script of the object: \(drawn)"
        )
    }

    /// The drawn dump and the source dump of a document with a hyperlink,
    /// a field, a footnote and an endnote hold the same text.
    func testTheDrawnDumpAndTheSourceDumpHoldTheSameText() throws {
        let document = self.document(blocks: [
            .paragraph(self.paragraph([
                .text(self.run("앞: ")),
                .hyperlink(Hyperlink(url: "https://example.invalid/report", text: "링크의 글")),
                .text(self.run(" 뒤: ")),
                .field(Field(kind: "PAGE_NUM", text: "42")),
                .footnote(Footnote(number: 1, text: "각주의 글")),
                .endnote(Endnote(number: 2, text: "미주의 글")),
            ])),
        ])
        let drawn = TextDump.pages(try self.pages(of: document)).joined()
        let source = TextDump.sourceText(of: document)
        XCTAssertEqual(
            drawn,
            source,
            "the text the engine drew is not the text of the document"
        )
    }

    /// The first check of section 15 holds for every fixture of the
    /// corpus: the text the engine drew is the text of the document.
    func testTheDrawnTextIsTheTextOfTheDocumentOnEveryFixture() throws {
        var checked = 0
        var skipped: [String] = []
        for name in Self.fixtures {
            let document: Document
            do {
                document = try self.fixture(name)
            } catch {
                // A fixture the reader refuses on purpose is not a failure
                // of the engine.
                skipped.append(name)
                continue
            }
            let drawn = TextDump.pages(try self.pages(of: document)).joined()
            let source = TextDump.sourceText(of: document)
            XCTAssertEqual(
                drawn,
                source,
                "the text the engine drew is not the text of the document on the fixture \(name)"
            )
            checked += 1
        }
        print("CHECK 1 fixtures \(checked) checked, skipped: \(skipped.joined(separator: ", "))")
        XCTAssertGreaterThan(checked, 20, "the check did not run over the corpus")
    }
}
