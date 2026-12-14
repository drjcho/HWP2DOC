// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The license and privacy notice of the first launch. Section 11.
///
/// The notice is shown before any conversion and before any network request
/// of any kind. The app makes no network request until the notice is
/// answered.
final class NoticePanel: NSObject {
    private var window: PanelWindow?
    private var completion: ((Bool) -> Void)?

    /// Shows the notice.
    func show(completion: @escaping (Bool) -> Void) {
        self.completion = completion
        let panel = PanelWindow(title: Text.noticeTitle, width: 560, kind: .firstLaunch)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.noticeTitle, bold: true)

        let body = NSTextView(frame: NSRect(x: 0, y: 0, width: 520, height: 260))
        body.isEditable = false
        body.drawsBackground = false
        body.font = .systemFont(ofSize: NSFont.systemFontSize)
        body.string = noticeBody()
        body.setAccessibilityLabel(Text.noticeTitle)
        panel.addRow(body)

        let accept = panel.makeButton(Text.noticeAccept, target: self, action: #selector(acceptPressed))
        let refuse = panel.makeButton(Text.noticeRefuse, target: self, action: #selector(refusePressed))
        panel.addButtons([accept, refuse])

        panel.present()
    }

    /// The text of the notice.
    ///
    /// The text names what the app sends and what it does not send, so the
    /// user can answer the question with facts.
    private func noticeBody() -> String {
        L10n.text("notice.body")
    }

    @objc private func acceptPressed() {
        finish(true)
    }

    @objc private func refusePressed() {
        finish(false)
    }

    private func finish(_ accepted: Bool) {
        let handler = completion
        completion = nil
        window?.close()
        window = nil
        handler?(accepted)
    }
}

/// The font setup of the first launch. Section 11.
///
/// The panel has one checkbox, on by default: install the bundled fonts
/// into the user font folder. The Skip button leaves the system untouched.
/// The app downloads no fonts: the files are in the bundle.
final class FontSetupPanel: NSObject {
    private var window: PanelWindow?
    private var completion: ((Bool) -> Void)?
    private var checkbox: NSButton!

    /// Shows the panel.
    func show(completion: @escaping (Bool) -> Void) {
        self.completion = completion
        let panel = PanelWindow(title: Text.fontSetupTitle, kind: .firstLaunch)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.fontSetupTitle, bold: true)

        checkbox = NSButton(checkboxWithTitle: Text.fontSetupInstall, target: nil, action: nil)
        checkbox.state = .on
        checkbox.setAccessibilityLabel(Text.fontSetupInstall)
        panel.addRow(checkbox)

        let install = panel.makeButton(Text.ok, target: self, action: #selector(installPressed))
        let skip = panel.makeButton(Text.skip, target: self, action: #selector(skipPressed))
        panel.addButtons([install, skip])

        panel.present()
    }

    @objc private func installPressed() {
        finish(checkbox.state == .on)
    }

    @objc private func skipPressed() {
        finish(false)
    }

    private func finish(_ install: Bool) {
        let handler = completion
        completion = nil
        window?.close()
        window = nil
        handler?(install)
    }
}
