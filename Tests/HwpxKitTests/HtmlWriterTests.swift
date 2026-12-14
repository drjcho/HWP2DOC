// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The HTML writer. Section 8.
final class HtmlWriterTests: XCTestCase {
    /// The names of the fixture parts the reader accepts, in a stable order.
    ///
    /// `deep-nesting.xml` is not in the list: it is the hostile input case
    /// the reader rejects on purpose, so there is no document to write.
    static let fixtureNames = [
        "basic.xml", "bullet.xml", "caption.xml",
        "empty-runs.xml", "footer0.xml", "header-part.xml", "header.xml",
        "header0.xml", "highlight-inside-text.xml", "highlight.xml",
        "hyperlink.xml", "landscape.xml", "line-spacing.xml", "memo.xml",
        "notes-and-header-footer.xml", "page-break.xml",
        "picture-equation.xml", "switch-default-only.xml", "table-merged.xml",
        "table-header.xml", "table-nested.xml", "table-pagebreak.xml",
        "table-wide.xml", "unknown-element.xml",
    ]

    /// Reads a fixture and writes it to HTML.
    func html(for fixture: String) throws -> (String, ConversionReport) {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(
                bodyPart: fixture,
                images: ["image1": FixtureLoader.pngBytes]
            ),
            report: &report
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        return (output.html, report)
    }

    // MARK: - The output is safe to open

    func testTheHtmlHasNoScript() throws {
        for fixture in Self.fixtureNames {
            let (html, _) = try html(for: fixture)
            XCTAssertFalse(
                html.lowercased().contains("<script"),
                "\(fixture) must not carry a script"
            )
            XCTAssertFalse(
                html.contains("javascript:"),
                "\(fixture) must not carry a javascript URL"
            )
        }
    }

    func testTheHtmlHasNoEventAttribute() throws {
        for fixture in Self.fixtureNames {
            let (html, _) = try html(for: fixture)
            let lowered = html.lowercased()
            for attribute in ["onclick", "onload", "onerror", "onmouseover", "onfocus", "onblur"] {
                XCTAssertFalse(
                    lowered.contains(attribute),
                    "\(fixture) must not carry the \(attribute) attribute"
                )
            }
        }
    }

    func testTheHtmlHasNoExternalReference() throws {
        for fixture in Self.fixtureNames {
            let (html, _) = try html(for: fixture)
            XCTAssertFalse(
                html.contains("://"),
                "\(fixture) must not carry an external URL"
            )
            XCTAssertFalse(
                html.contains("src=\"/") || html.contains("href=\"/"),
                "\(fixture) must not point at a file outside the HTML"
            )
            XCTAssertFalse(
                html.contains("<link "),
                "\(fixture) must not carry a stylesheet link"
            )
        }
    }

    func testTheHtmlIsWellFormed() throws {
        for fixture in Self.fixtureNames {
            let (html, _) = try html(for: fixture)
            let checker = WellFormednessChecker()
            let parser = XMLParser(data: Data(html.utf8))
            parser.delegate = checker
            XCTAssertTrue(
                parser.parse(),
                "\(fixture) must produce well formed HTML: \(checker.problem ?? "no problem")"
            )
            XCTAssertNil(checker.problem, "\(fixture) must produce well formed HTML")
        }
    }

    func testTheTextIsEscaped() throws {
        // A fixture whose text carries markup the document must not be able
        // to inject. The text has to come out escaped.
        //
        // The body names the namespaces of section 5, because the reader
        // matches an element on its namespace URI and its local name, never
        // on its prefix.
        let hostile = """
        <hs:sec xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph">
          <hp:p paraPrIDRef="0" styleIDRef="0">
            <hp:run charPrIDRef="0"><hp:t>&lt;script&gt;alert(1)&lt;/script&gt;</hp:t></hp:run>
            <hp:run charPrIDRef="0"><hp:t>&amp;quot;</hp:t></hp:run>
          </hp:p>
        </hs:sec>
        """
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(body: hostile),
            report: &report
        )
        var writer = HtmlWriter()
        let output = writer.write(document, report: &report)
        XCTAssertTrue(output.html.contains("&lt;script&gt;"), "the markup must be escaped")
        XCTAssertFalse(output.html.contains("<script"), "no script may reach the output")
    }

    // MARK: - The counts agree with the reader

    func testTheCountsMatchTheReaderForEveryFixture() throws {
        for fixture in Self.fixtureNames {
            let (html, report) = try html(for: fixture)
            let reader = report.counts
            let writer = try XCTUnwrap(report.writtenCounts, "\(fixture) must record what the writer wrote")
            XCTAssertEqual(reader.paragraphs, writer.paragraphs, "\(fixture) paragraphs")
            XCTAssertEqual(reader.runs, writer.runs, "\(fixture) runs")
            XCTAssertEqual(reader.characters, writer.characters, "\(fixture) characters")
            XCTAssertEqual(reader.tables, writer.tables, "\(fixture) tables")
            XCTAssertEqual(reader.cells, writer.cells, "\(fixture) cells")
            XCTAssertEqual(reader.mergedCells, writer.mergedCells, "\(fixture) merged cells")
            XCTAssertEqual(reader.pictures, writer.pictures, "\(fixture) pictures")
            XCTAssertEqual(reader.memos, writer.memos, "\(fixture) memos")
            XCTAssertEqual(reader.highlights, writer.highlights, "\(fixture) highlights")
            XCTAssertEqual(
                report.entries(of: .loss).count, 0,
                "\(fixture) must not report a loss"
            )
            XCTAssertFalse(html.isEmpty)
        }
    }

    // MARK: - The tables

    func testTheMergedTableCarriesItsSpans() throws {
        let (html, report) = try html(for: "table-merged.xml")
        XCTAssertGreaterThan(report.counts.mergedCells, 0, "the fixture merges cells")
        XCTAssertTrue(
            html.contains("colspan=\"2\""),
            "the horizontal merge must carry a colspan"
        )
        XCTAssertTrue(
            html.contains("rowspan=\"2\""),
            "the vertical merge must carry a rowspan"
        )
    }

    func testTheWideTableHasAllItsColumns() throws {
        let (html, report) = try html(for: "table-wide.xml")
        XCTAssertGreaterThan(report.counts.tables, 0)
        let columnCount = html.components(separatedBy: "<col").count - 1
        XCTAssertGreaterThan(columnCount, 20, "the wide table has more than twenty columns")
    }

    func testTheTableUsesTheFixedLayout() throws {
        let (html, _) = try html(for: "table-merged.xml")
        XCTAssertTrue(html.contains("table-layout: fixed"), "the table must use the fixed layout")
        XCTAssertTrue(html.contains("border-collapse: collapse"), "the table must collapse its borders")
        XCTAssertTrue(html.contains("<colgroup>"), "the table must carry a colgroup")
    }

    // MARK: - The page and the text

    func testThePageSetupIsInTheStyleElement() throws {
        // The landscape fixture is the one that carries a section setup.
        let (html, _) = try html(for: "landscape.xml")
        XCTAssertTrue(html.contains("@page"), "the page setup must be in a page rule")
        XCTAssertTrue(html.contains("<style>"), "the CSS must sit in a style element")
        XCTAssertTrue(html.contains("pt"), "the lengths must be in points")
        XCTAssertTrue(html.contains("size:"), "the page rule must carry the size")
        XCTAssertTrue(html.contains("margin:"), "the page rule must carry the margins")
    }

    func testTheHighlightIsABackgroundColour() throws {
        let (html, _) = try html(for: "highlight.xml")
        XCTAssertTrue(
            html.contains("background-color:"),
            "a highlight must become a background colour"
        )
    }

    func testTheMemoIsAnAsideWithAMark() throws {
        let (html, _) = try html(for: "memo.xml")
        XCTAssertTrue(html.contains("<aside"), "a memo must become an aside")
        XCTAssertTrue(html.contains("<mark"), "the memo text must be in a mark")
    }

    func testThePageHasAMargin() throws {
        // A document without a page setup still needs a page, and the text
        // must not sit against the edge of the paper.
        let (html, _) = try html(for: "basic.xml")
        XCTAssertTrue(html.contains("@page"), "the page setup must be in a page rule")
        XCTAssertTrue(html.contains("margin:"), "the page rule must carry the margins")
        XCTAssertTrue(html.contains("body { margin:"), "the body must carry the margins too")
    }

    func testTheBorderFillIsAppliedToTheTableAndItsCells() throws {
        let (html, _) = try html(for: "table-header.xml")
        XCTAssertTrue(
            html.contains("class=\"hwpx-table b1\""),
            "the table must carry the class of its border fill"
        )
        XCTAssertTrue(
            html.contains("class=\"cell b1\""),
            "a cell must carry the class of its border fill"
        )
    }

    func testTheCaptionGoesAboveAndBelowTheTable() throws {
        let (html, _) = try html(for: "caption.xml")
        XCTAssertTrue(html.contains("caption-top"), "the top caption must be marked")
        XCTAssertTrue(html.contains("caption-bottom"), "the bottom caption must be marked")
    }

    func testTheHeaderRowsGoInTheHead() throws {
        let (html, _) = try html(for: "table-header.xml")
        XCTAssertTrue(html.contains("<thead>"), "the header rows must go in a thead")
        XCTAssertTrue(html.contains("<th "), "a header cell must be a th")
        let head = try XCTUnwrap(
            html.range(of: "<thead>"),
            "the table must have a thead"
        )
        let body = try XCTUnwrap(
            html.range(of: "<tbody>"),
            "the table must have a tbody"
        )
        XCTAssertLessThan(head.lowerBound, body.lowerBound, "the thead must come first")
    }

    func testThePageBreakBecomesBreakBefore() throws {
        // The paragraph properties carry the flag, so the writer is checked
        // against a document that has it.
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        var changed = document
        var props = changed.paraProps[0]!
        props.pageBreakBefore = true
        changed.paraProps[0] = props
        var section = changed.sections[0]
        var paragraph = section.blocks[0]
        guard case .paragraph(var target) = paragraph else {
            return XCTFail("the first block must be a paragraph")
        }
        target.properties = ParagraphProperties(
            paraProps: props,
            styleName: target.properties.styleName,
            styleID: target.properties.styleID
        )
        paragraph = .paragraph(target)
        section.blocks[0] = paragraph
        changed.sections[0] = section

        var writer = HtmlWriter()
        let output = writer.write(changed, report: &report)
        XCTAssertTrue(
            output.html.contains("break-before: page"),
            "a forced page break must break before"
        )
    }
}

/// Reports the first problem an XML parser finds. Section 8.
final class WellFormednessChecker: NSObject, XMLParserDelegate {
    /// The problem the parser found, when it found one.
    private(set) var problem: String?

    func parser(
        _ parser: XMLParser,
        parseErrorOccurred parseError: Error
    ) {
        if problem == nil {
            problem = parseError.localizedDescription
        }
    }
}
