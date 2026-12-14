// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The substitution table of section 10.
///
/// The table is data, so a new font name is added by editing
/// `Sources/HwpxKit/Resources/fontmap.json` and not by changing code. The
/// table holds three things: the families, each with the font names that may
/// stand for it; the map, which names the family and the weight of a font
/// name; and the fallback, which names the family of a `hh:typeInfo`
/// `familyType`.
public struct FontMap: Equatable, Sendable {
    /// The weight a font name asks for.
    public enum Weight: String, Codable, Equatable, Sendable {
        case regular
        case bold
    }

    /// One row of the map: the font names it matches, and what they become.
    public struct Entry: Codable, Equatable, Sendable {
        /// The font names this row matches.
        public var match: [String]
        /// The family the names belong to.
        public var family: String
        /// The weight the names ask for.
        public var weight: Weight

        public init(match: [String], family: String, weight: Weight) {
            self.match = match
            self.family = family
            self.weight = weight
        }
    }

    /// The version of the table format.
    public var version: Int
    /// The font names of each family, in the order they are preferred.
    public var families: [String: [String]]
    /// The rows of the map.
    public var map: [Entry]
    /// The family of each `hh:typeInfo` `familyType`.
    public var fallback: [String: String]

    public init(
        version: Int = 1,
        families: [String: [String]] = [:],
        map: [Entry] = [],
        fallback: [String: String] = [:]
    ) {
        self.version = version
        self.families = families
        self.map = map
        self.fallback = fallback
    }

    /// The row of the map that names a font.
    public func entry(for fontName: String) -> Entry? {
        map.first { $0.match.contains(fontName) }
    }

    /// The family a `familyType` falls back to.
    ///
    /// Section 10, rule 3: the `familyType` of the font's `hh:typeInfo` names
    /// a family through the fallback table. An unknown type falls back to the
    /// `default` family.
    public func family(forFamilyType familyType: String?) -> String? {
        guard let familyType, !familyType.isEmpty else { return fallback["default"] }
        if let family = fallback[familyType] { return family }
        return fallback["default"]
    }

    /// The names of the table, in the order they are matched.
    public var matchedNames: [String] {
        map.flatMap { $0.match }
    }
}

/// Reads the substitution table.
///
/// The table is plain JSON, so a new name is a new row and the code does not
/// change. The reader knows nothing about the fonts of the Mac: it only
/// reads the data.
public enum FontMapReader {
    /// The error the reader gives when the table is not usable.
    public enum ReadError: Error, Equatable, Sendable {
        /// The data is not JSON.
        case malformed(String)
        /// The data has no family for a row of the map.
        case unknownFamily(String)
    }

    /// Reads the table from data.
    public static func read(data: Data) throws -> FontMap {
        let decoder = JSONDecoder()
        let raw: Raw
        do {
            raw = try decoder.decode(Raw.self, from: data)
        } catch {
            throw ReadError.malformed(String(describing: error))
        }
        for row in raw.map where raw.families[row.family] == nil {
            throw ReadError.unknownFamily(row.family)
        }
        return FontMap(
            version: raw.version,
            families: raw.families,
            map: raw.map,
            fallback: raw.fallback
        )
    }

    /// Reads the table from a file.
    public static func read(contentsOf url: URL) throws -> FontMap {
        try read(data: Data(contentsOf: url))
    }

    /// The table that ships with the package.
    ///
    /// The resource is the table of the repository, so the tool and the
    /// application use the same table without a second copy.
    public static func bundled() throws -> FontMap {
        guard let url = Bundle.module.url(forResource: "fontmap", withExtension: "json") else {
            throw ReadError.malformed("the bundled fontmap.json was not found")
        }
        return try read(contentsOf: url)
    }

    /// The JSON as it is written on disk.
    private struct Raw: Decodable {
        let version: Int
        let families: [String: [String]]
        let map: [FontMap.Entry]
        let fallback: [String: String]
    }
}
