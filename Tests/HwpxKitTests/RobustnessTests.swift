// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The hostile input cases of section 6.1. Each one must give a typed error
/// or a report entry, quickly, without a crash and without a hang.
final class RobustnessTests: XCTestCase {
    /// The longest a case may take. The limit is five seconds; the cases
    /// here are far quicker, so the limit is a guard against a hang.
    private let timeLimit: TimeInterval = 5

    private func assertFinishesQuickly(
        _ label: String,
        _ body: () throws -> Void
    ) throws {
        let start = Date()
        try body()
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertLessThan(elapsed, timeLimit, "\(label) took \(elapsed) seconds")
    }

    // MARK: - Damaged packages

    func testTruncatedFileIsTyped() throws {
        try assertFinishesQuickly("a truncated file") {
            let archive = (try? FixtureLoader.package(bodyPart: "basic.xml")) ?? Data()
            XCTAssertThrowsError(try HwpxPackage.read(data: archive.prefix(archive.count / 2))) { error in
                XCTAssertTrue(error is ZipError || error is HwpxError, "got \(error)")
            }
        }
    }

    func testNotAPackageIsTyped() throws {
        try assertFinishesQuickly("a file that is not a package") {
            XCTAssertThrowsError(try HwpxPackage.read(data: Data("hello".utf8))) { error in
                guard case ZipError.notAZipArchive = error else {
                    return XCTFail("expected notAZipArchive, got \(error)")
                }
            }
        }
    }

    func testMissingHeaderIsTyped() throws {
        try assertFinishesQuickly("a package with no header") {
            let writer = ZipWriter()
            try writer.addEntry(name: "Contents/section0.xml", data: Data("<hp:p/>".utf8))
            let archive = writer.build()
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                guard case HwpxError.missingHeader = error else {
                    return XCTFail("expected missingHeader, got \(error)")
                }
            }
        }
    }

    func testMalformedSectionIsTyped() throws {
        try assertFinishesQuickly("a section part that is not XML") {
            let writer = ZipWriter()
            try writer.addEntry(name: "Contents/header.xml", data: Data("<hh:head/>".utf8))
            try writer.addEntry(name: "Contents/section0.xml", data: Data("this is not xml".utf8))
            let archive = writer.build()
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                XCTAssertTrue(error is HwpxError || error is ZipError, "got \(error)")
            }
        }
    }

    func testWrongCRCIsTyped() throws {
        try assertFinishesQuickly("a package with a wrong checksum") {
            var archive = try FixtureLoader.package(bodyPart: "basic.xml")
            // The CRC of the first entry sits at offset 14 of the local
            // header.
            archive[14] = archive[14] ^ 0xFF
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                guard case ZipError.checksumMismatch = error else {
                    return XCTFail("expected checksumMismatch, got \(error)")
                }
            }
        }
    }

    func testPathTraversalNameIsRejected() throws {
        try assertFinishesQuickly("a package with a traversal name") {
            let writer = ZipWriter()
            try writer.addEntry(name: "Contents/header.xml", data: Data("<hh:head/>".utf8))
            try writer.addEntry(name: "../escape.xml", data: Data("x".utf8))
            let archive = writer.build()
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                guard case ZipError.unsafeEntryName = error else {
                    return XCTFail("expected unsafeEntryName, got \(error)")
                }
            }
        }
    }

    func testHugeDeclaredSizesAreRejected() throws {
        try assertFinishesQuickly("a package that declares a huge entry") {
            var archive = try FixtureLoader.package(bodyPart: "basic.xml")
            var report = ConversionReport()
            let endOffset = archive.count - 22
            let centralStart = Int(archive[endOffset + 16]) | (Int(archive[endOffset + 17]) << 8)
                | (Int(archive[endOffset + 18]) << 16) | (Int(archive[endOffset + 19]) << 24)
            // The uncompressed size of the first entry, set to 16 exabytes.
            archive[centralStart + 24] = 0xFF
            archive[centralStart + 25] = 0xFF
            archive[centralStart + 26] = 0xFF
            archive[centralStart + 27] = 0x7F
            XCTAssertThrowsError(
                try HwpxPackage.read(
                    data: archive,
                    limits: ZipLimits(maximumEntrySize: 1024, maximumTotalSize: 1024, maximumEntryCount: 10),
                    report: &report
                )
            ) { error in
                guard case ZipError.entryTooLarge = error else {
                    return XCTFail("expected entryTooLarge, got \(error)")
                }
            }
        }
    }

    func testDeeplyNestedXMLIsTyped() throws {
        try assertFinishesQuickly("a body part that nests too deeply") {
            let archive = try FixtureLoader.package(bodyPart: "deep-nesting.xml")
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                guard case HwpxError.nestingTooDeep(let limit) = error else {
                    return XCTFail("expected nestingTooDeep, got \(error)")
                }
                XCTAssertEqual(limit, 256)
            }
        }
    }

    func testMissingImageIsAReportEntry() throws {
        try assertFinishesQuickly("a package whose image is missing") {
            // The body names an image that the package does not hold.
            let archive = try FixtureLoader.package(bodyPart: "picture-equation.xml")
            var report = ConversionReport()
            let document = try HwpxPackage.read(data: archive, report: &report)
            XCTAssertEqual(report.counts.pictures, 1, "the picture is still counted")
            XCTAssertTrue(document.binaries.isEmpty, "the package holds no image")
            let entry = report.entries.first { $0.code == "image.missing" }
            XCTAssertNotNil(entry, "the report names the missing image")
            XCTAssertEqual(entry?.part, "image1")
            XCTAssertEqual(entry?.severity, .loss)
        }
    }

    func testUnknownElementIsAReportEntryNotAFailure() throws {
        try assertFinishesQuickly("a package with an unknown element") {
            var report = ConversionReport()
            _ = try HwpxPackage.read(
                data: try FixtureLoader.package(bodyPart: "unknown-element.xml"),
                report: &report
            )
            XCTAssertEqual(report.entries(of: .warning).count, 1)
            XCTAssertEqual(report.entries(of: .loss).count, 0)
        }
    }

    func testEmptyPackageIsTyped() throws {
        try assertFinishesQuickly("an empty file") {
            XCTAssertThrowsError(try HwpxPackage.read(data: Data())) { error in
                guard case ZipError.notAZipArchive = error else {
                    return XCTFail("expected notAZipArchive, got \(error)")
                }
            }
        }
    }

    func testPackageWithOnlyAMimetypeIsTyped() throws {
        try assertFinishesQuickly("a package with only a mimetype") {
            let writer = ZipWriter()
            try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
            let archive = writer.build()
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                guard case HwpxError.missingHeader = error else {
                    return XCTFail("expected missingHeader, got \(error)")
                }
            }
        }
    }

    func testPasswordProtectedPackageIsTyped() throws {
        try assertFinishesQuickly("an encrypted package") {
            // The encrypted flag in the local header tells the reader the
            // archive uses the legacy ZIP encryption. That flag sits in the
            // archive structure, not in the package protection of section
            // 6.2, so it has its own typed error, separate from
            // passwordRequired: a password does not open it.
            var archive = try FixtureLoader.package(bodyPart: "basic.xml")
            archive[6] |= 0x01
            XCTAssertThrowsError(try HwpxPackage.read(data: archive)) { error in
                guard case HwpxError.legacyZipEncryption = error else {
                    return XCTFail("expected legacyZipEncryption, got \(error)")
                }
            }
        }
    }
}
