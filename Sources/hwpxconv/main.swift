// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit
import HwpxLayout

/// The command line tool, wrapping both libraries for scripting and tests.
///
/// The specification: the tool converts one HWPX file and writes
/// the result. It never touches the network and holds no compliance code.
@main
struct HwpxConv {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        switch ToolParser.parse(arguments) {
        case .help:
            print(usage)
            exit(ToolExit.success.rawValue)
        case .version:
            print("hwpxconv \(HwpxKitVersion.current) (hwpxlayout \(HwpxLayoutVersion.current))")
            exit(ToolExit.success.rawValue)
        case .regenerate:
            regenerateGoldenFiles()
            exit(ToolExit.success.rawValue)
        case .failure(let message):
            FileHandle.standardError.write(Data(("hwpxconv: \(message)\n").utf8))
            FileHandle.standardError.write(Data((usage + "\n").utf8))
            exit(ToolExit.fatalError.rawValue)
        case .convert(let options):
            let runner = ToolRunner()
            exit(runner.run(options).rawValue)
        }
    }

    /// The help of the tool.
    static var usage: String {
        """
        usage: hwpxconv <input.hwpx or input.hwp> --to docx|pdf|html [--out <path>]
                        [--report <path.json>] [--fonts resolved|original]
                        [--fontdir <folder>] [--memos omit|appendix] [--strict]
                [--regenerate] [--help]

          --to <format>   Write the file in this format. This build writes
                         DOCX; PDF and HTML depend on the build.
          --out <path>    Write the result to this path. The default is the
                         name of the input with the extension of the format.
          --report <path> Write the report of the conversion as JSON.
          --fonts         resolved replaces the font names of the document with
                         the faces that exist on the Mac and reports every
                         substitution. original writes the names of the
                         document untouched. The default is resolved.
          --fontdir       A folder of extra font files, normally the Fonts
                         folder of the repository. The tool registers them for
                         its own process and installs nothing.
          --memos         omit leaves the memos out; appendix puts them at the
                         end. It matters for the PDF.
          --strict        The exit code is 2 when the report holds a loss.
          --regenerate    Write the golden files of the DOCX writer from the
                         fixtures under Tests/Fixtures/parts. The files are
                         only written with this flag, so a change in the
                         writer shows up as a difference in the test run.
          --help          Show this text.

        The exit code is 0 on success, 1 on a fatal error, 2 when --strict is
        set and the report holds a loss, and 3 when the file is protected and
        the password was wrong or missing. The password is read from the
        environment variable HWPX_PASSWORD or asked for on the terminal
        without echo. It is never taken as an argument.

        """
    }

    /// Writes the golden file of every fixture.
    ///
    /// The fixtures are read from the parts folder of the repository, so the
    /// files are the same the test run compares against.
    static func regenerateGoldenFiles() {
        guard let root = repositoryRoot() else {
            print("hwpxconv: the repository root was not found, run the tool from the repository")
            return
        }
        let parts = root + "/Tests/Fixtures/parts"
        let golden = root + "/Tests/Fixtures/golden"
        do {
            try FileManager.default.createDirectory(atPath: golden, withIntermediateDirectories: true)
        } catch {
            print("hwpxconv: the golden folder was not made: \(error)")
            return
        }
        let names = fixtureNames(in: parts)
        guard !names.isEmpty else {
            print("hwpxconv: no fixture was found in \(parts)")
            return
        }
        for name in names {
            do {
                let data = try goldenData(fixture: name, root: root)
                let file = golden + "/\(name).docx"
                try data.write(to: URL(fileURLWithPath: file))
                print("hwpxconv: wrote \(file) (\(data.count) bytes)")
            } catch {
                print("hwpxconv: \(name) was not written: \(error)")
            }
        }
    }

    /// The DOCX the writer produces for a fixture.
    ///
    /// The package of the fixture is built the same way the test run
    /// builds it, so the golden file and the test agree.
    static func goldenData(fixture: String, root: String) throws -> Data {
        let package = try FixturePackage.package(body: fixture, root: root)
        var report = ConversionReport()
        let document = try HwpxPackage.read(data: package, report: &report)
        return try DocxWriter(document: document).write().build()
    }

    /// The names of the fixtures of the parts folder.
    ///
    /// The parts folder holds the header of the document and the parts of the
    /// fixtures, so the header is left out.
    static func fixtureNames(in parts: String) -> [String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: parts) else { return [] }
        return names
            .filter { $0.hasSuffix(".xml") && $0 != "header.xml" }
            .map { String($0.dropLast(4)) }
            .sorted()
    }

    /// The root of the repository.
    ///
    /// The tool looks for the folder of the package from the working
    /// directory and from the folder of the tool itself.
    static func repositoryRoot() -> String? {
        var folder = FileManager.default.currentDirectoryPath
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: folder + "/Package.swift") {
                return folder
            }
            let parent = (folder as NSString).deletingLastPathComponent
            if parent == folder { break }
            folder = parent
        }
        let tool = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
        var here = tool
        for _ in 0..<6 {
            if FileManager.default.fileExists(atPath: here + "/Package.swift") {
                return here
            }
            let parent = (here as NSString).deletingLastPathComponent
            if parent == here { break }
            here = parent
        }
        return nil
    }
}
