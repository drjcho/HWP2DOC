// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import PDFKit
import XCTest
import HwpxKit
@testable import HwpxLayout

/// The comparison harness of section 9, stage 8, and section 15.
///
/// The harness compares the PDF the engine writes against the PDF Hangul
/// wrote: the number of the pages, and the first words of every page.
///
/// The reference sample and the reference PDF are confidential, so their
/// paths come from the environment, and the tests that need them skip
/// cleanly while the variables are unset.
final class ComparisonHarnessTests: XCTestCase {
    /// The page count of the engine and the page count of the reference
    /// PDF may differ by one page.
    ///
    /// The last page of a document may hold a few lines more or fewer, so
    /// the counts are not the same number.
    func testAPageCountThatDiffersByOneIsTheSame() {
        let harness = ComparisonHarness(
            produced: ["가나다", "라마바", "사아자"],
            reference: ["가나다", "라마바"]
        )
        let comparison = harness.compare()
        XCTAssertEqual(comparison.producedPages, 3, "the harness does not count the pages of the engine")
        XCTAssertEqual(comparison.referencePages, 2, "the harness does not count the pages of the reference PDF")
        XCTAssertTrue(comparison.isSame, "a difference of one page is not a difference")
    }

    /// A page count that differs by more than one page is a difference.
    func testAPageCountThatDiffersByTwoIsADifference() {
        let harness = ComparisonHarness(
            produced: ["가나다", "라마바", "사아자"],
            reference: ["가나다"]
        )
        let comparison = harness.compare()
        XCTAssertFalse(comparison.isSame, "a difference of two pages is not a difference")
        XCTAssertTrue(
            comparison.differences.contains { $0.contains("pages") },
            "the difference does not name the pages"
        )
    }

    /// The first words of a page are the words that are the same in both
    /// PDFs.
    ///
    /// The words after the first five are not compared: the page may hold
    /// more text in one PDF than in the other.
    func testTheFirstWordsOfAPageAreCompared() {
        let harness = ComparisonHarness(
            produced: ["가나다 라마바 사아자 자카타 파바하 그세도"],
            reference: ["가나다 라마바 사아자 자카타 파바하 다른말"]
        )
        let comparison = harness.compare()
        XCTAssertTrue(comparison.isSame, "the first five words are the same")
    }

    /// The first words of a page that are not the same are a difference.
    func testTheFirstWordsOfAPageThatAreNotTheSameAreADifference() {
        let harness = ComparisonHarness(
            produced: ["가나다 라마바 사아자 자카타 파바하"],
            reference: ["가나다 라마바 사아자 자카타 다른말"]
        )
        let comparison = harness.compare()
        XCTAssertFalse(comparison.isSame, "the fifth word is not the same")
        XCTAssertTrue(
            comparison.differences.contains { $0.contains("page 1") },
            "the difference does not name the page"
        )
    }

    /// The words of a page are the words with the whitespace taken out.
    ///
    /// The two PDFs break the lines differently, and the words are what is
    /// the same.
    func testTheWordsOfAPageAreTheWordsWithoutTheWhitespace() {
        let words = ComparisonHarness.words(of: "  가나다 \n 라마바\t사아자  ")
        XCTAssertEqual(words, ["가나다", "라마바", "사아자"], "the whitespace is not taken out")
    }

    /// The harness compares the first five words of a page.
    func testTheHarnessComparesTheFirstFiveWords() {
        let words = ComparisonHarness.words(of: "1 2 3 4 5 6 7")
        XCTAssertEqual(words, ["1", "2", "3", "4", "5"], "the harness compares more than five words")
    }

    /// The harness skips cleanly when the environment names no sample and
    /// no reference PDF.
    func testTheHarnessSkipsWhenTheEnvironmentNamesNothing() throws {
        guard !ComparisonEnvironment.isReady else {
            throw XCTSkip("the environment names a sample and a reference PDF")
        }
        XCTAssertNil(ComparisonEnvironment.samplePath, "the environment names a sample")
        XCTAssertNil(ComparisonEnvironment.referencePath, "the environment names a reference PDF")
    }

    /// The harness reads the sample and the reference PDF from the
    /// environment.
    ///
    /// The paths are confidential and come from the environment, so the
    /// harness reads the two names the specification names.
    func testTheHarnessReadsThePathsFromTheEnvironment() {
        XCTAssertEqual(ComparisonEnvironment.sampleVariable, "HWPX_SAMPLE")
        XCTAssertEqual(ComparisonEnvironment.referenceVariable, "HWPX_REFERENCE_PDF")
    }

    /// The sample and the reference PDF give the same pages.
    ///
    /// The sample is not on this Mac, so the test skips when the
    /// environment names no sample and no reference PDF.
    func testTheSampleAndTheReferencePDFGiveTheSamePages() throws {
        guard let samplePath = ComparisonEnvironment.samplePath,
              let referencePath = ComparisonEnvironment.referencePath else {
            throw XCTSkip("the reference sample or the reference PDF is not available")
        }
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try Data(contentsOf: URL(fileURLWithPath: samplePath)),
            report: &report
        )

        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-compare")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("sample.pdf")
        try? FileManager.default.removeItem(at: url)
        var renderer = PdfRenderer(document: document)
        renderer.write(to: url)

        guard let produced = PDFDocument(url: url) else {
            throw NSError(domain: "HWP2DOC", code: 6)
        }
        guard let reference = PDFDocument(url: URL(fileURLWithPath: referencePath)) else {
            throw NSError(domain: "HWP2DOC", code: 7)
        }

        let producedTexts = (0..<produced.pageCount).compactMap { index in
            produced.page(at: index)?.string
        }
        let referenceTexts = (0..<reference.pageCount).compactMap { index in
            reference.page(at: index)?.string
        }
        let harness = ComparisonHarness(produced: producedTexts, reference: referenceTexts)
        let comparison = harness.compare()
        XCTAssertTrue(
            comparison.isSame,
            "the PDF of the engine and the reference PDF are not the same: \(comparison.differences.joined(separator: "; "))"
        )
    }
}
