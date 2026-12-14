// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import CoreText
import Foundation
import HwpxKit

/// The fonts of the Mac, and the bundled fonts beside them. Section 10.
///
/// The resolver is the platform seam of the fonts: `HwpxKit` never asks the
/// Mac which fonts are installed, so the application and the command line
/// tool both build the resolver here and hand it over.
///
/// Nothing here installs a font into `~/Library/Fonts` and nothing changes a
/// setting of the Mac. The bundled fonts are registered for the process of
/// the caller only, so a conversion leaves the Mac as it found it.
public enum SystemFontResolver {
    /// The error the resolver gives.
    public enum ResolverError: Error, Equatable, Sendable {
        /// A file of the folder is not a font Core Text can read.
        case notAFont(String)
        /// The folder of fonts does not exist.
        case noSuchFolder(String)
    }

    /// The faces that are installed on the Mac, with the bundled fonts beside
    /// them.
    ///
    /// - Parameters:
    ///   - fontFolder: a folder of font files to register for this process.
    /// - Returns: the faces of the Mac and of the folder.
    public static func installedFonts(fontFolder: URL? = nil) throws -> [InstalledFont] {
        if let fontFolder {
            try register(folder: fontFolder)
        }
        var result = faces()
        let known = Set(result.map { "\($0.name)|\($0.weight.rawValue)" })
        result += cachedWordFaces.filter { !known.contains("\($0.name)|\($0.weight.rawValue)") }
        return result
    }

    /// The folders where Microsoft Word on the Mac keeps the fonts it
    /// carries for every user: among them the Korean fonts of Windows
    /// (Batang, Gulim, Dotum, Gungsuh and their fixed width faces).
    public static let wordFontFolders = [
        URL(fileURLWithPath: "/Applications/Microsoft Word.app/Contents/Resources/DFonts"),
    ]

    /// The files of the Korean faces Word carries. Word keeps hundreds of
    /// fonts in its folder; only these are read.
    static let wordFontFiles: Set<String> = ["batang.ttc", "gulim.ttc", "malgun.ttf", "malgunbd.ttf"]

    /// The faces of Word, read once for the process.
    static let cachedWordFaces: [InstalledFont] = wordFaces()

    /// The faces Microsoft Word carries, when Word is installed.
    ///
    /// The fonts are only read, never registered or copied: Word shows them
    /// to the reader of the file, so a file that names them opens in Word
    /// with the face the writer measured.
    public static func wordFaces(folders: [URL] = wordFontFolders) -> [InstalledFont] {
        var result: [InstalledFont] = []
        var seen = Set<String>()
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            )) ?? []
            for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard wordFontFiles.contains(file.lastPathComponent.lowercased()),
                      let descriptors = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor]
                else { continue }
                for descriptor in descriptors {
                    let family = CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String ?? ""
                    guard !family.isEmpty else { continue }
                    let weight = weight(of: descriptor)
                    guard seen.insert("\(family)|\(weight.rawValue)").inserted else { continue }
                    result.append(InstalledFont(name: family, weight: weight))
                }
            }
        }
        return result
    }

    /// Registers the font files of a folder for the process of the caller.
    ///
    /// The files are not copied anywhere and nothing is installed: Core Text
    /// holds them until the process ends.
    ///
    /// - Parameter folder: the folder of font files.
    public static func register(folder: URL) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) else {
            throw ResolverError.noSuchFolder(folder.path)
        }
        guard isDirectory.boolValue else {
            throw ResolverError.notAFont(folder.path)
        }
        let contents = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for file in contents.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard ["ttf", "otf", "ttc", "dfont"].contains(file.pathExtension.lowercased()) else { continue }
            var error: Unmanaged<CFError>?
            let ok = CTFontManagerRegisterFontsForURL(file as CFURL, .process, &error)
            if !ok {
                // A font that is already registered is not an error: the
                // process keeps the face it had.
                var code: CFIndex = 0
                if let error = error?.takeUnretainedValue() {
                    code = CFErrorGetCode(error)
                }
                if code != 105 { throw ResolverError.notAFont(file.path) }
            }
        }
    }

    /// The faces that Core Text knows, with their weights.
    ///
    /// The name of a face is the name of its family, the way the font calls
    /// itself, and the weight comes from the traits of the face: a weight of
    /// zero is the regular face and a weight of three tenths or more is the
    /// bold face. The name in the file is the name Word matches, so a
    /// document written with it opens with the face the user sees.
    public static func faces() -> [InstalledFont] {
        guard let urls = CTFontManagerCopyAvailableFontURLs() as? [URL] else { return [] }
        var result: [InstalledFont] = []
        var seen = Set<String>()
        for url in urls {
            guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else {
                continue
            }
            for descriptor in descriptors {
                let family = CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String ?? ""
                guard !family.isEmpty else { continue }
                let weight = weight(of: descriptor)
                let key = "\(family)|\(weight.rawValue)"
                guard seen.insert(key).inserted else { continue }
                result.append(InstalledFont(name: family, weight: weight))
            }
        }
        return result
    }

    /// The faces that Core Text knows, taken only from the given folders.
    ///
    /// The Mac of a user carries more fonts than the Mac of a clean install:
    /// the downloadable assets of Apple and the fonts of `~/Library/Fonts`
    /// are not there on a Mac that has never added a font. The faces are
    /// taken from the folder their file lies in, so a caller can ask for the
    /// fonts of a clean Mac and leave out the fonts a user added.
    ///
    /// - Parameter roots: the folders the fonts of the faces must lie in.
    ///   A face whose file lies elsewhere is left out.
    /// - Returns: the faces of the folders.
    public static func faces(from roots: [URL]) -> [InstalledFont] {
        guard let urls = CTFontManagerCopyAvailableFontURLs() as? [URL] else { return [] }
        let paths = roots.map { $0.standardizedFileURL.path }
        var result: [InstalledFont] = []
        var seen = Set<String>()
        for url in urls {
            let path = url.standardizedFileURL.path
            guard paths.contains(where: { path.hasPrefix($0) }) else { continue }
            guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else {
                continue
            }
            for descriptor in descriptors {
                let family = CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String ?? ""
                guard !family.isEmpty else { continue }
                let weight = weight(of: descriptor)
                let key = "\(family)|\(weight.rawValue)"
                guard seen.insert(key).inserted else { continue }
                result.append(InstalledFont(name: family, weight: weight))
            }
        }
        return result
    }

    /// The weight of a face, from its traits.
    ///
    /// The traits of Core Text carry the weight of the face as a number
    /// between zero and one: zero is the regular face and one is the
    /// blackest. A face of a weight of three tenths or more is the bold
    /// face of its family.
    static func weight(of descriptor: CTFontDescriptor) -> FontMap.Weight {
        let traits = CTFontDescriptorCopyAttribute(descriptor, kCTFontTraitsAttribute) as? [CFString: Any] ?? [:]
        let value = traits[kCTFontWeightTrait] as? Double ?? 0
        return value >= 0.3 ? .bold : .regular
    }
}
