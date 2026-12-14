// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import HwpxKit

/// The font map and the font resolver. Section 10.
///
/// The tests here are pure: they run the resolver with a table and a list of
/// faces that the test itself makes up, so the rules of section 10 are
/// proved without asking the Mac anything.
final class FontMapTests: XCTestCase {
    /// The 22 font names of the reference sample.
    ///
    /// The sample is not on this Mac, so these are the names of section 5 of
    /// the specification and not a measurement of the sample.
    static let sampleNames = [
        "함초롬바탕", "한컴바탕", "바탕", "바탕체", "명조",
        "한양신명조", "신명 신명조", "신명 신문명조", "휴먼명조", "-윤명조150",
        "한양견명조",
        "함초롬돋움", "한컴 고딕", "굴림", "돋움", "돋움체",
        "맑은 고딕", "한양중고딕", "-윤고딕120", "-윤고딕120-90%",
        "한양견고딕",
        "HCI Poppy",
    ]

    /// The table of the repository, read from the bundled resource.
    func testTheBundledTableHoldsTheTwentyTwoNames() throws {
        let map = try FontMapReader.bundled()
        XCTAssertEqual(map.version, 1)
        for name in Self.sampleNames {
            XCTAssertNotNil(
                map.entry(for: name),
                "the table has no row for \(name)"
            )
        }
        XCTAssertEqual(map.matchedNames.count, 22)
    }

    /// Every name of the sample resolves through the table.
    func testEveryNameOfTheSampleResolvesThroughTheTable() throws {
        let map = try FontMapReader.bundled()
        // A Mac with the bundled fonts and nothing else.
        let installed = [
            InstalledFont(name: "NanumGothic", weight: .regular),
            InstalledFont(name: "NanumGothic", weight: .bold),
            InstalledFont(name: "NanumMyeongjo", weight: .regular),
            InstalledFont(name: "NanumMyeongjo", weight: .bold),
        ]
        var resolver = FontResolver(map: map, installed: installed)
        for name in Self.sampleNames {
            let entry = try XCTUnwrap(map.entry(for: name))
            let weight = entry.weight
            let result = resolver.resolve(name: name, weight: weight)
            guard case .success(let resolution) = result else {
                XCTFail("\(name) did not resolve")
                continue
            }
            XCTAssertTrue(
                installed.contains(InstalledFont(name: resolution.resolvedName, weight: resolution.resolvedWeight)),
                "\(name) resolved to \(resolution.resolvedName), which is not installed"
            )
        }
    }

    /// Rule 1: the exact font of the document, when it is installed.
    func testTheExactFontIsUsedWhenItIsInstalled() throws {
        let map = try FontMapReader.bundled()
        var resolver = FontResolver(
            map: map,
            installed: [InstalledFont(name: "돋움", weight: .regular)]
        )
        let result = resolver.resolve(name: "돋움", weight: .regular)
        guard case .success(let resolution) = result else {
            return XCTFail("돋움 did not resolve")
        }
        XCTAssertEqual(resolution.resolvedName, "돋움")
        XCTAssertTrue(resolution.isExact)
        XCTAssertEqual(resolution.rule, .exact)
        XCTAssertTrue(resolver.substitutions.isEmpty)
    }

    /// Rule 2: the family of the map entry, and the first face of it that is
    /// installed.
    func testTheFamilyOfTheMapEntryIsUsedWhenTheFontIsNotInstalled() throws {
        let map = try FontMapReader.bundled()
        var resolver = FontResolver(
            map: map,
            installed: [
                InstalledFont(name: "NanumGothic", weight: .regular),
                InstalledFont(name: "NanumGothic", weight: .bold),
            ]
        )
        let result = resolver.resolve(name: "돋움", weight: .regular)
        guard case .success(let resolution) = result else {
            return XCTFail("돋움 did not resolve")
        }
        XCTAssertEqual(resolution.resolvedName, "NanumGothic")
        XCTAssertFalse(resolution.isExact)
        XCTAssertEqual(resolution.rule, .family)
        XCTAssertEqual(resolver.substitutions.count, 1)
        XCTAssertEqual(resolver.substitutions.first?.requestedName, "돋움")
    }

    /// Rule 2: the first face of the family that is installed wins, so the
    /// order of the family list is the order of the choice.
    func testTheFirstInstalledFaceOfTheFamilyWins() throws {
        let map = FontMap(
            families: ["serif": ["First", "Second"]],
            map: [FontMap.Entry(match: ["옛날"], family: "serif", weight: .regular)],
            fallback: [:]
        )
        var resolver = FontResolver(
            map: map,
            installed: [
                InstalledFont(name: "Second", weight: .regular),
                InstalledFont(name: "First", weight: .regular),
            ]
        )
        let result = resolver.resolve(name: "옛날", weight: .regular)
        guard case .success(let resolution) = result else {
            return XCTFail("옛날 did not resolve")
        }
        XCTAssertEqual(resolution.resolvedName, "First")
    }

    /// Rule 2: a family with no bold face uses the regular face, and the
    /// report says so.
    func testAFamilyWithNoBoldFaceUsesTheRegularFaceAndSaysSo() throws {
        let map = FontMap(
            families: ["serif": ["Only Regular"]],
            map: [FontMap.Entry(match: ["옛날"], family: "serif", weight: .bold)],
            fallback: [:]
        )
        var resolver = FontResolver(
            map: map,
            installed: [InstalledFont(name: "Only Regular", weight: .regular)]
        )
        let result = resolver.resolve(name: "옛날", weight: .bold)
        guard case .success(let resolution) = result else {
            return XCTFail("옛날 did not resolve")
        }
        XCTAssertEqual(resolution.resolvedName, "Only Regular")
        XCTAssertEqual(resolution.resolvedWeight, .regular)
        XCTAssertEqual(resolution.requestedWeight, .bold)
    }

    /// Rule 3: the familyType of the font, through the fallback table.
    func testTheFamilyTypeIsUsedWhenTheNameIsNotInTheTable() throws {
        let map = try FontMapReader.bundled()
        var resolver = FontResolver(
            map: map,
            installed: [InstalledFont(name: "NanumGothic", weight: .regular)]
        )
        let result = resolver.resolve(name: "알 수 없는 글꼴", weight: .regular, familyType: "FCAT_GOTHIC")
        guard case .success(let resolution) = result else {
            return XCTFail("the unknown name did not resolve")
        }
        XCTAssertEqual(resolution.resolvedName, "NanumGothic")
        XCTAssertEqual(resolution.rule, .familyType)
    }

    /// A name that is in no row and no family cannot be placed.
    func testANameThatNoFamilyHasIsAFailure() throws {
        let map = try FontMapReader.bundled()
        var resolver = FontResolver(
            map: map,
            installed: [InstalledFont(name: "NanumGothic", weight: .regular)]
        )
        let result = resolver.resolve(name: "알 수 없는 글꼴", weight: .regular)
        guard case .failure(let failure) = result else {
            return XCTFail("the unknown name resolved")
        }
        XCTAssertEqual(failure.reason, .unknownName)
    }

    /// A name in the table whose family has no installed face is a failure of
    /// its own kind.
    func testANameWhoseFamilyHasNoFaceIsAFailure() throws {
        let map = try FontMapReader.bundled()
        var resolver = FontResolver(map: map, installed: [])
        let result = resolver.resolve(name: "돋움", weight: .regular)
        guard case .failure(let failure) = result else {
            return XCTFail("돋움 resolved with no font installed")
        }
        XCTAssertEqual(failure.reason, .noInstalledFace)
    }

    /// Every substitution is reported once per distinct font name, however
    /// often the document uses the name.
    func testEverySubstitutionIsReportedOncePerName() throws {
        let map = try FontMapReader.bundled()
        var resolver = FontResolver(
            map: map,
            installed: [InstalledFont(name: "NanumGothic", weight: .regular)]
        )
        for _ in 0..<5 {
            _ = resolver.resolve(name: "돋움", weight: .regular)
        }
        _ = resolver.resolve(name: "굴림", weight: .regular)
        XCTAssertEqual(resolver.substitutions.count, 2)
        XCTAssertEqual(Set(resolver.substitutions.map { $0.requestedName }), ["돋움", "굴림"])
    }

    /// The table is read as data: a new name needs no change of code.
    func testANewNameIsAddedByEditingTheTable() throws {
        let json = """
        {
          "version": 1,
          "families": { "sans": ["A Face"] },
          "map": [ { "match": ["새 글꼴"], "family": "sans", "weight": "regular" } ],
          "fallback": { "default": "sans" }
        }
        """.data(using: .utf8)!
        let map = try FontMapReader.read(data: json)
        var resolver = FontResolver(
            map: map,
            installed: [InstalledFont(name: "A Face", weight: .regular)]
        )
        let result = resolver.resolve(name: "새 글꼴", weight: .regular)
        guard case .success(let resolution) = result else {
            return XCTFail("새 글꼴 did not resolve")
        }
        XCTAssertEqual(resolution.resolvedName, "A Face")
    }

    /// A row that names a family the table does not have is refused.
    func testARowWithAnUnknownFamilyIsRefused() {
        let json = """
        {
          "version": 1,
          "families": { "sans": ["A Face"] },
          "map": [ { "match": ["새 글꼴"], "family": "serif", "weight": "regular" } ],
          "fallback": { "default": "sans" }
        }
        """.data(using: .utf8)!
        XCTAssertThrowsError(try FontMapReader.read(data: json)) { error in
            XCTAssertEqual(error as? FontMapReader.ReadError, .unknownFamily("serif"))
        }
    }

    /// The fallback table gives the family of a familyType, and the default
    /// family for the types it does not know.
    func testTheFallbackTableGivesTheFamilyOfAType() throws {
        let map = try FontMapReader.bundled()
        XCTAssertEqual(map.family(forFamilyType: "FCAT_GOTHIC"), "sans")
        XCTAssertEqual(map.family(forFamilyType: "FCAT_MYUNGJO"), "serif")
        XCTAssertEqual(map.family(forFamilyType: "FCAT_UNKNOWN"), "serif")
        XCTAssertEqual(map.family(forFamilyType: nil), "serif")
    }
}
