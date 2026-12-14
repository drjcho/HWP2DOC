// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import XCTest
@testable import HwpxKit

/// The golden files read by the system of macOS. Section 15.
///
/// The reader of macOS is the one of TextEdit and of Pages. It is not the
/// reader of the project, so a file it reads is a file an outside
/// implementation understands. The tool that reads it is `textutil`, which
/// uses that reader.
final class DocxSystemReaderTests: XCTestCase {
    /// The text of a file, as the system of macOS reads it.
    ///
    /// - Returns: the text, or nil when the system cannot read the file.
    func systemText(of path: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/textutil")
        process.arguments = ["-convert", "txt", "-stdout", path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        return text.isEmpty ? "" : text
    }

    /// Every golden file must be readable by the system of macOS.
    ///
    /// A file the system cannot read is a file a word processor would ask
    /// about, and the criterion is that no word processor asks.
    func testTheSystemOfMacOSReadsEveryGoldenFile() throws {
        let folder = GoldenFiles.root + "/" + GoldenFiles.folder
        let names = try FileManager.default.contentsOfDirectory(atPath: folder)
        let files = names.filter { $0.hasSuffix(".docx") }.sorted()
        XCTAssertFalse(files.isEmpty, "there are golden files")
        for name in files {
            let path = folder + "/" + name
            XCTAssertNotNil(
                systemText(of: path),
                "\(name): the system of macOS cannot read the file, so a word processor would ask about it"
            )
        }
    }

    /// The text of a fixture must survive the round trip, so the system of
    /// macOS reads the words the reader read.
    func testTheTextOfTheFixtureSurvives() throws {
        let path = GoldenFiles.root + "/" + GoldenFiles.folder + "/basic.docx"
        let text = try XCTUnwrap(systemText(of: path))
        XCTAssertTrue(text.contains("첫 번째 문단입니다."), "the first paragraph is there")
        XCTAssertTrue(text.contains("탭이 있습니다."), "the tab is there")
    }
}
