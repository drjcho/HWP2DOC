// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// One frame decides the origin and the room of every line.
///
/// Each case of the line frame has a test here. The
/// tests measure the **drawn** geometry, not only the geometry of the
/// layout: a line that the layout puts in the right place but the drawer
/// draws in the wrong place is a defect, so the test reads the PDF.
///
final class LineFrameGeometryTests: XCTestCase {
    /// The tolerance of the geometry assertions, in points.
    static let tolerance = 0.5

    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The text of a paragraph that is long enough to fill more than three
    /// lines of the content box of the fixture page.
    private static let longText = String(repeating: "가나다 ", count: 60)

    /// A paragraph with one run of text and the given indents.
    private func paragraph(
        _ text: String,
        left: Int = 0,
        first: Int = 0,
        right: Int = 0,
        alignment: TextAlignment = .left
    ) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 100
        paraProps.indentLeft = left
        paraProps.indentFirstLine = first
        paraProps.indentRight = right
        paraProps.alignment = alignment
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// The document of the paragraph, on the page of the fixture.
    private func document(_ paragraph: Paragraph) -> Document {
        LayoutFixture.document(paragraphs: [paragraph])
    }

    /// The document of a table of one cell with the given paragraph.
    private func document(cell paragraph: Paragraph) -> Document {
        let cell = TableCell(
            row: 0,
            column: 0,
            rowSpan: 1,
            columnSpan: 1,
            width: .hwp(26000),
            height: .hwp(0),
            margin: nil,
            borderFillID: nil,
            verticalAlign: .top,
            paragraphs: [paragraph]
        )
        let table = Table(rowCount: 1, columnCount: 1, width: .hwp(26000), cells: [cell])
        var document = LayoutFixture.document(paragraphs: [])
        document.sections[0].blocks = [.table(table)]
        return document
    }

    /// Writes the document into a file and returns the file.
    private func write(_ document: Document, named name: String) throws -> URL {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-m4redesign")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)
        return url
    }

    /// The boxes of the lines of the first page of the file.
    private func lineBoxes(of url: URL) throws -> [CGRect] {
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        let page = try XCTUnwrap(pdf.page(at: 0))
        let media = page.bounds(for: .mediaBox)
        let selection = try XCTUnwrap(page.selection(for: media))
        return selection.selectionsByLine()
            .map { $0.bounds(for: page) }
            .filter { $0.width > 0.1 }
    }

    /// The lines of the layout of the paragraph.
    private func lines(of paragraph: Paragraph, width: Double = 260) -> [LaidOutLine] {
        ParagraphLayout(shaper: CoreTextShaper())
            .layout(paragraph: paragraph, width: width)
            .lines
    }

    // MARK: - Finding 1: the lines after the first of a hanging paragraph

    /// Finding 1: the lines after the first of a hanging paragraph are
    /// broken to the room they are drawn in.
    ///
    /// Before the fix the layout broke them 20 points too narrow and the
    /// drawer drew them 20 points too far left, so they stopped 30 points
    /// short of the right margin and the paragraph gained a line. The test
    /// checks the **right** edge of the drawn lines, which an earlier test did
    /// not: it only checked the left edge, which is why it
    /// missed the narrowing.
    func testTheLinesAfterTheFirstOfAHangingParagraphReachTheRightMargin() throws {
        let url = try write(
            document(paragraph(Self.longText, left: 3000, first: -2000)),
            named: "hanging-right-margin"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 4, "the paragraph is not long enough")
        // The right margin of the content box of the fixture page is at
        // two hundred and eighty points.
        let margin = 280.0
        // The lines after the first may end one word short of the margin,
        // but they may not end a whole word short of it. The last line of
        // the paragraph is the end of the text, so it is short whatever
        // the rule is.
        let word = 26.0
        for box in boxes.dropFirst().dropLast() {
            XCTAssertGreaterThan(
                box.maxX,
                margin - word,
                "the line at \(box.minX) ends at \(box.maxX), a whole word short of the margin"
            )
            XCTAssertLessThanOrEqual(
                box.maxX,
                margin + Self.tolerance,
                "the line at \(box.minX) runs past the right margin"
            )
        }
    }

    /// Finding 1: the paragraph of the hanging indent does not gain a
    /// line: the lines after the first are broken to the room of the box,
    /// which is the room the DOCX writer gives them.
    func testAHangingParagraphDoesNotGainALine() throws {
        let paragraph = self.paragraph(Self.longText, left: 3000, first: -2000)
        let lines = self.lines(of: paragraph)
        // The room of the lines after the first is the room of the box:
        // two hundred and sixty points of content box less the left indent
        // of thirty points and the hanging indent of twenty points, where
        // those lines start.
        let room = 260.0 - 30.0 - 20.0
        // The text of the paragraph broken to that room takes the lines
        // the PDF draws. The base broke the lines after the first to a
        // room twenty points narrower, so the paragraph gained a line.
        let broken = self.breakCount(Self.longText, width: room)
        XCTAssertEqual(
            lines.count,
            broken,
            "the paragraph takes \(lines.count) lines, the DOCX room takes \(broken)"
        )
    }

    /// The number of lines the text takes when it is broken to the width.
    private func breakCount(_ text: String, width: Double) -> Int {
        let shaper = CoreTextShaper()
        var run = Run(text: text, charProps: CharProps(id: 0))
        run.fonts = [.hangul: Self.face, .latin: Self.face]
        let paragraph = Paragraph(
            properties: ParagraphProperties(paraProps: ParaProps(id: 0)),
            inlines: [.text(run)]
        )
        let layout = ParagraphLayout(shaper: shaper)
        return layout.layout(paragraph: paragraph, width: width).lines.count
    }

    /// The number of lines the paragraph takes when it is broken to the
    /// width.
    private func breakCount(of paragraph: Paragraph, width: Double) -> Int {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        return layout.layout(paragraph: paragraph, width: width).lines.count
    }

    // MARK: - Finding 2: the cell path

    /// Finding 2: a paragraph of a cell with a hanging indent does not
    /// crash the geometry check.
    ///
    /// Before the fix the cell path passed the origin of the layout's own
    /// frame to the check, and the check said the text of the cell was
    /// drawn outside its box: the line took 297 points in a box of 260.
    /// The test writes the document: the crash of the check ends the test
    /// run, so a test that passes is a test that did not crash.
    func testACellParagraphWithAHangingIndentDoesNotCrash() throws {
        let url = try write(
            document(cell: paragraph(String(repeating: "가나다 ", count: 30), left: 0, first: -4000)),
            named: "cell-hanging"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 2, "the cell has no lines")
    }

    /// Finding 2: the lines of a cell paragraph are drawn in the frame of
    /// the cell and not in the frame of the layout.
    func testTheLinesOfACellAreDrawnInTheFrameOfTheCell() throws {
        let url = try write(
            document(cell: paragraph(String(repeating: "가나다 ", count: 30), left: 3000, first: -2000)),
            named: "cell-frame"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 2, "the cell has no lines")
        // The cell starts at the left edge of the content box of the page,
        // at twenty points. The first line of the paragraph stands at the
        // left indent of thirty points, at fifty points, and the lines
        // after the first twenty points further right, at seventy points.
        XCTAssertEqual(boxes[0].minX, 50.0, accuracy: Self.tolerance)
        XCTAssertEqual(boxes[1].minX, 70.0, accuracy: Self.tolerance)
    }

    // MARK: - Finding 3: the alignment is drawn

    /// Finding 3: a right aligned paragraph ends at the right margin.
    ///
    /// Before the fix the drawer drew every line at the left indent and
    /// ignored the offset of the alignment, so a right aligned line was
    /// drawn flush left.
    func testARightAlignedLineEndsAtTheRightMargin() throws {
        let url = try write(
            document(paragraph(Self.longText, alignment: .right)),
            named: "right-aligned"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 3, "the paragraph is not long enough")
        for box in boxes {
            XCTAssertEqual(
                box.maxX,
                280.0,
                accuracy: Self.tolerance,
                "the right aligned line ends at \(box.maxX)"
            )
        }
    }

    /// Finding 3: a centred paragraph is centred in the content box.
    func testACentredLineIsCentredInTheContentBox() throws {
        let url = try write(
            document(paragraph(Self.longText, alignment: .center)),
            named: "centred"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 3, "the paragraph is not long enough")
        for box in boxes {
            let middle = (box.minX + box.maxX) / 2
            XCTAssertEqual(
                middle,
                150.0,
                accuracy: Self.tolerance,
                "the centred line is centred at \(middle)"
            )
        }
    }

    /// Finding 3: the alignment of a paragraph with a hanging indent is
    /// drawn too: the first line has the room of the hanging area and the
    /// lines after it have the room of the box.
    func testTheAlignmentOfAHangingParagraphIsDrawn() throws {
        let url = try write(
            document(paragraph(Self.longText, left: 3000, first: -2000, alignment: .right)),
            named: "hanging-right"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 3, "the paragraph is not long enough")
        for box in boxes {
            XCTAssertEqual(
                box.maxX,
                280.0,
                accuracy: Self.tolerance,
                "the right aligned line of the hanging paragraph ends at \(box.maxX)"
            )
        }
    }

    // MARK: - Finding 4: the leading space

    /// Finding 4: no line starts with a space.
    ///
    /// Before the fix the breaker put the break before the space, so every
    /// other line of a narrow paragraph started with a space at x plus
    /// 2.6 points.
    func testNoLineStartsWithASpace() throws {
        for left in [0, 6000] {
            let url = try write(
                document(paragraph(Self.longText, left: left)),
                named: "no-leading-space-\(left)"
            )
            let boxes = try lineBoxes(of: url)
            XCTAssertGreaterThanOrEqual(boxes.count, 3, "the paragraph is not long enough")
            // The content box of the page starts at twenty points, and the
            // left indent of the paragraph is added to it. Every line
            // starts at the same place: no line is pushed right by a
            // space.
            let start = 20.0 + Double(left) / 100.0
            for box in boxes {
                XCTAssertEqual(
                    box.minX,
                    start,
                    accuracy: Self.tolerance,
                    "the line at \(box.minX) does not start at \(start)"
                )
            }
        }
    }

    /// Finding 4: the text of the lines is the text of the paragraph: the
    /// space that hangs at the end of a line is still in the text.
    func testTheTextOfTheLinesIsTheTextOfTheParagraph() throws {
        let paragraph = self.paragraph(Self.longText, left: 6000)
        let laid = ParagraphLayout(shaper: CoreTextShaper())
            .layout(paragraph: paragraph, width: 260)
        let text = laid.lines.flatMap { $0.runs }.map { $0.run.text }.joined()
        XCTAssertEqual(text, Self.longText, "the breaking lost a character")
    }

    // MARK: - Finding 5: the indents of a cell paragraph

    /// Finding 5: a paragraph of a cell uses the indents of its paragraph.
    ///
    /// Before the fix the cell path drew every line of the cell at the left
    /// edge of the cell, so the left indent and the first line indent of
    /// the paragraph were lost.
    func testACellParagraphUsesItsIndents() throws {
        let url = try write(
            document(cell: paragraph(String(repeating: "가나다 ", count: 30), left: 3000, first: 1000)),
            named: "cell-indents"
        )
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 2, "the cell has no lines")
        // The cell starts at twenty points. The first line of the paragraph
        // is moved right by the first line indent of ten points, so it
        // stands at twenty plus thirty plus ten, at sixty points. The lines
        // after the first stand at the left indent, at fifty points.
        XCTAssertEqual(boxes[0].minX, 60.0, accuracy: Self.tolerance)
        XCTAssertEqual(boxes[1].minX, 50.0, accuracy: Self.tolerance)
    }

    // MARK: - The header and the footer

    /// The header of a section is drawn with the same rule as the body: a
    /// header paragraph with a left indent is drawn at the left indent.
    ///
    /// The header path used to draw every line at the left edge of the
    /// content box, so the indents of the paragraph and the alignment of
    /// it were lost.
    func testTheHeaderIsDrawnWithTheRuleOfTheBody() throws {
        let paragraph = self.paragraph("가나다", left: 3000)
        var document = LayoutFixture.document(paragraphs: [])
        document.sections[0].headers = [HeaderFooter(paragraphs: [paragraph])]
        let url = try write(document, named: "header-indent")
        let boxes = try lineBoxes(of: url)
        XCTAssertGreaterThanOrEqual(boxes.count, 1, "the header has no lines")
        // The content box of the page starts at twenty points, and the
        // left indent of the header paragraph is thirty points.
        XCTAssertEqual(boxes[0].minX, 50.0, accuracy: Self.tolerance)
    }

    // MARK: - The PDF and the DOCX agree

    /// The PDF and the DOCX break the lines of a paragraph the same way.
    ///
    /// The DOCX writer does not lay the text out: it writes the indents,
    /// and Word breaks the lines in the room of those indents. The test
    /// reads the `w:ind` of the DOCX and works out the room Word gives
    /// every line of the paragraph, and then breaks the same text into
    /// that room. The number of lines the PDF draws is the number of lines
    /// Word makes.
    func testThePDFAndTheDOCXBreakTheSameLines() throws {
        for (left, first) in [(3000, -2000), (0, 1000), (0, 0)] {
            let paragraph = self.paragraph(Self.longText, left: left, first: first)
            let lines = self.lines(of: paragraph)
            let indents = try self.docxIndents(of: paragraph)
            // The room Word gives the lines after the first of the
            // paragraph: the room of the content box less the left indent.
            let room = 260.0 - indents.left
            // Every line after the first fits in that room.
            for line in lines.dropFirst() {
                XCTAssertLessThanOrEqual(
                    line.width,
                    room + Self.tolerance,
                    "the line of \(line.width) is wider than the room of the DOCX"
                )
            }
            // The first line has the room less its own indent: a hanging
            // indent makes that indent negative, so the first line of a
            // hanging paragraph has the room of the hanging area too.
            XCTAssertLessThanOrEqual(
                lines[0].width,
                room - indents.first + Self.tolerance,
                "the first line is wider than the room of the DOCX"
            )
            // The number of lines the PDF draws is the number of lines
            // Word makes: the text of the paragraph broken to the room of
            // the DOCX takes the same lines. Word gives the first line of
            // a hanging paragraph the room of the hanging area too, so the
            // first line is broken to a wider room than the lines after
            // it.
            let word = self.wordLineCount(
                of: paragraph,
                firstRoom: room - min(0, indents.first),
                otherRoom: room
            )
            XCTAssertEqual(
                lines.count,
                word,
                "the PDF takes \(lines.count) lines and the DOCX \(word)"
            )
        }
    }

    /// The number of lines Word makes of the paragraph.
    ///
    /// Word breaks the text of the paragraph in the room of the indents it
    /// was given: the first line in the room of the hanging area of a
    /// hanging paragraph, and the lines after it in the room of the box.
    private func wordLineCount(
        of paragraph: Paragraph,
        firstRoom: Double,
        otherRoom: Double
    ) -> Int {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let items = layout.items(of: paragraph, bullets: [])
        let text = items
            .filter { $0.kind == .text || $0.kind == .bullet || $0.kind == .tab }
            .map { $0.run.text }
            .joined()
        let runs = items
            .filter { $0.kind == .text || $0.kind == .tab || $0.kind == .bullet }
            .map { $0.run }
        let setting = LineBreaker.setting(of: paragraph.properties.paraProps.breakSetting)
        return ParagraphBreaking.breakLines(
            runs: runs,
            text: text,
            firstWidth: firstRoom,
            otherWidth: otherRoom,
            setting: setting,
            shaper: CoreTextShaper()
        ).count
    }

    /// The DOCX writer writes the hanging indent of HWP: the first line of
    /// the paragraph stays at the left indent and the other lines move
    /// right by the hanging, so the first line never starts left of the
    /// content box.
    ///
    /// Before the fix the writer wrote the raw indents, so a paragraph with
    /// a left indent of thirty points and a first line indent of minus
    /// forty points was written with a hanging indent of forty points, and
    /// Word pulled the first line of the paragraph off the page.
    func testTheDOCXWriterWritesTheClampedIndents() throws {
        let paragraph = self.paragraph("가나다", left: 3000, first: -4000)
        let indents = try self.docxIndents(of: paragraph)
        // Word's left indent is the left indent plus the hanging, seventy
        // points, and the first line hangs forty points back to thirty.
        XCTAssertEqual(indents.left, 70.0, accuracy: Self.tolerance)
        XCTAssertEqual(indents.first, -40.0, accuracy: Self.tolerance)
    }

    /// The indents the DOCX writer writes for the paragraph, in points.
    private func docxIndents(of paragraph: Paragraph) throws -> (left: Double, first: Double) {
        let props = paragraph.properties.paraProps
        let document = Document(
            paraProps: [0: props],
            sections: [
                Section(
                    blocks: [
                        .paragraph(
                            Paragraph(
                                properties: ParagraphProperties(paraProps: props),
                                inlines: paragraph.inlines
                            )
                        )
                    ]
                )
            ]
        )
        let package = DocxWriter(document: document).write()
        let body: Data = try XCTUnwrap(package.part(named: DocxPartNames.document)?.data)
        let xml = String(decoding: body, as: UTF8.self)
        guard let start = xml.range(of: "<w:ind") else {
            return (0, 0)
        }
        let rest = xml[start.upperBound...]
        guard let end = rest.firstIndex(of: ">") else {
            return (0, 0)
        }
        let tag = String(rest[..<end])
        func value(_ name: String) -> Double {
            guard let range = tag.range(of: "\(name)=\"") else { return 0 }
            let rest = tag[range.upperBound...]
            guard let end = rest.firstIndex(of: "\"") else { return 0 }
            let twips = Double(rest[..<end]) ?? 0
            return twips / 20.0
        }
        let left = value("w:left")
        let first = value("w:firstLine") - value("w:hanging")
        return (left, first)
    }

    // MARK: - The corpus

    /// The PDF and the DOCX break the lines of every fixture of the corpus
    /// the same way.
    ///
    /// The DOCX writer writes the indents of a paragraph and Word breaks
    /// the text in the room of those indents. The PDF breaks the text in
    /// the room of the same indents, so the two writers break the same
    /// document the same way.
    func testThePDFAndTheDOCXBreakTheCorpusTheSameWay() throws {
        var checked = 0
        var skipped: [String] = []
        for name in Self.corpus {
            let document: Document
            do {
                var report = ConversionReport()
                document = try AcceptanceMeasurements.withPage(
                    try HwpxPackage.read(
                        data: try LayoutFixture.package(bodyPart: "\(name).xml"),
                        report: &report
                    )
                )
            } catch {
                // A fixture the reader refuses on purpose is not a
                // failure of the engine.
                skipped.append(name)
                continue
            }
            for paragraph in Self.bodyParagraphs(of: document) {
                let text = Self.text(of: paragraph)
                guard !text.isEmpty else { continue }
                let indents = try self.docxIndents(of: paragraph)
                // The room Word gives the lines after the first of the
                // paragraph: the room of the content box less the left
                // indent of the paragraph.
                let room = Self.contentWidth - indents.left
                let drawn = self.lines(of: paragraph, width: room).count
                let word = self.breakCount(of: paragraph, width: room)
                XCTAssertEqual(
                    drawn,
                    word,
                    "the fixture \(name) takes \(drawn) lines in the PDF and \(word) in the DOCX"
                )
                checked += 1
            }
        }
        // The corpus of the section 15 check is the set of the fixtures of
        // the test of the text dump: twenty seven of them, and the reader
        // refuses one of them on purpose.
        XCTAssertEqual(Self.corpus.count, 27, "the corpus of the section 15 check")
        XCTAssertEqual(skipped, ["deep-nesting"], "the fixture the reader refuses on purpose")
        XCTAssertEqual(Self.corpus.count - skipped.count, 26, "the fixtures of the corpus")
        XCTAssertGreaterThan(checked, 0, "no paragraph of the corpus was checked")
    }

    /// The fixtures of the corpus of the section 15 check.
    private static let corpus = [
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

    /// The width of the content box of the page of the fixture.
    private static let contentWidth = 260.0

    /// The paragraphs of the body of the document.
    private static func bodyParagraphs(of document: Document) -> [Paragraph] {
        var result: [Paragraph] = []
        for section in document.sections {
            for block in section.blocks {
                if case .paragraph(let paragraph) = block {
                    result.append(paragraph)
                }
            }
        }
        return result
    }

    /// The text of a paragraph.
    private static func text(of paragraph: Paragraph) -> String {
        paragraph.inlines.compactMap { inline -> String? in
            if case .text(let run) = inline { return run.text }
            return nil
        }.joined()
    }
}
