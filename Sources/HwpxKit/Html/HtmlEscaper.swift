// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// Escapes text for HTML body content. Section 8.
///
/// The input document is untrusted, so every piece of document text goes
/// through here before it reaches the output.
public enum HtmlEscaper {
    /// The five characters that must be escaped in text nodes.
    private static let replacements: [(Character, String)] = [
        ("&", "&amp;"),
        ("<", "&lt;"),
        (">", "&gt;"),
        ("\"", "&quot;"),
        ("'", "&#39;"),
    ]

    /// Escapes the five HTML special characters.
    public static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for character in text {
            if let replacement = replacements.first(where: { $0.0 == character }) {
                out += replacement.1
            } else {
                out.append(character)
            }
        }
        return out
    }

    /// Escapes the text of an attribute value.
    ///
    /// The same rules apply, and the value is always quoted by the caller.
    public static func attribute(_ text: String) -> String {
        escape(text)
    }
}
