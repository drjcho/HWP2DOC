// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The applications that can open a DOCX file.
///
/// The specification: the capable applications are Microsoft Word,
/// Apple Pages, LibreOffice, Hancom Office and ONLYOFFICE, kept in a data
/// file. The list lives in `capable_handlers.json` next to this file, so
/// the data and the code are apart and the data can be read and checked on
/// its own.
public struct CapableHandlers: Equatable, Sendable {
    /// The bundle identifiers of the capable applications.
    public var bundleIdentifiers: [String]

    public init(bundleIdentifiers: [String]) {
        self.bundleIdentifiers = bundleIdentifiers
    }

    /// The list of the specification.
    public static let standard = CapableHandlers(bundleIdentifiers: [
        "com.microsoft.Word",
        "com.apple.iWork.Pages",
        "org.libreoffice.script",
        "com.hancom.office.hwp",
        "com.onlyoffice.desktopeditors"
    ])

    /// Whether the application with that bundle identifier can open a DOCX.
    public func isCapable(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return bundleIdentifiers.contains(bundleIdentifier)
    }

    /// Reads the list from JSON data.
    ///
    /// The file holds an object with a `bundleIdentifiers` array.
    public static func read(data: Data) throws -> CapableHandlers {
        struct Payload: Decodable {
            var bundleIdentifiers: [String]
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        return CapableHandlers(bundleIdentifiers: payload.bundleIdentifiers)
    }

    /// Reads the list from a file.
    public static func read(contentsOf url: URL) throws -> CapableHandlers {
        try read(data: Data(contentsOf: url))
    }
}

/// What the system says about the applications that can open a type.
///
/// The seam keeps the rule of section 11 testable without a window server:
/// the rule is about the answer of the system, not about the calls that
/// produce it.
public protocol HandlerQuerying {
    /// The application the system opens the type with, by bundle identifier.
    func defaultHandler(forTypeIdentifier typeIdentifier: String) -> String?
    /// Every application registered for the type, by bundle identifier, in
    /// the order of the system.
    func allHandlers(forTypeIdentifier typeIdentifier: String) -> [String]
}

/// The answer of the handler check.
///
/// Section 11, the capable handler check:
///
/// 1. the system is asked for the default application of the type;
/// 2. if the default is capable, the result is opened with it;
/// 3. if the default is TextEdit or anything not on the list, every
///    application registered for the type is looked through and the first
///    capable one is used;
/// 4. if none is capable, the file is not opened. The saved location and a
///    Reveal in Finder button are shown instead.
public enum HandlerChoice: Equatable, Sendable {
    /// Open the file with this application.
    case open(bundleIdentifier: String)
    /// Open the file with the default application of the system, whatever it
    /// is. This is the PDF case: PDF always has a handler.
    case openWithSystemDefault
    /// Do not open the file. The location is shown instead.
    case showLocationOnly

    /// Whether the file is opened at all.
    public var opensTheFile: Bool {
        switch self {
        case .open, .openWithSystemDefault: return true
        case .showLocationOnly: return false
        }
    }
}

/// The capable handler check of section 11.
public struct HandlerCheck {
    private let query: HandlerQuerying
    private let capable: CapableHandlers

    public init(query: HandlerQuerying, capable: CapableHandlers = .standard) {
        self.query = query
        self.capable = capable
    }

    /// The application the DOCX result is opened with.
    public func docxChoice() -> HandlerChoice {
        choice(forTypeIdentifier: DocumentType.docx)
    }

    /// The application the result of a type is opened with.
    ///
    /// The rule of section 11 is about the type of the result, so it is
    /// asked about a type here and the DOCX is the one the app writes. A
    /// type the system opens with TextEdit is a type whose default is not
    /// capable, and the rule then looks through the applications of the
    /// type.
    public func choice(forTypeIdentifier typeIdentifier: String) -> HandlerChoice {
        if let defaultHandler = query.defaultHandler(forTypeIdentifier: typeIdentifier),
           capable.isCapable(bundleIdentifier: defaultHandler) {
            return .open(bundleIdentifier: defaultHandler)
        }
        for handler in query.allHandlers(forTypeIdentifier: typeIdentifier) {
            if capable.isCapable(bundleIdentifier: handler) {
                return .open(bundleIdentifier: handler)
            }
        }
        return .showLocationOnly
    }

    /// The application the PDF result is opened with.
    ///
    /// PDF always has a handler, so the system default is used. The same
    /// "show the location only" rule applies when the system reports none.
    public func pdfChoice() -> HandlerChoice {
        if query.defaultHandler(forTypeIdentifier: DocumentType.pdf) != nil {
            return .openWithSystemDefault
        }
        return .showLocationOnly
    }

    /// The choice for a format.
    public func choice(for format: OutputFormat) -> HandlerChoice {
        switch format {
        case .docx: return docxChoice()
        case .pdf: return pdfChoice()
        // This app opens HWPX files itself, so opening the result would
        // convert it again; the location is shown instead.
        case .hwpx: return .showLocationOnly
        }
    }
}
