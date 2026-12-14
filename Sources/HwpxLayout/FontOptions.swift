// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation
import HwpxKit

/// What the caller wants the fonts to be. Section 10.
///
/// The two modes are the two the tool offers on the command line:
///
/// - `resolved`: the names of the document are replaced by the faces that
///   exist on the Mac, and every substitution is reported as a warning;
/// - `original`: the names of the document are written untouched.
public struct FontOptions: Equatable, Sendable {
    /// The mode of the fonts.
    public enum Mode: String, Equatable, Sendable {
        case resolved
        case original
    }

    /// The mode of the fonts.
    public var mode: Mode
    /// A folder of extra font files, registered for the process of the
    /// caller only.
    public var fontFolder: URL?

    public init(mode: Mode = .resolved, fontFolder: URL? = nil) {
        self.mode = mode
        self.fontFolder = fontFolder
    }

    /// The resolver for the mode.
    ///
    /// The `original` mode has no resolver: the writer then writes the names
    /// of the document untouched. The `resolved` mode takes the fonts of the
    /// Mac and the fonts of the folder, and the substitution table of the
    /// package.
    ///
    /// - Throws: The error of the font folder, when it holds a file that is
    ///   not a font.
    public func resolver() throws -> FontResolver? {
        guard mode == .resolved else { return nil }
        let map = try FontMapReader.bundled()
        let faces = try SystemFontResolver.installedFonts(fontFolder: fontFolder)
        return FontResolver(map: map, installed: faces)
    }
}
