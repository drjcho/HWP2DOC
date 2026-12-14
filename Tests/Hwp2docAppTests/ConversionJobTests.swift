// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import Hwp2docApp

/// The conversion of one file. Section 11.
final class ConversionJobTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-convert-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A package built from the parts of the fixtures of the repository.
    ///
    /// The layout is the one of the reader: the mimetype entry first and
    /// uncompressed, the header and the body under `Contents/`.
    private func makePackage(named name: String) throws -> URL {
        let parts = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Tests/Fixtures/parts")
        guard FileManager.default.fileExists(atPath: parts.path) else {
            throw XCTSkip("the fixtures of the repository are not next to the test")
        }
        let writer = ZipWriter()
        try writer.addEntry(
            name: "mimetype",
            data: Data("application/hwp+zip".utf8),
            compress: false
        )
        try writer.addEntry(name: "Contents/header.xml", data: Data(contentsOf: parts.appendingPathComponent("header.xml")))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(contentsOf: parts.appendingPathComponent("basic.xml")))
        let target = folder.appendingPathComponent(name)
        try writer.build().write(to: target)
        return target
    }

    func testAFileIsConvertedNextToTheSource() throws {
        let source = try makePackage(named: "report.hwpx")
        let job = ConversionJob()
        let outcome = try job.convert(source: source, options: .init(format: .docx))
        XCTAssertEqual(outcome.outputURL.deletingLastPathComponent().path, source.deletingLastPathComponent().path)
        XCTAssertEqual(outcome.outputURL.lastPathComponent, "report.docx")
        XCTAssertTrue(FileManager.default.fileExists(atPath: outcome.outputURL.path))
    }

    /// A Word document becomes an HWPX file next to it, whatever format
    /// the options name, and an existing HWPX file is left alone.
    func testAWordDocumentBecomesAnHwpxFileNextToIt() throws {
        let zip = ZipWriter()
        let word = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        try zip.addEntry(name: "_rels/.rels", data: Data("""
        <?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """.utf8))
        try zip.addEntry(name: "word/document.xml", data: Data("""
        <?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="\(word)"><w:body><w:p><w:r><w:t>안녕하세요</w:t></w:r></w:p></w:body></w:document>
        """.utf8))
        let source = folder.appendingPathComponent("memo.docx")
        try zip.build().write(to: source)
        let existing = folder.appendingPathComponent("memo.hwpx")
        try Data("old".utf8).write(to: existing)
        let outcome = try ConversionJob().convert(source: source, options: .init(format: .docx))
        XCTAssertEqual(outcome.outputURL.lastPathComponent, "memo 2.hwpx")
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "old")
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: Data(contentsOf: outcome.outputURL), report: &report)
        let text = document.sections.flatMap(\.blocks).compactMap { block -> String? in
            if case .paragraph(let paragraph) = block { return paragraph.plainText }
            return nil
        }
        XCTAssertEqual(text, ["안녕하세요"])
    }

    func testTheOutputIsNeverOverwritten() throws {
        let source = try makePackage(named: "report.hwpx")
        let existing = source.deletingLastPathComponent().appendingPathComponent("report.docx")
        try Data("old".utf8).write(to: existing)
        let job = ConversionJob()
        let outcome = try job.convert(source: source, options: .init(format: .docx))
        XCTAssertEqual(outcome.outputURL.lastPathComponent, "report 2.docx")
        XCTAssertEqual(try String(contentsOf: existing, encoding: .utf8), "old")
    }

    func testTheSummaryHasTheShapeTheSpecificationNames() throws {
        let source = try makePackage(named: "report.hwpx")
        let job = ConversionJob()
        let outcome = try job.convert(source: source, options: .init(format: .docx))
        let line = ReportSummary.line(for: outcome)
        XCTAssertTrue(line.hasPrefix("Converted. "), line)
        XCTAssertTrue(line.hasSuffix(" losses."), line)
        XCTAssertTrue(line.contains("font substitutions"), line)
    }

    func testACorruptFileFailsWithAPlainMessage() throws {
        let source = folder.appendingPathComponent("broken.hwpx")
        try Data("this is not a zip".utf8).write(to: source)
        let job = ConversionJob()
        XCTAssertThrowsError(try job.convert(source: source, options: .init(format: .docx))) { error in
            guard let failure = error as? ConversionFailure else {
                return XCTFail("the failure is not a ConversionFailure: \(error)")
            }
            XCTAssertFalse(failure.plainMessage.contains("Fatal error"), failure.plainMessage)
            XCTAssertFalse(failure.plainMessage.contains("NSError"), failure.plainMessage)
            // The plain message never carries the text of an error of the
            // library.
            XCTAssertFalse(failure.plainMessage.contains("HwpxKit"), failure.plainMessage)
            XCTAssertFalse(failure.plainMessage.contains("ZipError"), failure.plainMessage)
            XCTAssertFalse(failure.plainMessage.contains("error 0"), failure.plainMessage)
            // The technical detail is there for the Details button.
            XCTAssertFalse(failure.technicalDetail.isEmpty)
        }
    }

    func testAMissingFileFails() {
        let source = folder.appendingPathComponent("gone.hwpx")
        let job = ConversionJob()
        XCTAssertThrowsError(try job.convert(source: source, options: .init(format: .docx)))
    }

    func testTheOutputOfAReadOnlyFolderGoesToDownloads() throws {
        let source = try makePackage(named: "report.hwpx")
        let downloads = folder.appendingPathComponent("Downloads")
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        // The job is given a folder that cannot be written to. The file is
        // put there before the folder is locked, because a locked folder
        // takes no new file either.
        let locked = folder.appendingPathComponent("Locked")
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        let lockedSource = locked.appendingPathComponent("report.hwpx")
        try FileManager.default.copyItem(at: source, to: lockedSource)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }

        let job = ConversionJob(downloadsFolder: downloads)
        let outcome = try job.convert(source: lockedSource, options: .init(format: .docx))
        XCTAssertEqual(outcome.destination, .downloads)
        XCTAssertEqual(outcome.outputURL.deletingLastPathComponent().path, downloads.path)
    }

    /// A cancelled conversion writes nothing.
    ///
    /// Testing the app found that the Cancel button did not cancel:
    /// the conversion ran to the end and the file was written. The flag of
    /// the task is what tells the conversion to stop, so the conversion
    /// asks at every step where it can stop.
    func testACancelledConversionWritesNothing() throws {
        let source = try makePackage(named: "report.hwpx")
        let job = ConversionJob()
        XCTAssertThrowsError(
            try job.convert(source: source, options: .init(format: .docx)) { true }
        ) { error in
            guard let failure = error as? ConversionFailure else {
                return XCTFail("the failure is not a ConversionFailure: \(error)")
            }
            XCTAssertEqual(failure, .cancelled)
        }
        let output = source.deletingLastPathComponent().appendingPathComponent("report.docx")
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    /// A cancellation is not a fault of the file, so it asks for no
    /// password and the message of the failure is not shown.
    func testACancellationIsNotAFaultOfTheFile() {
        XCTAssertFalse(ConversionFailure.cancelled.needsPassword)
        XCTAssertFalse(ConversionFailure.cancelled.wasWrongPassword)
    }
}
