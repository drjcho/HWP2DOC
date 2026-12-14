// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// A font face that is available for the conversion.
///
/// The resolver never asks the Mac which fonts are installed. It is given the
/// faces, so the same rules run in a test, in the command line tool and in
/// the application.
public struct InstalledFont: Equatable, Sendable {
    /// The name of the face, as the font calls itself.
    public var name: String
    /// The weight of the face.
    public var weight: FontMap.Weight

    public init(name: String, weight: FontMap.Weight) {
        self.name = name
        self.weight = weight
    }
}

/// What the resolver decided for one font name of the document.
public struct FontResolution: Equatable, Sendable {
    /// The name of the face to write.
    public var resolvedName: String
    /// The weight of the face to write.
    public var resolvedWeight: FontMap.Weight
    /// The name the document asked for.
    public var requestedName: String
    /// The weight the document asked for.
    public var requestedWeight: FontMap.Weight
    /// Whether the face is the one the document named.
    public var isExact: Bool
    /// The rule that produced the answer.
    public var rule: Rule

    /// The rules of section 10, in the order they are tried.
    public enum Rule: String, Equatable, Sendable {
        /// The exact font named in the document is installed.
        case exact
        /// The family of the map entry supplied the face.
        case family
        /// The `familyType` of the font supplied the face.
        case familyType
    }

    public init(
        resolvedName: String,
        resolvedWeight: FontMap.Weight,
        requestedName: String,
        requestedWeight: FontMap.Weight,
        isExact: Bool,
        rule: Rule
    ) {
        self.resolvedName = resolvedName
        self.resolvedWeight = resolvedWeight
        self.requestedName = requestedName
        self.requestedWeight = requestedWeight
        self.isExact = isExact
        self.rule = rule
    }
}

/// A font the resolver could not place.
public struct FontFailure: Error, Equatable, Sendable {
    /// The name the document asked for.
    public var requestedName: String
    /// The weight the document asked for.
    public var requestedWeight: FontMap.Weight
    /// Why the name could not be placed.
    public var reason: Reason

    /// The reasons a font cannot be placed.
    public enum Reason: String, Equatable, Sendable {
        /// The name is in no row of the map and no family has it.
        case unknownName
        /// The name is in the map, but no face of its family is installed.
        case noInstalledFace
    }

    public init(requestedName: String, requestedWeight: FontMap.Weight, reason: Reason) {
        self.requestedName = requestedName
        self.requestedWeight = requestedWeight
        self.reason = reason
    }
}

/// The font resolver of section 10.
///
/// The resolver is a value the caller hands over. `HwpxKit` never queries the
/// Mac for its fonts: the platform seam is `SystemFontResolver` in
/// `HwpxLayout`, which answers with the faces of Core Text and the bundled
/// fonts.
public struct FontResolver: Sendable {
    /// The substitution table.
    public let map: FontMap
    /// The faces that are available.
    public let installed: [InstalledFont]

    public init(map: FontMap, installed: [InstalledFont]) {
        self.map = map
        self.installed = installed
    }

    /// The names that were substituted, so the report holds one entry per
    /// distinct font name.
    ///
    /// The rule of section 10: one `warning` entry per distinct font name
    /// that was substituted, no matter how often the document used it.
    public private(set) var substitutedNames: Set<String> = []

    /// The faces that were substituted, one entry per name.
    public private(set) var substitutions: [FontSubstitution] = []

    /// A substitution the resolver made.
    public struct FontSubstitution: Equatable, Sendable {
        /// The name the document asked for.
        public var requestedName: String
        /// The name that was written instead.
        public var resolvedName: String
        /// The weight that was written.
        public var resolvedWeight: FontMap.Weight
        /// The rule that produced the answer.
        public var rule: FontResolution.Rule

        public init(
            requestedName: String,
            resolvedName: String,
            resolvedWeight: FontMap.Weight,
            rule: FontResolution.Rule
        ) {
            self.requestedName = requestedName
            self.resolvedName = resolvedName
            self.resolvedWeight = resolvedWeight
            self.rule = rule
        }
    }

    /// The face of a name, in a weight.
    public func face(named name: String, weight: FontMap.Weight) -> InstalledFont? {
        installed.first { $0.name == name && $0.weight == weight }
    }

    /// Whether a name is installed in a weight.
    public func isInstalled(_ name: String, weight: FontMap.Weight) -> Bool {
        face(named: name, weight: weight) != nil
    }

    /// Resolves one font name of the document.
    ///
    /// The rules of section 10, in order:
    ///
    /// 1. the exact font named in the document, when it is installed in the
    ///    weight the document asks for;
    /// 2. else the face Microsoft Word carries for the name or its family,
    ///    when Word is installed (Batang, Dotum, Gulim and the others);
    /// 3. else the family of the map entry, and the first face of that family
    ///    that is installed in the requested weight. When the family has no
    ///    face in that weight, the regular face is used and a warning says so;
    /// 4. else the `familyType` of the font's `hh:typeInfo`, through the
    ///    fallback table.
    ///
    /// - Parameters:
    ///   - name: the font name of the document.
    ///   - weight: the weight the document asks for.
    ///   - familyType: the `familyType` of the font's `hh:typeInfo`, when the
    ///     document has one.
    /// - Returns: the face to write, or the failure that stopped it.
    public mutating func resolve(
        name: String,
        weight: FontMap.Weight,
        familyType: String? = nil
    ) -> Result<FontResolution, FontFailure> {
        // Rule 1: the exact font, in the weight the document asks for.
        if isInstalled(name, weight: weight) {
            return .success(
                FontResolution(
                    resolvedName: name,
                    resolvedWeight: weight,
                    requestedName: name,
                    requestedWeight: weight,
                    isExact: true,
                    rule: .exact
                )
            )
        }

        // Rule 2: the face of Microsoft Word for the name, when Word is
        // installed. Word carries the Korean fonts of Windows on every
        // platform, so the reader of the file has the face the writer
        // measured the lines with.
        let wordFamily = map.entry(for: name)?.family ?? map.family(forFamilyType: familyType)
        // Word draws the bold of a face that has none, so the weight asked
        // for is kept.
        if let face = DocxFontMetrics.wordFace(for: name, family: wordFamily),
           isInstalled(face, weight: weight) || isInstalled(face, weight: .regular) {
            let answer = InstalledFont(name: face, weight: weight)
            return .success(record(name: name, weight: weight, face: answer, rule: .family))
        }

        // Rule 3: the family of the map entry.
        if let entry = map.entry(for: name), let family = map.families[entry.family] {
            if let answer = firstInstalled(in: family, weight: weight) {
                return .success(record(name: name, weight: weight, face: answer, rule: .family))
            }
        }

        // Rule 4: the familyType of the font, through the fallback table.
        if let familyName = map.family(forFamilyType: familyType),
           let family = map.families[familyName],
           let answer = firstInstalled(in: family, weight: weight) {
            return .success(record(name: name, weight: weight, face: answer, rule: .familyType))
        }

        // Nothing places the name.
        let reason: FontFailure.Reason = map.entry(for: name) == nil ? .unknownName : .noInstalledFace
        substitutedNames.insert(name)
        return .failure(
            FontFailure(requestedName: name, requestedWeight: weight, reason: reason)
        )
    }

    /// The first face of a family that is installed in a weight.
    ///
    /// When the family has no face in the weight, the regular face is used
    /// and the caller says so in the report.
    private func firstInstalled(in family: [String], weight: FontMap.Weight) -> InstalledFont? {
        for candidate in family where isInstalled(candidate, weight: weight) {
            return InstalledFont(name: candidate, weight: weight)
        }
        if weight == .bold {
            for candidate in family where isInstalled(candidate, weight: .regular) {
                return InstalledFont(name: candidate, weight: .regular)
            }
        }
        return nil
    }

    /// Records a substitution, once per distinct font name.
    private mutating func record(
        name: String,
        weight: FontMap.Weight,
        face: InstalledFont,
        rule: FontResolution.Rule
    ) -> FontResolution {
        if substitutedNames.insert(name).inserted {
            substitutions.append(
                FontSubstitution(
                    requestedName: name,
                    resolvedName: face.name,
                    resolvedWeight: face.weight,
                    rule: rule
                )
            )
        }
        return FontResolution(
            resolvedName: face.name,
            resolvedWeight: face.weight,
            requestedName: name,
            requestedWeight: weight,
            isExact: false,
            rule: rule
        )
    }
}
