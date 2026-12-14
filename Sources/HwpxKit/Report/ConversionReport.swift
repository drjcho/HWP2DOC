// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The conversion report. Section 6.4.
public struct ConversionReport: Equatable, Sendable {
    /// How serious an entry is.
    public enum Severity: String, Equatable, Sendable, Comparable {
        /// Skipped metadata.
        case info
        /// An approximation was used.
        case warning
        /// Visible content was not carried over.
        case loss

        private var order: Int {
            switch self {
            case .info: return 0
            case .warning: return 1
            case .loss: return 2
            }
        }

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.order < rhs.order
        }
    }

    /// One line of the report.
    public struct Entry: Equatable, Sendable {
        /// How serious the entry is.
        public var severity: Severity
        /// A stable identifier for the entry, such as "unsupported.equation".
        public var code: String
        /// The text a person reads.
        public var message: String
        /// The package part the entry came from.
        public var part: String
        /// The path of the element inside the part, when the entry has one.
        public var path: String?
        /// How many times the situation occurred.
        public var count: Int

        public init(
            severity: Severity,
            code: String,
            message: String,
            part: String,
            path: String? = nil,
            count: Int = 1
        ) {
            self.severity = severity
            self.code = code
            self.message = message
            self.part = part
            self.path = path
            self.count = count
        }
    }

    /// The counts the reader and the writers fill in.
    public struct Counts: Equatable, Sendable, Codable {
        /// The number of paragraphs.
        public var paragraphs: Int
        /// The number of runs of text.
        public var runs: Int
        /// The number of characters, counted as Unicode scalar values.
        public var characters: Int
        /// The number of tables.
        public var tables: Int
        /// The number of cells.
        public var cells: Int
        /// The number of cells that merge other cells.
        public var mergedCells: Int
        /// The number of pictures.
        public var pictures: Int
        /// The number of memo fields.
        public var memos: Int
        /// The number of highlighted runs.
        public var highlights: Int

        public init(
            paragraphs: Int = 0,
            runs: Int = 0,
            characters: Int = 0,
            tables: Int = 0,
            cells: Int = 0,
            mergedCells: Int = 0,
            pictures: Int = 0,
            memos: Int = 0,
            highlights: Int = 0
        ) {
            self.paragraphs = paragraphs
            self.runs = runs
            self.characters = characters
            self.tables = tables
            self.cells = cells
            self.mergedCells = mergedCells
            self.pictures = pictures
            self.memos = memos
            self.highlights = highlights
        }
    }

    /// The counts a writer filled in from what it wrote.
    public var writtenCounts: Counts?

    /// The entries of the report.
    public var entries: [Entry]
    /// The counts of the report.
    public var counts: Counts

    public init(entries: [Entry] = [], counts: Counts = Counts(), writtenCounts: Counts? = nil) {
        self.entries = entries
        self.counts = counts
        self.writtenCounts = writtenCounts
    }

    /// The entries of a given severity.
    public func entries(of severity: Severity) -> [Entry] {
        entries.filter { $0.severity == severity }
    }

    /// The number of entries of a given severity.
    public func count(of severity: Severity) -> Int {
        entries(of: severity).reduce(0) { $0 + $1.count }
    }

    /// Whether the report holds no loss.
    public var isClean: Bool {
        count(of: .loss) == 0
    }

    /// Adds an entry.
    public mutating func add(
        severity: Severity,
        code: String,
        message: String,
        part: String,
        path: String? = nil,
        count: Int = 1
    ) {
        entries.append(
            Entry(
                severity: severity,
                code: code,
                message: message,
                part: part,
                path: path,
                count: count
            )
        )
    }

    /// The self check of section 6.4: the reader counts and the writer counts
    /// must match. A mismatch is itself a `loss` entry.
    ///
    /// - Returns: the loss entries the mismatch produced.
    @discardableResult
    public mutating func checkCounts() -> [Entry] {
        guard let written = writtenCounts else { return [] }
        var losses: [Entry] = []
        for (name, reader, writer) in [
            ("paragraphs", counts.paragraphs, written.paragraphs),
            ("runs", counts.runs, written.runs),
            ("characters", counts.characters, written.characters),
            ("tables", counts.tables, written.tables),
            ("cells", counts.cells, written.cells),
            ("mergedCells", counts.mergedCells, written.mergedCells),
            ("pictures", counts.pictures, written.pictures),
            ("memos", counts.memos, written.memos),
            ("highlights", counts.highlights, written.highlights),
        ] {
            guard reader != writer else { continue }
            let entry = Entry(
                severity: .loss,
                code: "counts.mismatch.\(name)",
                message: "the reader counted \(reader) \(name) but the writer wrote \(writer)",
                part: "",
                count: abs(reader - writer)
            )
            losses.append(entry)
            entries.append(entry)
        }
        return losses
    }

    /// The JSON form the command line shows. Section 6.4.
    public func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let payload = JSONPayload(
            counts: counts,
            writtenCounts: writtenCounts,
            entries: entries.map {
                JSONEntry(
                    severity: $0.severity.rawValue,
                    code: $0.code,
                    message: $0.message,
                    part: $0.part,
                    path: $0.path,
                    count: $0.count
                )
            }
        )
        let data = try encoder.encode(payload)
        return String(decoding: data, as: UTF8.self)
    }

    private struct JSONPayload: Encodable {
        let counts: Counts
        let writtenCounts: Counts?
        let entries: [JSONEntry]
    }

    private struct JSONEntry: Encodable {
        let severity: String
        let code: String
        let message: String
        let part: String
        let path: String?
        let count: Int
    }

    /// The codes of entries that only say the reader skipped markup it does
    /// not use. They change nothing the reader sees, so the plain text the
    /// app shows sums them up in one line instead of listing each one.
    public static let readerNoteCodes: Set<String> = ["unknown.element", "unknown.attribute"]

    /// The plain text form the app shows.
    ///
    /// The losses come first, then the other warnings. The markup the reader
    /// skipped is summed up in one line; `details` lists it entry by entry.
    public func plainText(details: Bool = false) -> String {
        var lines: [String] = []
        lines.append("Conversion report")
        lines.append("  paragraphs: \(counts.paragraphs)")
        lines.append("  runs: \(counts.runs)")
        lines.append("  characters: \(counts.characters)")
        lines.append("  tables: \(counts.tables)")
        lines.append("  cells: \(counts.cells)")
        lines.append("  merged cells: \(counts.mergedCells)")
        lines.append("  pictures: \(counts.pictures)")
        lines.append("  memos: \(counts.memos)")
        lines.append("  highlights: \(counts.highlights)")
        if entries.isEmpty {
            lines.append("  no entries")
            return lines.joined(separator: "\n")
        }
        let notes = entries.filter { Self.readerNoteCodes.contains($0.code) }
        let shown = details ? entries : entries.filter { !Self.readerNoteCodes.contains($0.code) }
        for entry in shown.sorted(by: { $0.severity > $1.severity }) {
            let location = entry.path.map { "\(entry.part):\($0)" } ?? entry.part
            lines.append("  [\(entry.severity.rawValue)] \(entry.code) x\(entry.count) at \(location): \(entry.message)")
        }
        if !details, !notes.isEmpty {
            let total = notes.reduce(0) { $0 + $1.count }
            lines.append(
                "  \(notes.count) kinds of markup (\(total) in all) were skipped because this version does not read them, mostly editor settings."
            )
        }
        return lines.joined(separator: "\n")
    }
}
