// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The notice of a newer version. Section 11.
///
/// The notice has a button that opens the download page in the browser.
/// The app never downloads an update and never replaces itself.
final class UpdatePanel: NSObject {
    private var window: PanelWindow?

    /// Shows the notice.
    ///
    /// - Parameters:
    ///   - update: the version that is available.
    ///   - runningVersion: the version that is running.
    ///   - openPage: opens the download page.
    func show(update: AvailableUpdate, runningVersion: String, openPage: @escaping () -> Void) {
        let panel = PanelWindow(title: Text.updateTitle, width: 460, kind: .detail)
        window = panel
        panel.hold(self)

        panel.addLabel(
            Text.updateMessage(available: update.version, running: runningVersion),
            bold: true
        )

        let openButton = panel.makeButton(Text.updateOpenPage, target: self, action: #selector(openPressed))
        let laterButton = panel.makeButton(Text.updateLater, target: self, action: #selector(laterPressed))
        panel.addButtons([openButton, laterButton])

        self.openHandler = openPage

        panel.present()
    }

    private var openHandler: (() -> Void)?

    @objc private func openPressed() {
        openHandler?()
    }

    @objc private func laterPressed() {
        window?.close()
    }
}
