// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The things the app asks the system to do.
///
/// The seam keeps the rules of section 11 testable without a window server.
/// The rules are about what the app asks for, not about how the system
/// carries it out.
public protocol SystemActions {
    /// The application the system opens the type with, by bundle identifier.
    func defaultHandler(forTypeIdentifier typeIdentifier: String) -> String?
    /// Every application registered for the type, by bundle identifier, in
    /// the order of the system.
    func allHandlers(forTypeIdentifier typeIdentifier: String) -> [String]
    /// Opens the file with the given application.
    func open(_ url: URL, with bundleIdentifier: String?) throws
    /// Shows the file in the Finder.
    func revealInFinder(_ url: URL)
    /// Asks the system to make this app the default for the type. The system
    /// asks the user to confirm when the type needs it; the app asks in the
    /// settings window before it calls this, because the type of the app is
    /// imported and the system does not ask for an imported type.
    ///
    /// - Returns: the error of the system, when the change was refused.
    func requestDefaultApplication(forTypeIdentifier typeIdentifier: String) -> Error?
}

/// The system actions of the app, on the workspace of macOS.
public final class WorkspaceActions: HandlerQuerying, SystemActions {
    public init() {}

    public func defaultHandler(forTypeIdentifier typeIdentifier: String) -> String? {
        guard let app = NSWorkspaceBridge.defaultApplication(forTypeIdentifier: typeIdentifier) else {
            return nil
        }
        return Bundle(url: app)?.bundleIdentifier
    }

    public func allHandlers(forTypeIdentifier typeIdentifier: String) -> [String] {
        NSWorkspaceBridge.allApplications(forTypeIdentifier: typeIdentifier)
    }

    public func open(_ url: URL, with bundleIdentifier: String?) throws {
        try NSWorkspaceBridge.open(url, with: bundleIdentifier)
    }

    public func revealInFinder(_ url: URL) {
        NSWorkspaceBridge.revealInFinder(url)
    }

    public func requestDefaultApplication(forTypeIdentifier typeIdentifier: String) -> Error? {
        NSWorkspaceBridge.requestDefaultApplication(forTypeIdentifier: typeIdentifier)
    }
}
