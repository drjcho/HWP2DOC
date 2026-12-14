// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The comparison of a conversion against a PDF that Hangul produced.
/// Section 9, stage 8, and section 15.
///
/// The harness reads the reference PDF and the file to convert, converts the
/// file, and compares the two: the number of the pages, and the first words
/// of every page. The comparison is the one the specification asks for, so a
/// difference in the layout of the engine shows up as a difference in the
/// comparison.
///
/// The reading of a PDF is a seam: the layer does not read PDF files, it
/// asks for the text of every page and compares what it is given.
struct ComparisonHarness {
    /// The number of the words the harness compares on a page.
    ///
    /// The first words of a page are the words a reader sees first, and
    /// they are the same in both PDFs when the two lay the page out the
    /// same way.
    static let wordsPerPage = 5

    /// The number of pages the two PDFs may differ by.
    ///
    /// The last page of a document may hold a few lines more or fewer, so
    /// the count of the pages may differ by one.
    static let pageTolerance = 1

    /// The text of every page of a PDF.
    ///
    /// The pages are in order, and the text of a page is the text of the
    /// page as it is read.
    typealias PageTexts = [String]

    /// The text of every page of the PDF the engine wrote.
    var produced: PageTexts

    /// The text of every page of the PDF Hangul wrote.
    var reference: PageTexts

    init(produced: PageTexts, reference: PageTexts) {
        self.produced = produced
        self.reference = reference
    }

    /// The comparison of the two PDFs.
    func compare() -> Comparison {
        var differences: [String] = []
        let countDifference = abs(produced.count - reference.count)
        if countDifference > Self.pageTolerance {
            differences.append(
                "the PDF of the engine holds \(produced.count) pages and the reference PDF holds \(reference.count)"
            )
        }
        // The pages that both PDFs have are compared word by word. A page
        // that only one of them has is a difference of the page count
        // alone, and it is already named.
        let shared = min(produced.count, reference.count)
        for index in 0..<shared {
            let mine = Self.words(of: produced[index])
            let theirs = Self.words(of: reference[index])
            if mine != theirs {
                differences.append(
                    "the page \(index + 1) starts with \(mine.joined(separator: " ")) in the PDF of the engine and with \(theirs.joined(separator: " ")) in the reference PDF"
                )
            }
        }
        return Comparison(
            producedPages: produced.count,
            referencePages: reference.count,
            differences: differences
        )
    }

    /// The first words of a page, with the whitespace taken out.
    ///
    /// The whitespace is taken out, because the two PDFs break the lines
    /// differently and the words are what is the same.
    static func words(of text: String) -> [String] {
        let squeezed = text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return Array(squeezed.prefix(wordsPerPage))
    }

    /// The result of a comparison.
    struct Comparison: Equatable, Sendable {
        /// The number of the pages of the PDF of the engine.
        var producedPages: Int
        /// The number of the pages of the reference PDF.
        var referencePages: Int
        /// The differences between the two PDFs.
        var differences: [String]

        init(producedPages: Int, referencePages: Int, differences: [String]) {
            self.producedPages = producedPages
            self.referencePages = referencePages
            self.differences = differences
        }

        /// Whether the two PDFs are the same.
        var isSame: Bool {
            differences.isEmpty
        }
    }
}

/// The environment of the comparison harness. Section 15.
///
/// The reference sample and the reference PDF are confidential, so their
/// paths come from the environment. The harness skips cleanly when either
/// of them is unset, and the continuous integration runs without them.
enum ComparisonEnvironment {
    /// The name of the variable that holds the path of the sample.
    static let sampleVariable = "HWPX_SAMPLE"
    /// The name of the variable that holds the path of the reference PDF.
    static let referenceVariable = "HWPX_REFERENCE_PDF"

    /// The path of the sample, when the environment names one.
    static var samplePath: String? {
        ProcessInfo.processInfo.environment[sampleVariable]
    }

    /// The path of the reference PDF, when the environment names one.
    static var referencePath: String? {
        ProcessInfo.processInfo.environment[referenceVariable]
    }

    /// Whether the harness can run.
    ///
    /// The harness needs the sample and the reference PDF. Without both of
    /// them there is nothing to compare, so the harness skips.
    static var isReady: Bool {
        samplePath != nil && referencePath != nil
    }
}
