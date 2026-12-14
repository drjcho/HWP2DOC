// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The rule of quitting.
///
/// The app quits after the last result panel is closed, unless the
/// settings window is open.
///
/// The rule cannot be left to macOS. macOS asks the delegate of the app
/// when the last window of any kind goes away, and the app has windows
/// that are not result panels: the notice and the font setup of the first
/// launch, and the choice window. The app quit in the middle of the
/// first launch because one of those was the last window, so the rule
/// counts the windows of the app itself.
///
/// The rule is in the library, so it is tested without a screen.
public enum QuitRule {
    /// Whether the app may quit.
    ///
    /// - Parameters:
    ///   - windowCount: the number of windows the app has open.
    ///   - settingsWindowIsOpen: whether the settings window is open.
    ///   - hasPendingWork: whether a file is waiting to be converted, a
    ///     conversion runs, or the first launch sequence runs.
    ///   - showedWindow: whether the app has shown a window at all. An app
    ///     that was opened from the Dock with no document shows no window,
    ///     so it stays: the user reaches the settings through the menu. An
    ///     app that showed a window quits when its last window is closed,
    ///     and that window is the last result panel, the last failure
    ///     panel or the last password prompt.
    ///   - resultPanelWasClosed: whether the window that went away last
    ///     was a result panel. Section 11: the app quits after the last
    ///     result panel is closed. The other panels are not result panels:
    ///     a failed file and a cancelled password leave the app open for
    ///     the next file.
    /// - Returns: whether the app quits.
    public static func mayQuit(
        windowCount: Int,
        settingsWindowIsOpen: Bool,
        hasPendingWork: Bool,
        showedWindow: Bool = true,
        resultPanelWasClosed: Bool = true
    ) -> Bool {
        windowCount == 0
            && !settingsWindowIsOpen
            && !hasPendingWork
            && showedWindow
            && resultPanelWasClosed
    }
}
