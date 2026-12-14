// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The geometry check of a line against the box of its page.
///
/// The check holds the left edge of a line as well as the right edge, and it
/// holds the vertical fit of the line against the content box of the page.
/// A line that reaches out of the page to the side is a mistake of the
/// engine, and the assertion says so. A line that is taller than the page is
/// a document that asks for it: the report says so, and the writing goes on.
///
/// The tests use the check as it is called from the drawer and from the
/// renderer, so they read the same on the tree before the fix and on the
/// tree after it.
final class GeometryFitTests: XCTestCase {
    /// The face the tests lay out with.
    static let face = "Apple SD Gothic Neo"

    /// The geometry of the page the tests lay out on: 300 by 400 points,
    /// with a margin of 20 points on every side, so the content box is 260 by
    /// 360 points.
    private func geometry() -> PageGeometry {
        PageGeometry(
            width: 300,
            height: 400,
            marginLeft: 20,
            marginRight: 20,
            marginTop: 20,
            marginBottom: 20
        )
    }

    /// A line of text at a place, with the width and the height it takes.
    private func line(
        at x: Double,
        y: Double = 30,
        width: Double = 40,
        height: Double = 20
    ) -> LaidOutLine {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        let styled = StyledRun(text: "가나다", script: .hangul, properties: properties)
        return LaidOutLine(
            runs: [PositionedRun(run: styled, origin: LayoutPoint(x: x, y: 0), width: width)],
            origin: LayoutPoint(x: x, y: y),
            width: width,
            height: height,
            baseline: height * 0.85,
            lineIndex: 0
        )
    }

    // MARK: - The left edge

    /// A line that starts left of the content box does not fit the page.
    ///
    /// The check of the tree before the fix only held the right edge, so a
    /// line that was drawn off the left of the page passed the check.
    func testALineLeftOfTheContentBoxDoesNotFit() {
        let failure = GeometryCheck.failure(
            of: self.line(at: 10, y: 30),
            on: self.geometry(),
            name: "the paragraph"
        )
        XCTAssertNotNil(
            failure,
            "the line left of the content box passed the check"
        )
    }

    /// A line that starts at the left edge of the content box fits.
    func testALineAtTheLeftEdgeOfTheContentBoxFits() {
        let failure = GeometryCheck.failure(
            of: self.line(at: 20, y: 30),
            on: self.geometry(),
            name: "the paragraph"
        )
        XCTAssertNil(
            failure,
            "the line at the edge of the content box did not fit: \(failure?.message ?? "")"
        )
    }

    // MARK: - The vertical fit

    /// A line that is taller than the content box does not fit the page.
    ///
    /// The content box of the page is 360 points tall, and the line is 400
    /// points tall, so the line hangs over the bottom of the box.
    func testALineTallerThanTheContentBoxDoesNotFit() {
        let failure = GeometryCheck.failure(
            of: self.line(at: 20, y: 20, width: 40, height: 400),
            on: self.geometry(),
            name: "the paragraph"
        )
        XCTAssertNotNil(
            failure,
            "the line taller than the content box passed the check"
        )
    }

    /// A line that fits in the content box fits.
    func testALineThatFitsTheContentBoxFits() {
        let failure = GeometryCheck.failure(
            of: self.line(at: 20, y: 30, width: 40, height: 20),
            on: self.geometry(),
            name: "the paragraph"
        )
        XCTAssertNil(
            failure,
            "the line that fits did not fit: \(failure?.message ?? "")"
        )
    }

    // MARK: - The report

    /// A paragraph with a line that is taller than the page.
    ///
    /// The pitch of the line is 400 points, and the content box of the page
    /// is 360 points tall, so the line does not fit. The text of the line is
    /// small, so the line fits the width of the page.
    private func tallParagraph() -> Paragraph {
        var properties = CharProps(id: 0)
        properties.height = 1000
        properties.fonts = [.hangul: Self.face, .latin: Self.face]
        var run = Run(text: "가", charProps: properties)
        run.fonts = properties.fonts
        var paraProps = ParaProps(id: 0)
        paraProps.lineSpacingType = .fixed
        paraProps.lineSpacingValue = 40000
        return Paragraph(
            properties: ParagraphProperties(paraProps: paraProps),
            inlines: [.text(run)]
        )
    }

    /// Writes a document into a file and returns the file and the report.
    private func write(
        _ document: Document,
        named name: String
    ) throws -> (url: URL, report: ConversionReport) {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-geometry")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name).pdf")
        try? FileManager.default.removeItem(at: url)

        var renderer = PdfRenderer(document: document)
        var report: ConversionReport? = ConversionReport()
        _ = renderer.write(to: url, metadata: nil, appendMemos: false, report: &report)
        return (url, report ?? ConversionReport())
    }

    /// The warnings of the report about a line that does not fit.
    private func warnings(_ report: ConversionReport) -> [ConversionReport.Entry] {
        report.entries.filter { $0.code == "layout.line.too.tall" }
    }

    /// A line that is taller than the page gives a warning in the report, and
    /// the PDF is written all the same.
    func testATallLineGivesAWarningAndThePDFIsWritten() throws {
        let document = LayoutFixture.document(paragraphs: [self.tallParagraph()])
        let result = try write(document, named: "tall")
        let entries = self.warnings(result.report)
        XCTAssertEqual(
            entries.count,
            1,
            "the report does not hold the warning of the tall line: \(result.report.entries)"
        )
        XCTAssertEqual(entries.first?.severity, .warning)
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: result.url.path),
            "the PDF of the document with the tall line was not written"
        )
        // The file is a PDF with a page.
        XCTAssertEqual(PDFDocument(url: result.url)?.pageCount, 1)
    }

    /// A document whose lines fit the page gives no warning in the report.
    func testAGoodDocumentGivesNoWarning() throws {
        let document = LayoutFixture.document(paragraphs: [
            LayoutFixture.paragraph("첫째 문단"),
            LayoutFixture.paragraph("둘째 문단"),
        ])
        let result = try write(document, named: "good")
        XCTAssertEqual(
            self.warnings(result.report).count,
            0,
            "the report holds a warning for a document that fits: \(result.report.entries)"
        )
    }

    /// The report of a document with a tall line holds the warning, and the
    /// report holds no loss.
    func testTheReportHoldsTheWarningAndNoLoss() throws {
        let document = LayoutFixture.document(paragraphs: [self.tallParagraph()])
        let result = try write(document, named: "tall-report")
        let entries = self.warnings(result.report)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.severity, .warning)
        XCTAssertTrue(
            entries.first?.message.contains("400") ?? false,
            "the warning does not name the height of the line: \(entries.first?.message ?? "")"
        )
        XCTAssertEqual(
            result.report.count(of: .loss),
            0,
            "the document with the tall line holds a loss: \(result.report.entries)"
        )
    }
}
