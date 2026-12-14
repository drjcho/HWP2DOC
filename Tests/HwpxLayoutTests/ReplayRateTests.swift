// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The replay rate of the layout. Section 9.
///
/// The replay rate is the share of the body paragraphs that the layout
/// lays out in the replay mode, the mode that uses the line breaks the
/// document carries in its cached line segments.
///
/// The rate of the synthetic fixtures is a measurement, and the rate of the
/// reference sample is the acceptance criterion: 90
/// percent of the body paragraphs. The reference sample is not on this Mac,
/// so the acceptance test skips while `HWPX_SAMPLE` is unset.
final class ReplayRateTests: XCTestCase {
    /// The share of the body paragraphs the reference sample must reach.
    static let sampleTarget = 0.9

    /// The width the paragraphs are laid out at, in points.
    ///
    /// The width is the width of an A4 page without its margins, which is
    /// wide enough for the text of the fixtures.
    static let width = 595.0

    /// The folder of the bundled fonts, at the root of the package.
    static var fontsFolder: URL {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // HwpxLayoutTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // package root
        return root.appendingPathComponent("Fonts")
    }

    /// The body paragraphs of a document, in order.
    private func bodyParagraphs(of document: Document) -> [Paragraph] {
        var result: [Paragraph] = []
        for section in document.sections {
            for block in section.blocks {
                switch block {
                case .paragraph(let paragraph):
                    result.append(paragraph)
                case .table(let table):
                    for cell in table.cells {
                        result.append(contentsOf: cell.paragraphs)
                    }
                case .picture, .separator:
                    break
                }
            }
        }
        return result
    }

    /// The replay rate of a document.
    ///
    /// - Returns: the number of the paragraphs that are replayed, the
    ///   number of the paragraphs that carry cached segments, and the
    ///   number of the paragraphs of the body.
    private func rate(of document: Document) -> (replayed: Int, withSegments: Int, total: Int) {
        let layout = ParagraphLayout(shaper: CoreTextShaper())
        let paragraphs = bodyParagraphs(of: document)
        var replayed = 0
        var withSegments = 0
        for paragraph in paragraphs {
            if !paragraph.lineSegments.isEmpty { withSegments += 1 }
            let laid = layout.layout(paragraph: paragraph, width: Self.width)
            if laid.mode == .replay { replayed += 1 }
        }
        return (replayed, withSegments, paragraphs.count)
    }

    /// The rate of the synthetic fixtures.
    ///
    /// The measurement uses the bundled fonts of the package, so the number
    /// is the number a reader sees with the fonts of the package and not
    /// with a face of the Mac that happens to have the same name.
    ///
    /// The test prints the rate, so the number can be
    /// read off the run of the tests.
    func testTheReplayRateOfTheFixtures() throws {
        try SystemFontResolver.register(folder: Self.fontsFolder)
        var report = ConversionReport()
        var replayed = 0
        var withSegments = 0
        var total = 0
        for name in ["basic", "renamed-prefix"] {
            let document = try HwpxPackage.read(
                data: try LayoutFixture.package(bodyPart: "\(name).xml"),
                report: &report
            )
            let measured = rate(of: document)
            replayed += measured.replayed
            withSegments += measured.withSegments
            total += measured.total
        }
        // The rate of the fixtures, in the share of the body paragraphs and
        // in the share of the paragraphs that carry cached segments.
        let share = Double(replayed) / Double(total)
        let shareWithSegments = Double(replayed) / Double(withSegments)
        print(String(
            format: "REPLAY RATE fixtures %d/%d body (%.1f%%), %d/%d with segments (%.1f%%)",
            replayed, total, share * 100, replayed, withSegments, shareWithSegments * 100
        ))
        XCTAssertGreaterThan(total, 0, "the fixtures hold paragraphs")
        // Every paragraph that carries cached segments is replayed: the
        // paragraph without segments has nothing to replay.
        XCTAssertEqual(replayed, withSegments, "every paragraph with cached segments is replayed")
    }

    /// The reference sample must reach the target replay rate.
    ///
    /// The sample is not on this Mac, so the test skips while the
    /// environment variable is unset.
    func testTheReferenceSampleReachesTheReplayRate() throws {
        guard let path = ProcessInfo.processInfo.environment["HWPX_SAMPLE"] else {
            throw XCTSkip("the reference sample is not available")
        }
        try SystemFontResolver.register(folder: Self.fontsFolder)
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try Data(contentsOf: URL(fileURLWithPath: path)),
            report: &report
        )
        let measured = rate(of: document)
        XCTAssertGreaterThan(measured.total, 0, "the sample holds body paragraphs")
        let share = Double(measured.replayed) / Double(measured.total)
        print("REPLAY RATE sample \(measured.replayed)/\(measured.total)")
        XCTAssertGreaterThanOrEqual(
            share,
            Self.sampleTarget,
            "the sample must reach 90 percent of the body paragraphs"
        )
    }
}
