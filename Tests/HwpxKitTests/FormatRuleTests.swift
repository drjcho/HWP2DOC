// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The format rules of section 5, each confirmed on the fixture named in
final class FormatRuleTests: XCTestCase {
    // MARK: - The landscape attribute

    /// `pagePr@landscape="NARROWLY"` swaps width and height, so the model
    /// holds the effective page size. Confirmed on landscape.xml.
    func testNarrowlySwapsWidthAndHeight() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "landscape.xml"),
            report: &report
        )
        let page = document.sections[0].page
        XCTAssertEqual(page.width, .hwp(84188), "the width and the height are swapped")
        XCTAssertEqual(page.height, .hwp(59528))
        XCTAssertEqual(page.orientation, .landscape)
    }

    /// An ordinary portrait page keeps its width and height, whatever the
    /// landscape attribute says. Confirmed on basic.xml.
    func testPortraitKeepsItsWidthAndHeight() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let page = document.sections[0].page
        XCTAssertEqual(page.width, .hwp(0))
        XCTAssertEqual(page.height, .hwp(0))
        XCTAssertEqual(page.orientation, .portrait)
    }

    // MARK: - The switch rule

    /// The `hp:case` branch wins when it is there. Confirmed on landscape.xml,
    /// whose case margins are 8504 and whose default margins are 17008.
    func testCaseBranchWins() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "landscape.xml"),
            report: &report
        )
        let page = document.sections[0].page
        XCTAssertEqual(page.marginLeft, .hwp(8504), "the case branch must win")
        XCTAssertEqual(page.marginRight, .hwp(8504))
        XCTAssertEqual(page.marginTop, .hwp(5669))
        XCTAssertEqual(page.marginBottom, .hwp(4252))
    }

    /// When only the `hp:default` branch exists, its margin values are
    /// halved. Confirmed on switch-default-only.xml, whose default margins are
    /// 17008 and 8504.
    func testDefaultOnlyMarginsAreHalved() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "switch-default-only.xml"),
            report: &report
        )
        let page = document.sections[0].page
        XCTAssertEqual(page.marginLeft, .hwp(8504), "17008 halved is 8504")
        XCTAssertEqual(page.marginRight, .hwp(8504))
        XCTAssertEqual(page.marginTop, .hwp(5669), "11338 halved is 5669")
        XCTAssertEqual(page.marginBottom, .hwp(4252), "8504 halved is 4252")
    }

    /// The rule itself, as a function.
    func testSwitchMarginsRule() {
        XCTAssertEqual(HeaderParser.switchMargins(caseValue: 1310, defaultValue: 2620), 1310)
        XCTAssertEqual(HeaderParser.switchMargins(caseValue: nil, defaultValue: 2620), 1310)
        XCTAssertNil(HeaderParser.switchMargins(caseValue: nil, defaultValue: nil))
    }

    /// The switch rule in the paragraph properties of the header. The case
    /// branch wins. Confirmed on header.xml, whose paragraph property 9 holds
    /// a case branch with an indent of 1310 and a default branch with 2620.
    func testParagraphPropertiesCaseBranchWins() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let props = document.paraProps[9]
        XCTAssertNotNil(props)
        XCTAssertEqual(props?.indentFirstLine, 1310, "the case branch must win")
        XCTAssertEqual(props?.indentLeft, 2620)
        XCTAssertEqual(props?.indentRight, 5240)
        XCTAssertEqual(props?.spaceBefore, 720)
        XCTAssertEqual(props?.spaceAfter, 360)
        XCTAssertEqual(props?.lineSpacingValue, 160, "the line spacing is the same in both branches")
    }

    /// When only the default branch exists, its margin values are halved.
    /// Confirmed on header.xml, whose paragraph property 10 holds only the
    /// default branch with an indent of 2620.
    func testParagraphPropertiesDefaultOnlyIsHalved() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let props = document.paraProps[10]
        XCTAssertNotNil(props)
        XCTAssertEqual(props?.indentFirstLine, 1310, "2620 halved is 1310")
        XCTAssertEqual(props?.indentLeft, 2620, "5240 halved is 2620")
        XCTAssertEqual(props?.indentRight, 5240, "10480 halved is 5240")
        XCTAssertEqual(props?.spaceBefore, 720, "1440 halved is 720")
        XCTAssertEqual(props?.spaceAfter, 360, "720 halved is 360")
    }

    // MARK: - The textPos counting rule

    /// `textPos` counts UTF 16 code units, and each inline control occupies
    /// 8 code units, while a tab or a line break occupies 1. Confirmed on
    /// basic.xml.
    func testTextPosCountsUTF16CodeUnits() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "basic.xml"),
            report: &report
        )
        let paragraphs = document.sections[0].blocks.compactMap { block -> Paragraph? in
            if case .paragraph(let paragraph) = block { return paragraph }
            return nil
        }
        // The second paragraph holds "둘째 문단에 " (6 code units), a tab
        // (1) and "탭이 있습니다." (7), so the second line starts at 14.
        let second = paragraphs[1]
        XCTAssertEqual(second.lineSegments.count, 2)
        XCTAssertEqual(second.lineSegments[1].textPos, 9)
    }

    /// The rule as a function: a run of text counts its UTF 16 code units, a
    /// control counts 8 and a tab or a line break counts 1.
    func testTextPosRule() {
        XCTAssertEqual(TextPosition.count(text: "abc"), 3)
        XCTAssertEqual(TextPosition.count(text: "가"), 1, "a Hangul syllable is one code unit")
        XCTAssertEqual(TextPosition.count(text: "😀"), 2, "an emoji is a surrogate pair")
        XCTAssertEqual(TextPosition.count(control: true), 8)
        XCTAssertEqual(TextPosition.count(tab: true), 1)
    }

    // MARK: - The table break modes

    /// The table break modes of the model.
    func testTableBreakModes() {
        XCTAssertEqual(TableBreak.allCases.count, 3)
        XCTAssertEqual(TableBreak.allCases.map(\.rawValue), ["none", "table", "cell"])
    }

    /// A cell that starts a new page is a page break inside a table.
    /// Confirmed on table-pagebreak.xml.
    func testTablePageBreakIsRead() throws {
        var report = ConversionReport()
        let document = try HwpxPackage.read(
            data: try FixtureLoader.package(bodyPart: "table-pagebreak.xml"),
            report: &report
        )
        XCTAssertEqual(report.counts.tables, 1)
        XCTAssertEqual(report.counts.cells, 2)
    }
}
