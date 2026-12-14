// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import HwpxLayout

/// The geometry assertions of the engine. Section 9.
///
/// The engine says that no text is drawn outside the box it belongs to: the
/// box of its cell in a table, and the content box of its page. The failure
/// names the paragraph and the box, so the crash of a debug build says what
/// did not fit and where it had to fit.
final class GeometryCheckTests: XCTestCase {
    /// A line of text that takes a width.
    private func line(width: Double, at x: Double = 0) -> LaidOutLine {
        var properties = CharProps(id: 0)
        properties.height = 1000
        let run = StyledRun(text: "글자", script: .hangul, properties: properties)
        return LaidOutLine(
            runs: [PositionedRun(run: run, origin: LayoutPoint(x: x, y: 0), width: width)],
            origin: LayoutPoint(x: x, y: 0),
            width: width,
            height: 20,
            baseline: 15,
            lineIndex: 0
        )
    }

    /// A line that fits in its box gives no failure.
    func testALineThatFitsGivesNoFailure() {
        let box = LayoutRect(x: 0, y: 0, width: 100, height: 20)
        XCTAssertNil(
            GeometryCheck.failure(of: line(width: 90), in: box, name: "the paragraph"),
            "a line that fits was reported as a failure"
        )
    }

    /// A line that reaches past its box gives a failure.
    func testALineThatReachesPastItsBoxGivesAFailure() {
        let box = LayoutRect(x: 0, y: 0, width: 100, height: 20)
        let failure = GeometryCheck.failure(of: line(width: 130), in: box, name: "the paragraph")
        XCTAssertNotNil(failure, "a line that does not fit was not reported")
        XCTAssertEqual(failure?.name, "the paragraph")
        XCTAssertEqual(failure?.box, box)
    }

    /// The failure names the paragraph and the box.
    func testTheFailureNamesTheParagraphAndTheBox() {
        let box = LayoutRect(x: 20, y: 30, width: 100, height: 20)
        let failure = GeometryCheck.failure(of: line(width: 130), in: box, name: "the paragraph \"가나다\"")
        let message = failure?.message ?? ""
        XCTAssertTrue(
            message.contains("가나다"),
            "the message does not name the paragraph: \(message)"
        )
        XCTAssertTrue(
            message.contains("20.0") && message.contains("100.0"),
            "the message does not name the box: \(message)"
        )
    }

    /// A line that reaches past the content box of its page gives a failure.
    func testALineThatReachesPastTheContentBoxGivesAFailure() {
        let geometry = PageGeometry(
            width: 300,
            height: 400,
            marginLeft: 20,
            marginRight: 20,
            marginTop: 20,
            marginBottom: 20
        )
        // The content box is 260 points wide, from 20 to 280.
        XCTAssertNil(
            GeometryCheck.failure(of: line(width: 250, at: 20), on: geometry, name: "the paragraph"),
            "a line that fits in the content box was reported as a failure"
        )
        XCTAssertNotNil(
            GeometryCheck.failure(of: line(width: 300, at: 20), on: geometry, name: "the paragraph"),
            "a line that reaches past the content box was not reported"
        )
    }

    /// A line that reaches past the box of its cell gives a failure.
    ///
    /// The box of a cell is the cell itself, so the text of a cell may not
    /// reach past the right edge of the cell.
    func testALineThatReachesPastItsCellGivesAFailure() {
        let cell = LayoutRect(x: 20, y: 0, width: 100, height: 40)
        XCTAssertNil(
            GeometryCheck.failure(of: line(width: 90, at: 20), in: cell, name: "a cell of a table"),
            "a line that fits in its cell was reported as a failure"
        )
        let failure = GeometryCheck.failure(
            of: line(width: 130, at: 20),
            in: cell,
            name: "a cell of a table"
        )
        XCTAssertNotNil(failure, "a line that reaches past its cell was not reported")
        XCTAssertTrue(
            failure?.message.contains("cell") ?? false,
            "the message does not name the cell: \(failure?.message ?? "")"
        )
    }

    /// The engine draws a document without a failure.
    ///
    /// The writing of a document runs the assertions of the engine, so a
    /// document that is written without a crash is a document whose text
    /// stayed in its boxes.
    func testTheEngineDrawsADocumentWithoutAFailure() throws {
        let document = LayoutFixture.document(paragraphs: [
            LayoutFixture.paragraph("가나다라마바사아자차카타파하"),
            LayoutFixture.paragraph("둘째 문단"),
        ])
        var renderer = PdfRenderer(document: document)
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("hwpx2doc-geometry.pdf")
        try? FileManager.default.removeItem(at: url)
        renderer.write(to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "the file was not written")
    }
}
