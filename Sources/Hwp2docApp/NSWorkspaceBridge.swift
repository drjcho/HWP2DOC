// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

#if canImport(AppKit)
import AppKit
import UniformTypeIdentifiers

/// The calls the app makes into the workspace of macOS.
///
/// The calls live in one file, so the parts of the app that hold a rule can
/// be tested without a window server, and the calls themselves can be read
/// in one place.
public enum NSWorkspaceBridge {
    /// The application the system opens the type with.
    ///
    /// The system is asked with the type itself, so the answer does not
    /// depend on a file that happens to be there.
    public static func defaultApplication(forTypeIdentifier typeIdentifier: String) -> URL? {
        guard let type = UTType(typeIdentifier) else { return nil }
        return NSWorkspace.shared.urlForApplication(toOpen: type)
    }

    /// Every application registered for the type, by bundle identifier.
    ///
    /// The order is the order of the system. The first capable one is used,
    /// so the order matters.
    public static func allApplications(forTypeIdentifier typeIdentifier: String) -> [String] {
        guard let type = UTType(typeIdentifier) else { return [] }
        var identifiers: [String] = []
        for application in NSWorkspace.shared.urlsForApplications(toOpen: type) {
            if let bundle = Bundle(url: application), let identifier = bundle.bundleIdentifier {
                identifiers.append(identifier)
            }
        }
        return identifiers
    }

    /// Opens the file with the application, or with the default one.
    public static func open(_ url: URL, with bundleIdentifier: String?) throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let semaphore = DispatchSemaphore(value: 0)
        var failure: Error?
        if let bundleIdentifier {
            guard let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
                throw OpenError.applicationNotFound(bundleIdentifier)
            }
            NSWorkspace.shared.open([url], withApplicationAt: application, configuration: configuration) { _, error in
                failure = error
                semaphore.signal()
            }
        } else {
            NSWorkspace.shared.open(url, configuration: configuration) { _, error in
                failure = error
                semaphore.signal()
            }
        }
        semaphore.wait()
        if let failure { throw failure }
    }

    /// Shows the file in the Finder.
    public static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Asks the system to make this app the default for the type.
    ///
    /// macOS shows a confirmation to the user when the type needs it. The
    /// type of the app is imported, because the app does not own the
    /// format, so the system does not ask for it: the app asks in the
    /// settings window before it calls this.
    ///
    /// - Returns: the error of the system, when the change was refused.
    public static func requestDefaultApplication(forTypeIdentifier typeIdentifier: String) -> Error? {
        guard let type = UTType(typeIdentifier),
              let application = Bundle.main.bundleURL as URL? else { return nil }
        let semaphore = DispatchSemaphore(value: 0)
        var failure: Error?
        NSWorkspace.shared.setDefaultApplication(at: application, toOpen: type) { error in
            failure = error
            semaphore.signal()
        }
        semaphore.wait()
        return failure
    }
}

/// The failures of opening a file.
public enum OpenError: Error, Equatable, Sendable {
    /// The application with that bundle identifier is not on the Mac.
    case applicationNotFound(String)
}
#endif
