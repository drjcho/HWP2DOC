// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The format of the output.
public enum OutputFormat: String, Equatable, Sendable, CaseIterable {
    /// The Word document.
    case docx
    /// The PDF document.
    ///
    /// The case is compiled out of the app
    /// when the build setting `PDF_ENABLED` is off, so the DOCX only build
    /// stays clean.
    case pdf
    /// The HWPX file of Hangul, the output of a Word document.
    case hwpx

    /// The extension of the output file, without the dot.
    public var fileExtension: String {
        switch self {
        case .docx: return "docx"
        case .pdf: return "pdf"
        case .hwpx: return "hwpx"
        }
    }
}

/// How the memos are handled in the PDF output.
///
/// The specification names the setting of the settings window: omit
/// the memos, or append them to the end of the document.
public enum MemoHandling: String, Equatable, Sendable, CaseIterable {
    /// The memos are not in the PDF.
    case omit
    /// The memos are at the end of the PDF.
    case appendix
}

/// The name of the output file of a conversion.
///
/// Section 11: the output goes next to the source, with the same base name
/// and a new extension. An existing file is never overwritten. When the name
/// is taken, a space and a number are appended, starting at 2, the way Finder
/// does it.
public enum OutputNaming {
    /// The name of the output file for a source file.
    ///
    /// - Parameters:
    ///   - source: the file the user opened.
    ///   - format: the format of the output.
    ///   - exists: tells whether a file of that name is already there. The
    ///     caller passes a closure so the check is done against the disk
    ///     only when the name is a candidate.
    /// - Returns: the name of the output file.
    public static func fileName(
        for source: URL,
        format: OutputFormat,
        exists: (URL) -> Bool
    ) -> String {
        let base = source.deletingPathExtension().lastPathComponent
        let candidate = base + "." + format.fileExtension
        guard exists(source.deletingLastPathComponent().appendingPathComponent(candidate)) else {
            return candidate
        }
        var number = 2
        while true {
            let next = "\(base) \(number).\(format.fileExtension)"
            if !exists(source.deletingLastPathComponent().appendingPathComponent(next)) {
                return next
            }
            number += 1
        }
    }

    /// The URL of the output file for a source file.
    ///
    /// - Parameters:
    ///   - source: the file the user opened.
    ///   - format: the format of the output.
    ///   - folder: the folder the output goes into. It is the folder of the
    ///     source, or the Downloads folder when the source folder cannot be
    ///     written to.
    ///   - exists: tells whether a file of that name is already there.
    public static func outputURL(
        for source: URL,
        format: OutputFormat,
        in folder: URL,
        exists: (URL) -> Bool
    ) -> URL {
        folder.appendingPathComponent(
            fileName(for: source, format: format, exists: exists)
        )
    }
}

/// Where the output of a conversion goes.
///
/// Section 11: the output goes next to the source. When the source folder
/// cannot be written to, the output goes to the Downloads folder of the
/// user and the app says so.
public enum OutputDestination: Equatable, Sendable {
    /// The output is next to the source.
    case nextToSource
    /// The output is in the Downloads folder, because the folder of the
    /// source cannot be written to.
    case downloads

    /// The folder the output goes into.
    public func folder(for source: URL, downloads: URL) -> URL {
        switch self {
        case .nextToSource:
            return source.deletingLastPathComponent()
        case .downloads:
            return downloads
        }
    }
}

/// The rule that decides whether a folder can be written to.
///
/// The check is a write test in a temporary file of the folder, not a test of
/// the permission bits, because a folder may be writable even when its mode
/// says otherwise, and because the volume may be read only.
public enum FolderWritable {
    /// Whether a file can be written into the folder.
    ///
    /// - Parameter folder: the folder to test.
    public static func isWritable(_ folder: URL) -> Bool {
        let probe = folder.appendingPathComponent(".hwp2doc-write-test-\(ProcessInfo.processInfo.processIdentifier)")
        do {
            try Data("probe".utf8).write(to: probe)
            try? FileManager.default.removeItem(at: probe)
            return true
        } catch {
            try? FileManager.default.removeItem(at: probe)
            return false
        }
    }
}
