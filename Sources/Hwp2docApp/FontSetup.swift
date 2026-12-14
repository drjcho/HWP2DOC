// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The font setup of the first launch. Section 11.
///
/// The panel offers one checkbox, on by default: install the bundled fonts
/// into the user font folder so DOCX files display correctly in Word and
/// Pages. A Skip button leaves the system untouched. The app downloads no
/// fonts: the files are in the bundle.
public struct FontSetup {
    /// The names of the bundled font files.
    public static let bundledFontNames = [
        "NanumGothic.ttf",
        "NanumGothicBold.ttf",
        "NanumMyeongjo.ttf",
        "NanumMyeongjoBold.ttf"
    ]

    /// The folder the fonts are installed into.
    ///
    /// This is the folder of the user, not the system folder. The app never
    /// writes to `/Library/Fonts`.
    public static var userFontFolder: URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return library.appendingPathComponent("Fonts", isDirectory: true)
    }

    /// The result of a font setup run.
    public struct Outcome: Equatable, Sendable {
        /// The fonts that were installed.
        public var installed: [String]
        /// The fonts that were already there.
        public var alreadyPresent: [String]
        /// The reason the setup could not run, when it could not.
        public var failure: String?

        public init(installed: [String] = [], alreadyPresent: [String] = [], failure: String? = nil) {
            self.installed = installed
            self.alreadyPresent = alreadyPresent
            self.failure = failure
        }
    }

    /// Installs the bundled fonts into the user font folder.
    ///
    /// - Parameters:
    ///   - bundle: the bundle the fonts are in. The tests pass a folder of
    ///     their own, so the real user font folder is never touched.
    ///   - folder: the folder the fonts go into.
    /// - Returns: what was installed and what was already there.
    public static func install(
        bundledIn bundle: URL,
        into folder: URL = FontSetup.userFontFolder
    ) -> Outcome {
        var installed: [String] = []
        var alreadyPresent: [String] = []
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return Outcome(failure: "the font folder could not be made: \(error.localizedDescription)")
        }
        for name in bundledFontNames {
            let source = bundle.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            let destination = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: destination.path) {
                alreadyPresent.append(name)
                continue
            }
            do {
                try FileManager.default.copyItem(at: source, to: destination)
                installed.append(name)
            } catch {
                return Outcome(
                    installed: installed,
                    alreadyPresent: alreadyPresent,
                    failure: "the font \(name) could not be copied: \(error.localizedDescription)"
                )
            }
        }
        return Outcome(installed: installed, alreadyPresent: alreadyPresent)
    }

    /// Installs the given font files into the user font folder.
    ///
    /// The app bundle holds the fonts in `Contents/Resources`, so the files
    /// are named there and the folder of the bundle is not needed.
    ///
    /// - Parameters:
    ///   - files: the font files.
    ///   - folder: the folder the fonts go into.
    /// - Returns: what was installed and what was already there.
    public static func install(
        files: [URL],
        into folder: URL = FontSetup.userFontFolder
    ) -> Outcome {
        var installed: [String] = []
        var alreadyPresent: [String] = []
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return Outcome(failure: "the font folder could not be made: \(error.localizedDescription)")
        }
        for file in files {
            let name = file.lastPathComponent
            let destination = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: destination.path) {
                alreadyPresent.append(name)
                continue
            }
            do {
                try FileManager.default.copyItem(at: file, to: destination)
                installed.append(name)
            } catch {
                return Outcome(
                    installed: installed,
                    alreadyPresent: alreadyPresent,
                    failure: "the font \(name) could not be copied: \(error.localizedDescription)"
                )
            }
        }
        return Outcome(installed: installed, alreadyPresent: alreadyPresent)
    }

    /// The fonts that are in the bundle of the app.
    ///
    /// The app bundle holds the fonts in `Contents/Resources`, in the folder
    /// the resources build phase copies them into.
    public static func bundledFontFolder(in appBundle: Bundle) -> URL {
        if let url = appBundle.url(forResource: "Fonts", withExtension: nil) {
            return url
        }
        return appBundle.bundleURL.appendingPathComponent("Contents/Resources/Fonts")
    }

    /// The fonts that are in the bundle of the app.
    ///
    /// The app bundle holds the fonts in `Contents/Resources`, so the files
    /// are read from there.
    public static func bundledFonts(in appBundle: Bundle) -> [URL] {
        let folder = appBundle.bundleURL.appendingPathComponent("Contents/Resources")
        return bundledFontNames
            .map { folder.appendingPathComponent($0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}
