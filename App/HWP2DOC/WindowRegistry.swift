// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The windows of the app, and the rule of quitting.
///
/// The specification: the app quits after the last result panel is
/// closed, unless the settings window is open.
///
/// The rule cannot be left to macOS. The delegate of
/// `applicationShouldTerminateAfterLastWindowClosed` is asked when the
/// last window of any kind goes away, and the app has windows that are
/// not result panels: the notice and the font setup of the first launch,
/// and the choice window. The app quit in the middle of the first launch
/// because the last of those windows was closed.
///
/// The app therefore keeps the count of its own windows, and the count is
/// what the rule of quitting is built on.
final class WindowRegistry {
    /// The registry of the app.
    ///
    /// There is one registry, because the rule of quitting is a rule of
    /// the app and not of a window.
    static let shared = WindowRegistry()

    /// The windows the app has open.
    private var windows: [NSWindow] = []

    /// The result panels the app has open.
    ///
    /// Section 11: the app quits after the last result panel is closed.
    /// The other panels are not result panels, so closing one of them
    /// leaves the app running: a failed file and a cancelled password
    /// leave the app open for the next file.
    private var resultPanels: [NSWindow] = []

    /// Whether the app has shown a window at all.
    ///
    /// An app that was opened from the Dock with no document shows no
    /// window, so it stays: the user reaches the settings through the
    /// menu. An app that showed a window quits when its last window is
    /// closed.
    private var showedWindow = false

    /// The rule of quitting, asked every time a window goes away.
    ///
    /// The delegate of the app sets this when it starts. The rule is
    /// asked after the window is removed from the count, so the count is
    /// the count of the windows that are left.
    var onWindowClosed: (() -> Void)?

    /// The windows of the app that are open.
    var count: Int { windows.count }

    /// Adds a window to the count.
    ///
    /// The window is removed when it is closed, so the count is the count
    /// of the windows the user sees. A window that is already in the count
    /// is not added twice: the settings window is brought to the front
    /// again, and the count must stay the count of the windows.
    func add(_ window: NSWindow) {
        guard !windows.contains(where: { $0 === window }) else { return }
        windows.append(window)
        if let panel = window as? PanelWindow, panel.kind == .result {
            resultPanels.append(window)
        }
        showedWindow = true
        // The observer is held by a box, because the closure of the
        // observer cannot hold the observer itself.
        let box = ObserverBox()
        box.observer = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if let observer = box.observer {
                NotificationCenter.default.removeObserver(observer)
            }
            self.windows.removeAll { $0 === window }
            self.resultPanels.removeAll { $0 === window }
            // The kind of the window that went away is remembered before
            // the rule is asked, because the rule of section 11 is about
            // the result panel.
            self.noteClosed(window)
            // The rule of quitting is asked after the window is gone, so
            // the count is the count of the windows that are left.
            self.onWindowClosed?()
        }
    }

    /// Whether the app may quit.
    ///
    /// The app quits when its last window is gone, unless the settings
    /// window is open or the app still has work to do.
    ///
    /// - Parameters:
    ///   - settingsWindowIsOpen: whether the settings window is open.
    ///   - hasPendingWork: whether a file is waiting to be converted or a
    ///     conversion runs.
    /// - Returns: whether the app quits.
    func mayQuit(settingsWindowIsOpen: Bool, hasPendingWork: Bool) -> Bool {
        QuitRule.mayQuit(
            windowCount: windows.count,
            settingsWindowIsOpen: settingsWindowIsOpen,
            hasPendingWork: hasPendingWork,
            showedWindow: showedWindow,
            resultPanelWasClosed: lastClosedWindowWasAResultPanel
        )
    }

    /// Whether the window that went away last was a result panel.
    ///
    /// The rule of section 11 is about the result panel. The app quits
    /// after the last result panel is closed, so the flag says whether
    /// the last window to go away was one of those.
    private var lastClosedWindowWasAResultPanel = false

    /// Remembers what kind of window went away, and asks the rule.
    ///
    /// The rule is asked after the window is removed from the count, so
    /// the count is the count of the windows that are left.
    func noteClosed(_ window: NSWindow) {
        lastClosedWindowWasAResultPanel = (window as? PanelWindow)?.kind == .result
    }
}

/// The holder of an observer.
///
/// The closure of the observer cannot hold the observer itself, so the
/// observer is held by a box.
final class ObserverBox {
    var observer: NSObjectProtocol?
}
