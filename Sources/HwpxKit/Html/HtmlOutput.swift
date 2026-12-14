// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The result of writing a document to HTML. Section 8.
///
/// The counts are what the writer wrote, so the report can compare them with
/// the counts the reader produced.
public struct HtmlOutput: Equatable, Sendable {
    /// The HTML text.
    public var html: String
    /// The counts of what was written.
    public var counts: ConversionReport.Counts

    public init(html: String, counts: ConversionReport.Counts) {
        self.html = html
        self.counts = counts
    }
}
