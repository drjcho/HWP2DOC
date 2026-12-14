// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The rules of the name of the output file. Section 11.
final class OutputNamingTests: XCTestCase {
    private func source(_ name: String) -> URL {
        URL(fileURLWithPath: "/tmp/docs/\(name)")
    }

    func testTheOutputKeepsTheBaseNameAndTakesTheNewExtension() {
        let name = OutputNaming.fileName(for: source("report.hwpx"), format: .docx, exists: { _ in false })
        XCTAssertEqual(name, "report.docx")
    }

    func testAnExistingNameIsNeverOverwritten() {
        let name = OutputNaming.fileName(for: source("report.hwpx"), format: .docx) { url in
            url.lastPathComponent == "report.docx"
        }
        XCTAssertEqual(name, "report 2.docx")
    }

    func testTheNumberGoesUpAsFinderDoesIt() {
        var taken: Set<String> = ["report.docx", "report 2.docx", "report 3.docx"]
        let name = OutputNaming.fileName(for: source("report.hwpx"), format: .docx) { url in
            taken.contains(url.lastPathComponent)
        }
        XCTAssertEqual(name, "report 4.docx")
    }

    func testAGapInTheNumbersIsFilled() {
        var taken: Set<String> = ["report.docx", "report 3.docx"]
        let name = OutputNaming.fileName(for: source("report.hwpx"), format: .docx) { url in
            taken.contains(url.lastPathComponent)
        }
        XCTAssertEqual(name, "report 2.docx")
    }

    func testTheExtensionOfTheSourceIsNotInTheBaseName() {
        let name = OutputNaming.fileName(for: source("a.b.hwpx"), format: .docx, exists: { _ in false })
        XCTAssertEqual(name, "a.b.docx")
    }

    func testTheOutputURLIsInTheFolderItWasGiven() {
        let url = OutputNaming.outputURL(
            for: source("report.hwpx"),
            format: .docx,
            in: URL(fileURLWithPath: "/tmp/out"),
            exists: { _ in false }
        )
        XCTAssertEqual(url.path, "/tmp/out/report.docx")
    }

    func testTheDestinationIsTheFolderOfTheSource() {
        let folder = OutputDestination.nextToSource.folder(
            for: source("report.hwpx"),
            downloads: URL(fileURLWithPath: "/Users/x/Downloads")
        )
        XCTAssertEqual(folder.path, "/tmp/docs")
    }

    func testTheDestinationIsTheDownloadsFolderWhenTheSourceFolderCannotBeWrittenTo() {
        let folder = OutputDestination.downloads.folder(
            for: source("report.hwpx"),
            downloads: URL(fileURLWithPath: "/Users/x/Downloads")
        )
        XCTAssertEqual(folder.path, "/Users/x/Downloads")
    }
}

/// The write test of a folder.
final class FolderWritableTests: XCTestCase {
    func testAFolderThatTakesAFileIsWritable() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-write-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertTrue(FolderWritable.isWritable(folder))
    }

    func testAFolderThatDoesNotExistIsNotWritable() {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-missing-\(UUID().uuidString)")
        XCTAssertFalse(FolderWritable.isWritable(folder))
    }

    func testTheWriteTestLeavesNothingBehind() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-write-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = FolderWritable.isWritable(folder)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(left, [])
    }
}
