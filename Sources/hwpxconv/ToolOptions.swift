// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit
import HwpxLayout

/// The format the tool writes.
public enum ToolFormat: String, Equatable, Sendable, CaseIterable {
    case docx
    case pdf
    case html
    /// The HWPX file of Hangul, written from a Word document.
    case hwpx
}

/// How the memos are handled.
public enum ToolMemos: String, Equatable, Sendable, CaseIterable {
    case omit
    case appendix
}

/// The exit codes of the tool.
///
/// The specification:
///
/// - 0 on success;
/// - 1 on a fatal error;
/// - 2 when `--strict` is set and the report holds a `loss` entry;
/// - 3 when a password was required or wrong.
public enum ToolExit: Int32, Equatable, Sendable {
    case success = 0
    case fatalError = 1
    case lossInStrictMode = 2
    case passwordRequired = 3
}

/// The options of one run of the tool.
public struct ToolOptions: Equatable, Sendable {
    /// The file to convert.
    public var input: String
    /// The format to write.
    public var format: ToolFormat
    /// Where to write the result.
    public var output: String?
    /// Where to write the report.
    public var report: String?
    /// The mode of the fonts.
    public var fonts: FontOptions.Mode
    /// A folder of extra font files.
    public var fontDirectory: String?
    /// How the memos are handled.
    public var memos: ToolMemos
    /// Whether a loss in the report is a failure.
    public var strict: Bool

    public init(
        input: String,
        format: ToolFormat = .docx,
        output: String? = nil,
        report: String? = nil,
        fonts: FontOptions.Mode = .resolved,
        fontDirectory: String? = nil,
        memos: ToolMemos = .omit,
        strict: Bool = false
    ) {
        self.input = input
        self.format = format
        self.output = output
        self.report = report
        self.fonts = fonts
        self.fontDirectory = fontDirectory
        self.memos = memos
        self.strict = strict
    }
}

/// The errors of the tool.
public enum ToolError: Error, Equatable, Sendable, CustomStringConvertible {
    /// The arguments do not make a run.
    case failed(String)
    /// The file is protected and needs a password.
    case passwordRequired
    /// The password did not open the file.
    case wrongPassword
    /// The file is locked for distribution.
    case distributionLocked

    public var description: String {
        switch self {
        case .failed(let message): return message
        case .passwordRequired: return "the file is protected and needs a password"
        case .wrongPassword: return "the password did not open the file"
        case .distributionLocked: return "the file is locked for distribution and cannot be converted"
        }
    }
}

/// The parser of the arguments of the tool.
///
/// The parser is a type of its own, so the rules of the command line are
/// testable without running the tool.
public enum ToolParser {
    /// The result of parsing the arguments.
    public enum Result: Equatable, Sendable {
        /// The tool writes a file.
        case convert(ToolOptions)
        /// The tool prints its help.
        case help
        /// The tool prints its version.
        case version
        /// The tool writes the golden files.
        case regenerate
        /// The arguments do not make a run.
        case failure(String)
    }

    /// The flag that asks the tool to regenerate the golden files.
    public static let regenerateFlag = "--regenerate"

    /// Parses the arguments of the tool.
    ///
    /// - Parameter arguments: the arguments, without the name of the tool.
    public static func parse(_ arguments: [String]) -> Result {
        if arguments.contains("--help") || arguments.contains("-h") {
            return .help
        }
        if arguments.contains(regenerateFlag) {
            return .regenerate
        }
        var input: String?
        var format: ToolFormat = .docx
        var output: String?
        var report: String?
        var fonts: FontOptions.Mode = .resolved
        var fontDirectory: String?
        var memos: ToolMemos = .omit
        var strict = false

        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--to":
                index += 1
                guard index < arguments.count else {
                    return .failure("--to needs a format")
                }
                guard let value = ToolFormat(rawValue: arguments[index]) else {
                    return .failure("--to takes docx, pdf or html")
                }
                format = value
            case "--out":
                index += 1
                guard index < arguments.count else {
                    return .failure("--out needs a path")
                }
                output = arguments[index]
            case "--report":
                index += 1
                guard index < arguments.count else {
                    return .failure("--report needs a path")
                }
                report = arguments[index]
            case "--fonts":
                index += 1
                guard index < arguments.count else {
                    return .failure("--fonts needs a mode")
                }
                guard let value = FontOptions.Mode(rawValue: arguments[index]) else {
                    return .failure("--fonts takes resolved or original")
                }
                fonts = value
            case "--fontdir":
                index += 1
                guard index < arguments.count else {
                    return .failure("--fontdir needs a folder")
                }
                fontDirectory = arguments[index]
            case "--memos":
                index += 1
                guard index < arguments.count else {
                    return .failure("--memos needs a mode")
                }
                guard let value = ToolMemos(rawValue: arguments[index]) else {
                    return .failure("--memos takes omit or appendix")
                }
                memos = value
            case "--strict":
                strict = true
            default:
                if argument.hasPrefix("-") {
                    return .failure("the option \(argument) is not known")
                }
                if input == nil {
                    input = argument
                } else {
                    return .failure("only one input file is taken")
                }
            }
            index += 1
        }

        guard let input else {
            return .failure("no input file was given")
        }
        return .convert(ToolOptions(
            input: input,
            format: format,
            output: output,
            report: report,
            fonts: fonts,
            fontDirectory: fontDirectory,
            memos: memos,
            strict: strict
        ))
    }
}
