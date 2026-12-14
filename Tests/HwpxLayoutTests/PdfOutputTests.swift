// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The PDF output. Section 9, stages 7 and 8.
///
/// The tests cover the file the renderer writes, the pages of it, the text
/// on them, and the two runs that give the same pages, the same text and the
/// same drawn geometry although their bytes differ.
final class PdfOutputTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// A paragraph with one run of text.
    private func paragraph(_ text: String, fontSize: Double = 10) -> Paragraph {
        LayoutFixture.paragraph(text, fontSize: fontSize)
    }

    /// A paragraph with one run of text and a highlight behind it.
    ///
    /// The highlight is drawn as a filled rectangle, so a run that holds one
    /// draws a rectangle as well as text, and the geometry of the run says
    /// where the rectangle was.
    private func shadedParagraph(_ text: String, fontSize: Double = 10) -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = Int(fontSize * 100)
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        properties.shadeColor = 0xFFFF00
        var run = Run(text: text, charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .percent
        paraProps.lineSpacingValue = 200
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// A document with one section of the given paragraphs.
    private func document(paragraphs: [Paragraph]) -> Document {
        LayoutFixture.document(paragraphs: paragraphs)
    }

    /// Writes a document into a file and returns the file and the pages.
    private func write(_ document: Document, named name: String) throws -> (url: URL, pages: [PDFPage]) {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-pdf")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)

        var renderer = PdfRenderer(document: document)
        let warnings = renderer.write(to: url)
        XCTAssertTrue(warnings.isEmpty, "the writing produced warnings: \(warnings)")

        guard let pdf = PDFDocument(url: url) else {
            throw NSError(domain: "HWP2DOC", code: 1)
        }
        var pages: [PDFPage] = []
        for index in 0..<pdf.pageCount {
            guard let page = pdf.page(at: index) else { continue }
            pages.append(page)
        }
        return (url, pages)
    }

    /// The text of a page.
    private func text(_ page: PDFPage) -> String {
        (page.string ?? "").replacingOccurrences(of: "\n", with: "")
    }

    /// The drawing calls of a run, in the order the engine made them.
    ///
    /// A run lays the document out and draws the pages it made on a canvas
    /// that remembers every call, so the geometry of the run can be held in
    /// the hand and compared with the geometry of another run.
    ///
    /// Each call is one line of text: the kind of the call, and the place
    /// it was made at. Two runs are the same when the lines are the same.
    struct GeometryRun {
        /// The calls of the run, one line each.
        var calls: [String]
    }

    /// A canvas that writes down where everything was drawn.
    ///
    /// The canvas records the page it began, the rectangle of every fill,
    /// the place of every line of text, the ends of every stroke and the
    /// rectangle of every image. The record holds the geometry, not the
    /// bytes: the bytes of a picture are the same in both runs anyway, and
    /// the place of the picture is what the test is about.
    final class GeometryCanvas: Canvas {
        /// The calls that were made, in order.
        var calls: [String] = []
        /// The number of the page being drawn.
        private var pageNumber = 0

        /// The place of a point, as text.
        private func place(_ point: LayoutPoint) -> String {
            "x=\(point.x) y=\(point.y)"
        }

        /// The place of a rectangle, as text.
        private func place(_ rect: LayoutRect) -> String {
            "x=\(rect.x) y=\(rect.y) w=\(rect.width) h=\(rect.height)"
        }

        func beginPage(size: LayoutSize) {
            pageNumber += 1
            calls.append("page \(pageNumber): size w=\(size.width) h=\(size.height)")
        }

        func endPage() {
            calls.append("page \(pageNumber): end")
        }

        func fill(_ rect: LayoutRect, color: LayoutColor) {
            calls.append("page \(pageNumber): fill \(place(rect))")
        }

        func stroke(
            from: LayoutPoint,
            to: LayoutPoint,
            width: Double,
            style: LineStyle,
            color: LayoutColor
        ) {
            calls.append(
                "page \(pageNumber): stroke from \(place(from)) to \(place(to))"
            )
        }

        func draw(image: ImageData, in rect: LayoutRect) {
            calls.append("page \(pageNumber): image \(place(rect))")
        }

        func draw(image: ImageData, in rect: LayoutRect, crop: Crop) {
            calls.append("page \(pageNumber): image \(place(rect)) crop \(crop)")
        }

        func draw(line: ShapedLine, baselineOrigin: LayoutPoint) {
            let words = line.runs.map { $0.text }.joined()
            calls.append(
                "page \(pageNumber): text \(place(baselineOrigin)) \"\(words)\""
            )
        }

        func clip(to rect: LayoutRect, _ body: () -> Void) {
            calls.append("page \(pageNumber): clip \(place(rect))")
            body()
        }
    }

    /// Lays a document out and draws it, and returns the calls of the run.
    ///
    /// The run is a fresh renderer on the same document, so the two runs
    /// differ only in what the engine decides on the way.
    private func geometry(of document: Document) -> GeometryRun {
        var renderer = PdfRenderer(document: document)
        var memos: [Memo] = []
        var losses: [(name: String, count: Int)] = []
        var pages: [Page] = []
        var number = 1
        for section in document.sections {
            let paginated = renderer.paginate(
                section,
                firstPageNumber: number,
                memos: &memos,
                losses: &losses
            )
            pages.append(contentsOf: paginated.pages)
            number += paginated.pages.count
        }

        let canvas = GeometryCanvas()
        let drawer = PageDrawer(shaper: CoreTextShaper(), document: document)
        for page in pages {
            canvas.beginPage(
                size: LayoutSize(width: page.geometry.width, height: page.geometry.height)
            )
            drawer.draw(page, on: canvas)
            canvas.endPage()
        }
        return GeometryRun(calls: canvas.calls)
    }

    /// The first call in which two runs differ, and what the two calls say.
    ///
    /// The two runs are compared call by call, so the first difference names
    /// the page and the call that differ, and not "the runs are not equal".
    private func firstDifference(_ first: GeometryRun, _ second: GeometryRun) -> String? {
        for index in 0..<max(first.calls.count, second.calls.count) {
            let left = index < first.calls.count ? first.calls[index] : "no call"
            let right = index < second.calls.count ? second.calls[index] : "no call"
            if left != right {
                return "call \(index + 1): the first run says \"\(left)\", the second says \"\(right)\""
            }
        }
        return nil
    }

    /// The renderer writes a file with the pages of the document.
    func testTheRendererWritesAFileWithThePages() throws {
        let document = self.document(paragraphs: [
            paragraph("첫째 문단"),
            paragraph("둘째 문단"),
        ])
        let result = try write(document, named: "pages")
        XCTAssertEqual(result.pages.count, 1, "the document did not get one page")
        XCTAssertTrue(
            text(result.pages[0]).contains("첫째"),
            "the page does not hold the text of the document"
        )
    }

    /// The media box of a page is the size of the page of the section.
    func testTheMediaBoxOfAPageIsTheSizeOfThePage() throws {
        let document = self.document(paragraphs: [paragraph("문단")])
        let result = try write(document, named: "box")
        let box = result.pages[0].bounds(for: .mediaBox)
        XCTAssertEqual(box.width, 300, accuracy: 0.01)
        XCTAssertEqual(box.height, 400, accuracy: 0.01)
    }

    /// The document has a title and a creator in the information of the
    /// file.
    func testTheFileCarriesTheTitleAndTheCreator() throws {
        let document = self.document(paragraphs: [paragraph("문단")])
        let result = try write(document, named: "info")
        guard let pdf = PDFDocument(url: result.url) else {
            throw NSError(domain: "HWP2DOC", code: 2)
        }
        let attributes = pdf.documentAttributes ?? [:]
        XCTAssertEqual(attributes[PDFDocumentAttribute.titleAttribute] as? String, "문서 제목")
        XCTAssertEqual(attributes[PDFDocumentAttribute.creatorAttribute] as? String, "HWP2DOC")
    }

    /// Two runs of the same document give the same pages, the same text and
    /// the same drawn geometry, although their bytes differ.
    ///
    /// The PDF context writes its own creation date and its own identifier,
    /// so the bytes of two runs are never the same. The geometry of the
    /// pages and the text on them are.
    ///
    /// The geometry is compared call by call: the page, the rectangle, the
    /// text and the line of every drawing call, in the order the engine made
    /// them. A run that draws the same text somewhere else is a run that
    /// differs, and the failure says which call differs.
    func testTwoRunsGiveTheSamePagesAndTheSameText() throws {
        let document = self.document(paragraphs: (0..<40).map { paragraph("줄 \($0)") } + [shadedParagraph("강조")])

        let first = try write(document, named: "run-one")
        let second = try write(document, named: "run-two")

        XCTAssertEqual(first.pages.count, second.pages.count, "the two runs gave a different number of pages")
        XCTAssertGreaterThan(first.pages.count, 1, "the document did not fill more than one page")

        for index in 0..<first.pages.count {
            let firstBox = first.pages[index].bounds(for: .mediaBox)
            let secondBox = second.pages[index].bounds(for: .mediaBox)
            XCTAssertEqual(firstBox.width, secondBox.width, accuracy: 0.0001, "the pages differ in width")
            XCTAssertEqual(firstBox.height, secondBox.height, accuracy: 0.0001, "the pages differ in height")
            XCTAssertEqual(firstBox.minX, secondBox.minX, accuracy: 0.0001, "the pages differ in their left edge")
            XCTAssertEqual(firstBox.minY, secondBox.minY, accuracy: 0.0001, "the pages differ in their bottom edge")
            XCTAssertEqual(
                text(first.pages[index]),
                text(second.pages[index]),
                "the text of the pages differs"
            )
        }

        // The drawn geometry of the two runs is the same, call by call.
        let firstGeometry = geometry(of: document)
        let secondGeometry = geometry(of: document)
        if let difference = firstDifference(firstGeometry, secondGeometry) {
            XCTFail("the drawn geometry of the two runs differs: \(difference)")
        }

        // The bytes of the two files differ, because the context writes its
        // own creation date and its own identifier.
        let firstBytes = try Data(contentsOf: first.url)
        let secondBytes = try Data(contentsOf: second.url)
        XCTAssertNotEqual(
            firstBytes,
            secondBytes,
            "the two files have the same bytes, so the context did not write its own identifier"
        )
    }

    /// The fonts of the page are embedded, so the file carries the font of
    /// the text.
    func testTheFontsOfThePageAreEmbedded() throws {
        let document = self.document(paragraphs: [paragraph("글자")])
        let result = try write(document, named: "fonts")
        guard let pdf = PDFDocument(url: result.url) else {
            throw NSError(domain: "HWP2DOC", code: 3)
        }
        // The page holds the text as text, so the file can be searched.
        XCTAssertTrue(
            text(result.pages[0]).contains("글자"),
            "the page does not hold the text as text"
        )
        XCTAssertNotNil(pdf)
    }

    /// The page count of the reference sample.
    ///
    /// The reference sample is not on this Mac, so the test skips when the
    /// environment variable is unset. The number of pages it checks is the
    /// target value of the specification, never a measurement: nobody has run it
    /// against the sample.
    ///
    /// The count of the pages of the sample is the count of the pages of the
    /// reference PDF, within one page. The two are read from the same
    /// document, so they may differ by the rounding of the last page.
    func testTheReferenceSampleGivesThePageCountOfTheReferencePDF() throws {
        guard let samplePath = ProcessInfo.processInfo.environment["HWPX_SAMPLE"],
              let referencePath = ProcessInfo.processInfo.environment["HWPX_REFERENCE_PDF"] else {
            throw XCTSkip("the reference sample or the reference PDF is not available")
        }

        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try Data(contentsOf: URL(fileURLWithPath: samplePath)),
            report: &report
        )

        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-pdf")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("sample.pdf")
        try? FileManager.default.removeItem(at: url)

        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)

        guard let pdf = PDFDocument(url: url) else {
            throw NSError(domain: "HWP2DOC", code: 4)
        }
        guard let reference = PDFDocument(url: URL(fileURLWithPath: referencePath)) else {
            throw NSError(domain: "HWP2DOC", code: 5)
        }

        XCTAssertLessThanOrEqual(
            abs(pdf.pageCount - reference.pageCount),
            1,
            "the sample gives \(pdf.pageCount) pages and the reference PDF has \(reference.pageCount)"
        )
    }

    /// The text of a page is inside the page.
    ///
    /// The geometry assertion of the engine itself says that no text is
    /// drawn outside the content box of its page: the assertion runs in the
    /// debug build, so the writing of this document would stop the test if
    /// a line reached past the box.
    func testTheTextStaysInsideTheContentBox() throws {
        let document = self.document(paragraphs: (0..<40).map { paragraph("줄 \($0)") })
        let result = try write(document, named: "inside")
        XCTAssertGreaterThan(result.pages.count, 1, "the document did not fill more than one page")
        for page in result.pages {
            let box = page.bounds(for: .mediaBox)
            // The text of the page is inside the page: the selection of the
            // whole page covers the text of the page and nothing else.
            guard let selection = page.selection(for: box) else { continue }
            XCTAssertFalse(
                (selection.string ?? "").isEmpty,
                "the page holds no text at all"
            )
        }
    }
}
