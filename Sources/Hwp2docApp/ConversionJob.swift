// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit
import HwpxLayout

/// What happened in a conversion.
///
/// The result is what the result panel shows: the path of the output, the
/// one line summary of the report, and the losses that the panel shows
/// without the user asking.
public struct ConversionOutcome: Equatable, Sendable {
    /// The path of the file that was written.
    public var outputURL: URL
    /// Where the output went, when it did not go next to the source.
    public var destination: OutputDestination
    /// The report of the conversion.
    public var report: ConversionReport
    /// The number of font substitutions the conversion made.
    public var fontSubstitutions: Int
    /// The text of the report, for the Details button.
    public var reportText: String
    /// Whether the source package was password protected.
    ///
    /// Section 11: the converted file is not password protected, and the
    /// result panel says so, so the user can decide where to keep it. The
    /// flag is set when a password was used to read the package.
    public var sourceWasProtected: Bool

    public init(
        outputURL: URL,
        destination: OutputDestination,
        report: ConversionReport,
        fontSubstitutions: Int,
        reportText: String,
        sourceWasProtected: Bool = false
    ) {
        self.outputURL = outputURL
        self.destination = destination
        self.report = report
        self.fontSubstitutions = fontSubstitutions
        self.reportText = reportText
        self.sourceWasProtected = sourceWasProtected
    }

    /// The number of losses of the report.
    public var lossCount: Int {
        report.count(of: .loss)
    }

    /// Whether the panel must show the losses without being asked.
    ///
    /// Section 11: a report with any `loss` entry is shown in the panel
    /// without the user having to ask.
    public var hasLosses: Bool {
        lossCount > 0
    }
}

/// Why a conversion failed.
public enum ConversionFailure: Error, Equatable, Sendable {
    /// The file could not be read.
    ///
    /// The plain message says the file could not be read. The technical
    /// detail holds what the reader said, and it is only shown when the
    /// user asks for it.
    case unreadable(plain: String, detail: String)
    /// The package is protected and needs a password.
    case passwordRequired(fileName: String)
    /// The password did not open the package.
    case wrongPassword(fileName: String)
    /// The package is locked for distribution and cannot be converted.
    case distributionLocked(fileName: String)
    /// The output could not be written.
    case outputFailed(plain: String, detail: String)
    /// The user cancelled the conversion.
    ///
    /// A cancelled conversion is not a failure: nothing is written and no
    /// panel of a failure is shown. The case is here so the app can tell a
    /// cancellation from a fault of the file.
    case cancelled

    /// The plain message of the failure. Section 11: failures show a
    /// plain message, never a raw stack trace and never the text of an
    /// error of the library.
    public var plainMessage: String {
        switch self {
        case .unreadable(let plain, _):
            return plain
        case .passwordRequired(let fileName):
            return "\(fileName) is protected and needs a password."
        case .wrongPassword(let fileName):
            return "The password did not open \(fileName)."
        case .distributionLocked(let fileName):
            return "\(fileName) is locked for distribution and cannot be converted."
        case .outputFailed(let plain, _):
            return plain
        case .cancelled:
            return "The conversion was cancelled."
        }
    }

    /// The technical detail, shown on request.
    public var technicalDetail: String {
        switch self {
        case .unreadable(_, let detail): return detail
        case .passwordRequired(let fileName): return "password required for \(fileName)"
        case .wrongPassword(let fileName): return "wrong password for \(fileName)"
        case .distributionLocked(let fileName): return "distribution locked: \(fileName)"
        case .outputFailed(_, let detail): return detail
        case .cancelled: return "cancelled"
        }
    }

    /// Whether the failure is one the password prompt handles.
    ///
    /// A protected file asks for the password, and a wrong password asks
    /// again with a short message. There is no attempt limit.
    public var needsPassword: Bool {
        switch self {
        case .passwordRequired, .wrongPassword: return true
        case .unreadable, .distributionLocked, .outputFailed, .cancelled: return false
        }
    }

    /// Whether the password was wrong, as opposed to missing.
    public var wasWrongPassword: Bool {
        if case .wrongPassword = self { return true }
        return false
    }
}

/// The conversion of one file.
///
/// The conversion reads the package, writes the output and reports what it
/// did. It never touches the network and never writes anywhere else than
/// the output file.
public struct ConversionJob {
    /// The options of the conversion.
    public struct Options: Equatable, Sendable {
        /// The format of the output.
        public var format: OutputFormat
        /// The fonts of the output.
        public var fonts: FontOptions
        /// How the memos are handled.
        public var memos: MemoHandling

        public init(
            format: OutputFormat = .docx,
            fonts: FontOptions = FontOptions(),
            memos: MemoHandling = .omit
        ) {
            self.format = format
            self.fonts = fonts
            self.memos = memos
        }
    }

    /// The fonts the app uses. The app resolves the fonts of the document
    /// against the fonts of the Mac, with the bundled fonts registered for
    /// the process of the app.
    public var fontOptions: FontOptions
    /// The limits the hostile input rules set. Section 11.
    public var limits: ZipLimits
    /// The folder the output goes to when the folder of the source cannot be
    /// written to.
    public var downloadsFolder: URL

    public init(
        fontOptions: FontOptions = FontOptions(),
        limits: ZipLimits = .standard,
        downloadsFolder: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    ) {
        self.fontOptions = fontOptions
        self.limits = limits
        self.downloadsFolder = downloadsFolder
    }

    /// Converts one file.
    ///
    /// - Parameters:
    ///   - source: the file to convert.
    ///   - options: what to write.
    ///   - password: the password, when the package is protected. The
    ///     password is handed to the reader and forgotten. It is never
    ///     stored, never logged and never written to the report.
    ///   - isCancelled: whether the user has cancelled the conversion.
    ///     The conversion asks at every step where it can stop, so a
    ///     cancelled conversion writes nothing.
    /// - Returns: what the conversion did.
    /// - Throws: `ConversionFailure` for every failure the user sees.
    public func convert(
        source: URL,
        options: Options,
        password: String? = nil,
        isCancelled: @Sendable () -> Bool = { false }
    ) throws -> ConversionOutcome {
        try checkCancelled(isCancelled)

        let data: Data
        do {
            data = try Data(contentsOf: source)
        } catch {
            throw ConversionFailure.unreadable(
                plain: "The file could not be read.",
                detail: error.localizedDescription
            )
        }

        try checkCancelled(isCancelled)

        // A Word document goes the other way: it is read as Word and
        // written as an HWPX file next to it.
        if source.pathExtension.lowercased() == "docx" {
            return try convertWord(source: source, data: data, isCancelled: isCancelled)
        }

        var report = ConversionReport()
        let document: Document
        do {
            document = try HwpxPackage.read(
                data: data,
                password: password,
                limits: limits,
                decryptor: CommonCryptoDecryptor(),
                report: &report
            )
        } catch let error as HwpxError {
            throw failure(for: error, fileName: source.lastPathComponent)
        } catch {
            throw ConversionFailure.unreadable(
                plain: "The file is not a package the app can read.",
                detail: error.localizedDescription
            )
        }

        try checkCancelled(isCancelled)

        let resolver = try makeResolver()
        let writer = DocxWriter(document: document, fontResolver: resolver)
        let result = writer.writeWithCounts()

        for loss in result.losses {
            report.add(severity: .loss, code: "docx.loss", message: loss, part: "word/document.xml")
        }
        for warning in result.warnings {
            report.add(severity: .warning, code: "docx.warning", message: warning, part: "word/document.xml")
        }

        try checkCancelled(isCancelled)

        let destination = outputDestination(for: source)
        let folder = destination.folder(for: source, downloads: downloadsFolder)
        let outputURL = OutputNaming.outputURL(
            for: source,
            format: options.format,
            in: folder,
            exists: { FileManager.default.fileExists(atPath: $0.path) }
        )

        let package: Data
        do {
            package = try result.package.build()
        } catch {
            throw ConversionFailure.outputFailed(
                plain: "The converted file could not be built.",
                detail: error.localizedDescription
            )
        }

        // The last check before the file is written. Past this point the
        // conversion has written something, and there is nothing to undo.
        try checkCancelled(isCancelled)

        do {
            try package.write(to: outputURL, options: .atomic)
        } catch {
            throw ConversionFailure.outputFailed(
                plain: "The converted file could not be saved.",
                detail: error.localizedDescription
            )
        }

        let substitutions = resolver?.substitutions.count ?? 0
        return ConversionOutcome(
            outputURL: outputURL,
            destination: destination,
            report: report,
            fontSubstitutions: substitutions,
            reportText: report.plainText(),
            sourceWasProtected: password != nil
        )
    }

    /// Converts a Word document to an HWPX file, saved next to it.
    private func convertWord(
        source: URL,
        data: Data,
        isCancelled: @Sendable () -> Bool
    ) throws -> ConversionOutcome {
        var report = ConversionReport()
        let document: Document
        do {
            document = try DocxReader.read(data: data, limits: limits, report: &report)
        } catch {
            throw ConversionFailure.unreadable(
                plain: "The Word document could not be read.",
                detail: error.localizedDescription
            )
        }
        try checkCancelled(isCancelled)
        let package: Data
        do {
            package = try HwpxWriter(document: document).write()
        } catch {
            throw ConversionFailure.outputFailed(
                plain: "The HWPX file could not be built.",
                detail: error.localizedDescription
            )
        }
        let destination = outputDestination(for: source)
        let folder = destination.folder(for: source, downloads: downloadsFolder)
        let outputURL = OutputNaming.outputURL(
            for: source,
            format: .hwpx,
            in: folder,
            exists: { FileManager.default.fileExists(atPath: $0.path) }
        )
        try checkCancelled(isCancelled)
        do {
            try package.write(to: outputURL, options: .atomic)
        } catch {
            throw ConversionFailure.outputFailed(
                plain: "The converted file could not be saved.",
                detail: error.localizedDescription
            )
        }
        return ConversionOutcome(
            outputURL: outputURL,
            destination: destination,
            report: report,
            fontSubstitutions: 0,
            reportText: report.plainText(),
            sourceWasProtected: false
        )
    }

    /// Stops the conversion when the user has cancelled it.
    ///
    /// The conversion is a synchronous call, so the flag of the task is
    /// what tells it to stop. The check is at the steps where the
    /// conversion can stop without leaving a half written file behind.
    private func checkCancelled(_ isCancelled: @Sendable () -> Bool) throws {
        if isCancelled() {
            throw ConversionFailure.cancelled
        }
    }

    /// The failure the user sees for an error of the reader.
    private func failure(for error: HwpxError, fileName: String) -> ConversionFailure {
        switch error {
        case .passwordRequired:
            return .passwordRequired(fileName: fileName)
        case .wrongPassword:
            return .wrongPassword(fileName: fileName)
        case .distributionLocked:
            return .distributionLocked(fileName: fileName)
        default:
            // The plain message says the file could not be read. What the
            // reader said is the technical detail, and it is only shown
            // when the user asks for it.
            return .unreadable(
                plain: "The file could not be read. It is not a document the app can open.",
                detail: error.errorDescription ?? "the file is damaged"
            )
        }
    }

    /// The resolver of the fonts, when the fonts are resolved.
    private func makeResolver() throws -> FontResolver? {
        try fontOptions.resolver()
    }

    /// Where the output goes: next to the source, or to the Downloads folder
    /// when the folder of the source cannot be written to.
    private func outputDestination(for source: URL) -> OutputDestination {
        let folder = source.deletingLastPathComponent()
        if FolderWritable.isWritable(folder) {
            return .nextToSource
        }
        return .downloads
    }
}

/// The one line summary of a report.
///
/// Section 11: "Converted. 3 font substitutions, 0 losses."
public enum ReportSummary {
    /// The one line summary of a conversion.
    public static func line(for outcome: ConversionOutcome) -> String {
        let substitutions = outcome.fontSubstitutions
        let losses = outcome.lossCount
        return "Converted. \(substitutions) font substitutions, \(losses) losses."
    }
}
