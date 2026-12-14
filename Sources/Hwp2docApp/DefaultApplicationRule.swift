// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The rule of the default application. Section 11.
///
/// The app does not own the format, so the type of the document is an
/// imported type. The system does not ask the user to confirm a change of
/// the handler of an imported type, so the app asks in the settings window
/// before it changes anything. The default is never changed without the
/// user saying so.
public enum DefaultApplicationRule {
    /// Whether the app may change the default application.
    ///
    /// - Parameter confirmed: whether the user said yes in the
    ///   confirmation of the app.
    public static func mayChange(confirmed: Bool) -> Bool {
        confirmed
    }
}
