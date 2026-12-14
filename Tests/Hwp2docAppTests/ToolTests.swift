// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
import HwpxKit
@testable import hwpxconv

/// The parser of the arguments of the tool. Section 11.
final class ToolParserTests: XCTestCase {
    func testAFileAndNoOptionMakesADOCX() {
        let result = ToolParser.parse(["file.hwpx"])
        guard case .convert(let options) = result else {
            return XCTFail("the arguments do not make a run: \(result)")
        }
        XCTAssertEqual(options.input, "file.hwpx")
        XCTAssertEqual(options.format, .docx)
        XCTAssertNil(options.output)
        XCTAssertNil(options.report)
        XCTAssertEqual(options.fonts, .resolved)
        XCTAssertNil(options.fontDirectory)
        XCTAssertEqual(options.memos, .omit)
        XCTAssertFalse(options.strict)
    }

    func testEveryOptionIsRead() {
        let result = ToolParser.parse([
            "file.hwpx",
            "--to", "docx",
            "--out", "/tmp/out.docx",
            "--report", "/tmp/report.json",
            "--fonts", "original",
            "--fontdir", "/tmp/fonts",
            "--memos", "appendix",
            "--strict"
        ])
        guard case .convert(let options) = result else {
            return XCTFail("the arguments do not make a run: \(result)")
        }
        XCTAssertEqual(options.input, "file.hwpx")
        XCTAssertEqual(options.format, .docx)
        XCTAssertEqual(options.output, "/tmp/out.docx")
        XCTAssertEqual(options.report, "/tmp/report.json")
        XCTAssertEqual(options.fonts, .original)
        XCTAssertEqual(options.fontDirectory, "/tmp/fonts")
        XCTAssertEqual(options.memos, .appendix)
        XCTAssertTrue(options.strict)
    }

    func testTheFormatMayBePDFOrHTML() {
        for name in ["docx", "pdf", "html"] {
            let result = ToolParser.parse(["file.hwpx", "--to", name])
            guard case .convert(let options) = result else {
                return XCTFail("the format \(name) does not parse")
            }
            XCTAssertEqual(options.format.rawValue, name)
        }
    }

    func testAnUnknownFormatIsAFailure() {
        guard case .failure = ToolParser.parse(["file.hwpx", "--to", "docxx"]) else {
            return XCTFail("an unknown format must be a failure")
        }
    }

    func testAnUnknownOptionIsAFailure() {
        guard case .failure = ToolParser.parse(["file.hwpx", "--bogus"]) else {
            return XCTFail("an unknown option must be a failure")
        }
    }

    func testAnOptionWithoutItsValueIsAFailure() {
        guard case .failure = ToolParser.parse(["file.hwpx", "--out"]) else {
            return XCTFail("an option without its value must be a failure")
        }
        guard case .failure = ToolParser.parse(["file.hwpx", "--to"]) else {
            return XCTFail("an option without its value must be a failure")
        }
    }

    func testNoFileIsAFailure() {
        guard case .failure = ToolParser.parse([]) else {
            return XCTFail("no file must be a failure")
        }
    }

    func testTwoFilesAreAFailure() {
        guard case .failure = ToolParser.parse(["a.hwpx", "b.hwpx"]) else {
            return XCTFail("two files must be a failure")
        }
    }

    func testTheHelpIsRead() {
        guard case .help = ToolParser.parse(["--help"]) else {
            return XCTFail("the help must be read")
        }
        guard case .help = ToolParser.parse(["-h"]) else {
            return XCTFail("the help must be read")
        }
    }

    func testTheFlagForTheGoldenFilesIsRead() {
        guard case .regenerate = ToolParser.parse(["--regenerate"]) else {
            return XCTFail("the flag for the golden files must be read")
        }
    }

    func testTheOptionsMayComeInAnyOrder() {
        let result = ToolParser.parse(["--strict", "file.hwpx", "--to", "docx"])
        guard case .convert(let options) = result else {
            return XCTFail("the arguments do not make a run: \(result)")
        }
        XCTAssertEqual(options.input, "file.hwpx")
        XCTAssertTrue(options.strict)
    }
}

/// The exit codes of the tool. Section 11.
final class ToolRunnerTests: XCTestCase {
    private var folder: URL!
    private var messages: [String] = []
    private var errors: [String] = []

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-tool-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        messages = []
        errors = []
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A package built from the fixtures of the repository.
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
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "Contents/header.xml", data: Data(contentsOf: parts.appendingPathComponent("header.xml")))
        try writer.addEntry(name: "Contents/section0.xml", data: Data(contentsOf: parts.appendingPathComponent("basic.xml")))
        let target = folder.appendingPathComponent(name)
        try writer.build().write(to: target)
        return target
    }

    private func runner(password: String? = nil) -> ToolRunner {
        ToolRunner(
            standardOutput: { self.messages.append($0) },
            standardError: { self.errors.append($0) },
            readPassword: { password }
        )
    }

    func testASuccessfulRunReturnsZero() throws {
        let source = try makePackage(named: "report.hwpx")
        let output = folder.appendingPathComponent("out.docx")
        let code = runner().run(ToolOptions(input: source.path, format: .docx, output: output.path))
        XCTAssertEqual(code, .success)
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path))
    }

    func testTheReportIsWritten() throws {
        let source = try makePackage(named: "report.hwpx")
        let output = folder.appendingPathComponent("out.docx")
        let report = folder.appendingPathComponent("report.json")
        let code = runner().run(ToolOptions(
            input: source.path,
            format: .docx,
            output: output.path,
            report: report.path
        ))
        XCTAssertEqual(code, .success)
        let text = try String(contentsOf: report, encoding: .utf8)
        XCTAssertTrue(text.contains("counts"), text)
        XCTAssertTrue(text.contains("paragraphs"), text)
    }

    func testAMissingFileReturnsOne() {
        let code = runner().run(ToolOptions(input: folder.appendingPathComponent("gone.hwpx").path))
        XCTAssertEqual(code, .fatalError)
    }

    func testADamagedFileReturnsOne() throws {
        let source = folder.appendingPathComponent("broken.hwpx")
        try Data("not a zip".utf8).write(to: source)
        let code = runner().run(ToolOptions(input: source.path))
        XCTAssertEqual(code, .fatalError)
        XCTAssertFalse(errors.joined().contains("Fatal error"), errors.joined())
    }

    func testTheFormatThatIsNotBuiltReturnsOne() throws {
        let source = try makePackage(named: "report.hwpx")
        let code = runner().run(ToolOptions(input: source.path, format: .pdf))
        XCTAssertEqual(code, .fatalError)
    }

    func testAProtectedFileWithoutAPasswordReturnsThree() throws {
        let source = try makePackage(named: "report.hwpx")
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">
          <manifest:file-entry manifest:full-path="Contents/header.xml" manifest:media-type="application/xml" manifest:size="100">
            <manifest:encryption-data manifest:checksum="AAAA" manifest:checksum-type="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k">
              <manifest:algorithm manifest:algorithm-name="http://www.w3.org/2001/04/xmlenc#aes256-cbc" manifest:initialisation-vector="AAAAAAAAAAAAAAAAAAAAAA=="/>
              <manifest:key-derivation manifest:key-derivation-name="PBKDF2" manifest:iteration-count="1024" manifest:key-size="32" manifest:salt="AAAAAAAAAAAAAAAAAAAAAA=="/>
              <manifest:start-key-generation manifest:start-key-generation-name="http://www.w3.org/2000/09/xmldsig#sha256" manifest:key-size="32"/>
            </manifest:encryption-data>
          </manifest:file-entry>
        </manifest:manifest>
        """
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "Contents/header.xml", data: Data("<hp:head/>".utf8))
        let target = folder.appendingPathComponent("protected.hwpx")
        try writer.build().write(to: target)
        XCTAssertEqual(runner().run(ToolOptions(input: target.path)), .passwordRequired)
    }

    func testAProtectedFileWithAWrongPasswordReturnsThree() throws {
        let source = try makePackage(named: "report.hwpx")
        let manifest = """
        <?xml version="1.0" encoding="UTF-8"?>
        <manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0">
          <manifest:file-entry manifest:full-path="Contents/header.xml" manifest:media-type="application/xml" manifest:size="100">
            <manifest:encryption-data manifest:checksum="AAAA" manifest:checksum-type="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0#sha256-1k">
              <manifest:algorithm manifest:algorithm-name="http://www.w3.org/2001/04/xmlenc#aes256-cbc" manifest:initialisation-vector="AAAAAAAAAAAAAAAAAAAAAA=="/>
              <manifest:key-derivation manifest:key-derivation-name="PBKDF2" manifest:iteration-count="1024" manifest:key-size="32" manifest:salt="AAAAAAAAAAAAAAAAAAAAAA=="/>
              <manifest:start-key-generation manifest:start-key-generation-name="http://www.w3.org/2000/09/xmldsig#sha256" manifest:key-size="32"/>
            </manifest:encryption-data>
          </manifest:file-entry>
        </manifest:manifest>
        """
        let writer = ZipWriter()
        try writer.addEntry(name: "mimetype", data: Data("application/hwp+zip".utf8), compress: false)
        try writer.addEntry(name: "META-INF/manifest.xml", data: Data(manifest.utf8))
        try writer.addEntry(name: "Contents/header.xml", data: Data("<hp:head/>".utf8))
        let target = folder.appendingPathComponent("protected.hwpx")
        try writer.build().write(to: target)
        let code = runner(password: "wrong").run(ToolOptions(input: target.path))
        XCTAssertEqual(code, .passwordRequired)
    }

    func testThePasswordIsNotTakenAsAnArgument() {
        // The parser knows no option that takes a password, so a password
        // can never appear in the list of the processes of the machine.
        guard case .failure = ToolParser.parse(["file.hwpx", "--password", "secret"]) else {
            return XCTFail("a password must not be taken as an option")
        }
    }

    func testThePasswordVariableIsTheNameTheSpecificationNames() {
        XCTAssertEqual(ToolRunner.passwordVariable, "HWPX_PASSWORD")
    }
}
