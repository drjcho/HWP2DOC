// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit
import HwpxLayout

/// The runner of one conversion.
///
/// The runner is a type of its own, so the rules of a run are testable
/// without running the tool as a process.
public struct ToolRunner {
    /// Where the runner writes its messages.
    public var standardOutput: (String) -> Void
    /// Where the runner writes its errors.
    public var standardError: (String) -> Void
    /// The password reader, so the test does not ask on a terminal.
    public var readPassword: () -> String?

    public init(
        standardOutput: @escaping (String) -> Void = { print($0) },
        standardError: @escaping (String) -> Void = { message in
            FileHandle.standardError.write(Data((message + "\n").utf8))
        },
        readPassword: @escaping () -> String? = ToolRunner.readPasswordFromTerminal
    ) {
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.readPassword = readPassword
    }

    /// The name of the environment variable the password is read from.
    ///
    /// The tool never takes a password as an argument, because an argument
    /// is visible in the list of the processes of the machine.
    public static let passwordVariable = "HWPX_PASSWORD"

    /// The password from the environment, or from the terminal.
    ///
    /// The terminal is asked without echo: the echo of the terminal is
    /// switched off while the password is read and switched on again
    /// afterwards, so the password never appears on the screen and never
    /// stays in the scrollback of the terminal. The password is handed to
    /// the reader and forgotten: it is never stored and never written to
    /// the report.
    public static func readPasswordFromTerminal() -> String? {
        if let fromEnvironment = ProcessInfo.processInfo.environment[passwordVariable],
           !fromEnvironment.isEmpty {
            return fromEnvironment
        }
        guard isatty(FileHandle.standardInput.fileDescriptor) == 1 else { return nil }
        FileHandle.standardOutput.write(Data("password: ".utf8))
        let password = readWithoutEcho()
        FileHandle.standardOutput.write(Data("\n".utf8))
        return password
    }

    /// Reads one line from the terminal with the echo switched off.
    ///
    /// The echo is switched off before the line is read and switched on
    /// again afterwards, also when the read fails, so the terminal keeps
    /// the state it had.
    private static func readWithoutEcho() -> String? {
        let descriptor = FileHandle.standardInput.fileDescriptor
        var original = termios()
        guard tcgetattr(descriptor, &original) == 0 else {
            return readLine(strippingNewline: true)
        }
        var quiet = original
        quiet.c_lflag &= ~tcflag_t(ECHO)
        quiet.c_lflag |= tcflag_t(ECHONL)
        guard tcsetattr(descriptor, TCSAFLUSH, &quiet) == 0 else {
            return readLine(strippingNewline: true)
        }
        defer { tcsetattr(descriptor, TCSAFLUSH, &original) }
        return readLine(strippingNewline: true)
    }

    /// Runs one conversion.
    ///
    /// - Parameter options: what to convert and how.
    /// - Returns: the exit code of the run.
    public func run(_ options: ToolOptions) -> ToolExit {
        let input = URL(fileURLWithPath: options.input)
        let data: Data
        do {
            data = try Data(contentsOf: input)
        } catch {
            standardError("hwpxconv: the file could not be read: \(error.localizedDescription)")
            return .fatalError
        }

        // A Word document is read by the reader of Word and written as an
        // HWPX file, whatever format was asked for.
        if input.pathExtension.lowercased() == "docx" {
            return convertDocx(data: data, input: input, options: options)
        }

        var report = ConversionReport()
        let document: Document
        do {
            document = try HwpxPackage.read(
                data: data,
                password: nil,
                decryptor: CommonCryptoDecryptor(),
                report: &report
            )
        } catch let error as HwpxError {
            switch error {
            case .passwordRequired:
                // The password is only asked for when the file turns out to
                // be protected, so the terminal is not asked for a file that
                // opens without one.
                guard let password = readPassword() else {
                    standardError("hwpxconv: \(ToolError.passwordRequired)")
                    return .passwordRequired
                }
                return readWithPassword(password, data: data, options: options)
            case .wrongPassword:
                standardError("hwpxconv: \(ToolError.wrongPassword)")
                return .passwordRequired
            case .distributionLocked:
                standardError("hwpxconv: \(ToolError.distributionLocked)")
                return .fatalError
            default:
                standardError("hwpxconv: the file could not be read: \(error.errorDescription ?? "the file is damaged")")
                return .fatalError
            }
        } catch {
            standardError("hwpxconv: the file could not be read: \(error.localizedDescription)")
            return .fatalError
        }

        let output = URL(fileURLWithPath: options.output ?? defaultOutputPath(for: input, format: options.format))

        switch options.format {
        case .docx:
            return writeDocx(document: document, report: report, options: options, output: output)
        case .pdf:
            standardError("hwpxconv: this build does not write PDF")
            return .fatalError
        case .hwpx:
            return writeHwpx(document: document, report: report, options: options, output: output)
        case .html:
            standardError("hwpxconv: this build does not write HTML")
            return .fatalError
        }
    }

    /// Reads the file again, with the password.
    ///
    /// The password is handed to the reader and forgotten. It is never
    /// stored, never logged and never written to the report.
    private func readWithPassword(
        _ password: String,
        data: Data,
        options: ToolOptions
    ) -> ToolExit {
        var report = ConversionReport()
        let document: Document
        do {
            document = try HwpxPackage.read(
                data: data,
                password: password,
                decryptor: CommonCryptoDecryptor(),
                report: &report
            )
        } catch let error as HwpxError {
            switch error {
            case .wrongPassword:
                standardError("hwpxconv: \(ToolError.wrongPassword)")
                return .passwordRequired
            case .passwordRequired:
                standardError("hwpxconv: \(ToolError.passwordRequired)")
                return .passwordRequired
            default:
                standardError("hwpxconv: the file could not be read: \(error.errorDescription ?? "the file is damaged")")
                return .fatalError
            }
        } catch {
            standardError("hwpxconv: the file could not be read: \(error.localizedDescription)")
            return .fatalError
        }
        let input = URL(fileURLWithPath: options.input)
        let output = URL(fileURLWithPath: options.output ?? defaultOutputPath(for: input, format: options.format))
        switch options.format {
        case .docx:
            return writeDocx(document: document, report: report, options: options, output: output)
        case .hwpx:
            return writeHwpx(document: document, report: report, options: options, output: output)
        case .pdf, .html:
            return run(options)
        }
    }

    /// Writes the DOCX and finishes the run.
    private func writeDocx(
        document: Document,
        report: ConversionReport,
        options: ToolOptions,
        output: URL
    ) -> ToolExit {
        let fontOptions = FontOptions(
            mode: options.fonts,
            fontFolder: options.fontDirectory.map { URL(fileURLWithPath: $0) }
        )
        let resolver: FontResolver?
        do {
            resolver = try fontOptions.resolver()
        } catch {
            standardError("hwpxconv: the fonts could not be read: \(error)")
            return .fatalError
        }
        let writer = DocxWriter(document: document, fontResolver: resolver)
        let result = writer.writeWithCounts()

        var full = report
        for loss in result.losses {
            full.add(severity: .loss, code: "docx.loss", message: loss, part: "word/document.xml")
        }
        // The self check of section 6.4: what the writer wrote against what
        // the reader counted. A difference is a loss, and it is said aloud.
        full.writtenCounts = result.counts
        let countLosses = full.checkCounts()
        for warning in result.warnings {
            full.add(severity: .warning, code: "docx.warning", message: warning, part: "word/document.xml")
        }

        do {
            try result.package.build().write(to: output)
        } catch {
            standardError("hwpxconv: the file could not be written: \(error.localizedDescription)")
            return .fatalError
        }

        if let reportPath = options.report {
            do {
                try full.json().write(to: URL(fileURLWithPath: reportPath), atomically: true, encoding: .utf8)
            } catch {
                standardError("hwpxconv: the report could not be written: \(error.localizedDescription)")
                return .fatalError
            }
        }

        for warning in result.warnings {
            standardOutput("hwpxconv: warning: \(warning)")
        }
        for loss in result.losses {
            standardOutput("hwpxconv: loss: \(loss)")
        }
        for entry in countLosses {
            standardOutput("hwpxconv: loss: \(entry.message)")
        }
        standardOutput("hwpxconv: wrote \(output.path)")

        if options.strict && full.count(of: .loss) > 0 {
            standardError("hwpxconv: the report holds \(full.count(of: .loss)) losses and --strict is set")
            return .lossInStrictMode
        }
        return .success
    }

    /// The path of the output when `--out` was not given.
    /// Converts a Word document to an HWPX file.
    private func convertDocx(data: Data, input: URL, options: ToolOptions) -> ToolExit {
        var report = ConversionReport()
        let document: Document
        do {
            document = try DocxReader.read(data: data, report: &report)
        } catch {
            standardError("hwpxconv: the Word document could not be read: \(error)")
            return .fatalError
        }
        let path = options.output ?? defaultOutputPath(for: input, format: .hwpx)
        return writeHwpx(document: document, report: report, options: options, output: URL(fileURLWithPath: path))
    }

    /// Writes the HWPX file and finishes the run.
    private func writeHwpx(document: Document, report: ConversionReport, options: ToolOptions, output: URL) -> ToolExit {
        do {
            let data = try HwpxWriter(document: document).write()
            try data.write(to: output, options: .atomic)
        } catch {
            standardError("hwpxconv: the HWPX file could not be written: \(error)")
            return .fatalError
        }
        if let reportPath = options.report {
            try? report.json().write(toFile: reportPath, atomically: true, encoding: .utf8)
        }
        standardError("hwpxconv: wrote \(output.path)")
        return .success
    }

    private func defaultOutputPath(for input: URL, format: ToolFormat) -> String {
        input.deletingPathExtension().appendingPathExtension(format.rawValue).path
    }
}
