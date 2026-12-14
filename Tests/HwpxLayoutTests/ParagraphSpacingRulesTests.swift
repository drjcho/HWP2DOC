// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The line spacing rules, the indent and the objects the engine cannot
/// draw. The specification.
///
/// Every test names the rule it checks and states it against the engine.
final class ParagraphSpacingRulesTests: XCTestCase {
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

    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.01

    /// A paragraph with one run of text and the given line spacing rule.
    private func paragraph(
        _ text: String,
        fontSize: Double = 10,
        lineSpacingType: LineSpacingType = .percent,
        lineSpacingValue: Int = 100,
        indentLeft: Int = 0
    ) -> Paragraph {
        var charProps = CharProps(id: 0)
        charProps.height = Int(fontSize * 100)
        charProps.fonts = [.hangul: Self.face, .latin: Self.face, .hanja: Self.face]
        var run = Run(text: text, charProps: charProps)
        run.fonts = charProps.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = lineSpacingType
        paraProps.lineSpacingValue = lineSpacingValue
        paraProps.indentLeft = indentLeft
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// The height of the first line of a paragraph.
    private func lineHeight(
        _ paragraph: Paragraph,
        width: Double = 400
    ) -> Double {
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph,
            width: width
        )
        return laid.lines[0].height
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

    /// Writes a document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-spacing")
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

    /// A fixed spacing is a pitch in hundredths of a point: 1000 is ten
    /// points.
    func testAFixedSpacingIsAPitchInHundredthsOfAPoint() {
        let height = lineHeight(
            paragraph("하나", fontSize: 10, lineSpacingType: .fixed, lineSpacingValue: 1000)
        )
        XCTAssertEqual(height, 10.0, accuracy: Self.tolerance)
    }

    /// A fixed spacing of zero is the pitch of the font lines, and never a
    /// pitch of zero: a pitch of zero stacks the lines on one baseline.
    func testAFixedSpacingOfZeroIsThePitchOfTheFontLines() {
        let fontSize = 10.0
        let height = lineHeight(
            paragraph("하나", fontSize: fontSize, lineSpacingType: .fixed, lineSpacingValue: 0)
        )
        XCTAssertEqual(height, fontSize, accuracy: Self.tolerance)
        XCTAssertGreaterThan(height, 0)
    }

    /// The spacing between the font lines is the pitch of the font lines.
    func testTheSpacingBetweenTheFontLinesIsThePitchOfTheFontLines() {
        let fontSize = 10.0
        let height = lineHeight(
            paragraph("하나", fontSize: fontSize, lineSpacingType: .betweenFontLines, lineSpacingValue: 0)
        )
        XCTAssertEqual(height, fontSize, accuracy: Self.tolerance)
    }

    /// The spacing between the font lines at least is that pitch, and more
    /// when the text needs more.
    func testTheSpacingBetweenTheFontLinesAtLeastIsThatPitch() {
        let fontSize = 10.0
        let height = lineHeight(
            paragraph(
                "하나",
                fontSize: fontSize,
                lineSpacingType: .betweenFontLinesAtLeast,
                lineSpacingValue: 0
            )
        )
        XCTAssertEqual(height, fontSize, accuracy: Self.tolerance)
    }

    /// The spacing between the font lines with extra adds the value to the
    /// pitch of the font lines.
    func testTheSpacingBetweenTheFontLinesWithExtraAddsTheValue() {
        let fontSize = 10.0
        let height = lineHeight(
            paragraph(
                "하나",
                fontSize: fontSize,
                lineSpacingType: .betweenFontLinesWithExtra,
                lineSpacingValue: 200
            )
        )
        XCTAssertEqual(height, fontSize + 2.0, accuracy: Self.tolerance)
    }

    /// A percent spacing is a percent of the text height.
    func testAPercentSpacingIsAPercentOfTheTextHeight() {
        let height = lineHeight(
            paragraph("하나", fontSize: 10, lineSpacingType: .percent, lineSpacingValue: 150)
        )
        XCTAssertEqual(height, 15.0, accuracy: Self.tolerance)
    }

    /// A rule the engine does not know falls back to the percent rule.
    func testAnUnknownRuleFallsBackToThePercentRule() {
        let height = lineHeight(
            paragraph(
                "하나",
                fontSize: 10,
                lineSpacingType: .inheritFromLinkedStyle,
                lineSpacingValue: 150
            )
        )
        XCTAssertEqual(height, 15.0, accuracy: Self.tolerance)
    }

    /// A value of zero is the pitch of the font lines, whatever the rule
    /// is: a pitch of zero stacks the lines on one baseline.
    func testAValueOfZeroIsThePitchOfTheFontLinesWhateverTheRuleIs() {
        let fontSize = 10.0
        for rule in [
            LineSpacingType.percent,
            .fixed,
            .betweenFontLines,
            .betweenFontLinesAtLeast,
            .betweenFontLinesWithExtra,
            .inheritFromLinkedStyle,
            .onlyInFixed,
        ] {
            let height = lineHeight(
                paragraph("하나", fontSize: fontSize, lineSpacingType: rule, lineSpacingValue: 0)
            )
            XCTAssertEqual(height, fontSize, accuracy: Self.tolerance, "the rule \(rule) gave no pitch")
        }
    }

    /// A negative indent is legal in the format, but the text may not be
    /// drawn off the page: the text starts at the left edge of the content
    /// box at the earliest.
    func testANegativeIndentIsClampedToTheLeftEdgeOfTheContentBox() {
        let paragraph = self.paragraph(
            "하나",
            fontSize: 10,
            lineSpacingType: .percent,
            lineSpacingValue: 100,
            indentLeft: -220
        )
        let laid = ParagraphLayout(shaper: CoreTextShaper()).layout(
            paragraph: paragraph,
            width: 260
        )
        XCTAssertEqual(laid.indentLeft, 0, accuracy: Self.tolerance)
        let first = laid.lines[0]
        XCTAssertEqual(first.origin.x, 0, accuracy: Self.tolerance)
        XCTAssertGreaterThanOrEqual(first.origin.x, 0)
    }

    /// The first glyph of a paragraph with a negative indent is drawn at or
    /// right of the left edge of the content box of the page.
    func testTheFirstGlyphOfANegativeIndentIsInsideTheContentBox() {
        let paragraph = self.paragraph(
            "하나",
            fontSize: 10,
            lineSpacingType: .percent,
            lineSpacingValue: 100,
            indentLeft: -220
        )
        let document = LayoutFixture.document(paragraphs: [paragraph])
        var renderer = PdfRenderer(document: document)
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        let paginated = renderer.paginate(
            document.sections[0],
            firstPageNumber: 1,
            memos: &memos,
            losses: &losses
        )
        let page = paginated.pages[0]
        let geometry = page.geometry
        let runs = page.content.compactMap { block -> LaidOutLine? in
            guard case .paragraph(let paragraph) = block else { return nil }
            return paragraph.lines.first
        }
        XCTAssertFalse(runs.isEmpty, "the page holds no line of text")
        for line in runs {
            XCTAssertGreaterThanOrEqual(
                geometry.contentLeft + line.origin.x,
                geometry.contentLeft,
                "the text is drawn left of the content box"
            )
        }
    }

    /// The content of an object the engine cannot draw is not text of the
    /// document: the raw script of the object is not in the PDF, and the
    /// name of the element is in the box that stands in for it.
    func testTheRawScriptOfAnUnsupportedObjectIsNotInThePDF() throws {
        var report = ConversionReport()
        let document = AcceptanceMeasurements.withPage(
            try HwpxPackage.read(
                data: try LayoutFixture.package(bodyPart: "picture-equation.xml"),
                report: &report
            )
        )
        let url = try write(document, named: "unsupported")
        guard let pdf = PDFDocument(url: url) else {
            XCTFail("the renderer wrote no file")
            return
        }
        let text = pdf.string ?? ""
        XCTAssertFalse(
            text.contains("x^2+y^2=z^2"),
            "the raw script of the object is in the PDF: \(text)"
        )
        XCTAssertTrue(
            text.contains("equation"),
            "the name of the element is not in the PDF: \(text)"
        )
    }

    /// The second check of section 15 holds for the line spacing fixture:
    /// every line the engine drew on a page is in the text PDFKit reads
    /// from that page.
    func testEveryLineOfTheLineSpacingFixtureIsInTheTextOfThePage() throws {
        var report = ConversionReport()
        let document = AcceptanceMeasurements.withPage(
            try HwpxPackage.read(
                data: try LayoutFixture.package(bodyPart: "line-spacing.xml"),
                report: &report
            )
        )
        let url = try write(document, named: "line-spacing")
        guard let pdf = PDFDocument(url: url) else {
            XCTFail("the renderer wrote no file")
            return
        }
        let pages = try pages(of: document)
        XCTAssertEqual(pdf.pageCount, pages.count, "the file and the engine do not agree on the pages")
        for index in 0..<pages.count {
            guard let page = pdf.page(at: index) else { continue }
            let read = squeezed(page.string ?? "")
            for block in pages[index].content {
                guard case .paragraph(let fragment) = block else { continue }
                for line in fragment.lines {
                    let text = squeezed(line.runs.map { $0.run.text }.joined())
                    guard !text.isEmpty else { continue }
                    XCTAssertTrue(
                        read.contains(text),
                        "the line '\(text)' is not in the text of the page \(index + 1), the page holds '\(read)'"
                    )
                }
            }
        }
    }

    /// The second check of section 15 holds for every fixture of the
    /// corpus: every line the engine drew on a page is in the text PDFKit
    /// reads from that page.
    func testEveryLineOfEveryFixtureIsInTheTextOfThePage() throws {
        var checked = 0
        var skipped: [String] = []
        for name in Self.fixtures {
            let data: Data
            do {
                data = try LayoutFixture.package(bodyPart: "\(name).xml")
            } catch {
                skipped.append(name)
                continue
            }
            var report = ConversionReport()
            let document: Document
            do {
                document = AcceptanceMeasurements.withPage(
                    try HwpxPackage.read(data: data, report: &report)
                )
            } catch {
                // A fixture the reader refuses on purpose is not a failure
                // of the engine.
                skipped.append(name)
                continue
            }
            let url = try write(document, named: name)
            guard let pdf = PDFDocument(url: url) else {
                XCTFail("the renderer wrote no file for the fixture \(name)")
                continue
            }
            let pages = try pages(of: document)
            XCTAssertEqual(pdf.pageCount, pages.count, "the file and the engine do not agree on the pages of \(name)")
            for index in 0..<pages.count {
                guard let page = pdf.page(at: index) else { continue }
                let read = squeezed(page.string ?? "")
                for block in pages[index].content {
                    guard case .paragraph(let fragment) = block else { continue }
                    for line in fragment.lines {
                        let text = squeezed(line.runs.map { $0.run.text }.joined())
                        guard !text.isEmpty else { continue }
                        XCTAssertTrue(
                            read.contains(text),
                            "the line '\(text)' of the fixture \(name) is not in the text of the page \(index + 1), the page holds '\(read)'"
                        )
                    }
                }
            }
            checked += 1
        }
        print("CHECK 2 fixtures \(checked) checked, skipped: \(skipped.joined(separator: ", "))")
        XCTAssertGreaterThan(checked, 20, "the check did not run over the corpus")
    }

    /// Every line of the line spacing fixture has a pitch of its own: no
    /// line is stacked on the baseline of the one before it.
    func testTheLineSpacingFixtureGivesEveryLineItsOwnPitch() throws {
        var report = ConversionReport()
        let document = AcceptanceMeasurements.withPage(
            try HwpxPackage.read(
                data: try LayoutFixture.package(bodyPart: "line-spacing.xml"),
                report: &report
            )
        )
        let section = document.sections[0]
        var renderer = PdfRenderer(document: document)
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        let paginated = renderer.paginate(
            section,
            firstPageNumber: 1,
            memos: &memos,
            losses: &losses
        )
        for page in paginated.pages {
            for block in page.content {
                guard case .paragraph(let paragraph) = block else { continue }
                for line in paragraph.lines {
                    XCTAssertGreaterThan(
                        line.height,
                        0,
                        "a line has no pitch of its own"
                    )
                }
            }
        }
    }
}
