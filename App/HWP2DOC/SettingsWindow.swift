// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The settings window. Section 11.
///
/// The window shows the remembered output choice with a button that clears
/// it, a button that asks to be the default application for the HWPX files,
/// the memo handling for the PDF, the font setup, the automatic update check
/// on or off, and the privacy: the notice again, the last payload that was
/// sent, the install id with a copy button, and a link to the privacy
/// document.
final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: PanelWindow?
    /// The line that shows the remembered output choice.
    private var choiceLabel: NSTextField?
    private let settings: SettingsStoring
    private let system: SystemActions
    private let onClose: () -> Void

    init(settings: SettingsStoring, system: SystemActions, onClose: @escaping () -> Void) {
        self.settings = settings
        self.system = system
        self.onClose = onClose
    }

    /// Brings the window that is already there to the front.
    func present() {
        window?.present()
    }

    /// Shows the window.
    func show() {
        let panel = PanelWindow(title: Text.settingsTitle, width: 560)
        window = panel
        panel.hold(self)
        // The window tells the app when it is closed, so the app knows
        // whether the settings window is open.
        panel.delegate = self

        // The remembered output choice.
        let remembered = settings.rememberedFormat()
        panel.addLabel(Text.settingsChoice, bold: true)
        choiceLabel = panel.addLabel(remembered?.rawValue.uppercased() ?? L10n.text("settings.noChoice"))
        let clear = panel.makeButton(Text.settingsClearChoice, target: self, action: #selector(clearChoice))
        panel.addButtons([clear])

        // The default application.
        let makeDefault = panel.makeButton(Text.settingsMakeDefault, target: self, action: #selector(makeDefault))
        panel.addButtons([makeDefault])

        // The memo handling.
        panel.addLabel(Text.settingsMemos, bold: true)
        let memos = NSPopUpButton(frame: .zero, pullsDown: false)
        memos.addItems(withTitles: [Text.memosOmit, Text.memosAppendix])
        memos.selectItem(at: settings.memoHandling() == .appendix ? 1 : 0)
        memos.setAccessibilityLabel(Text.settingsMemos)
        memos.target = self
        memos.action = #selector(memosChanged)
        panel.addRow(memos)

        // The font setup.
        panel.addLabel(Text.settingsFontSetup, bold: true)
        let fontSetup = panel.makeButton(Text.settingsFontSetup, target: self, action: #selector(runFontSetup))
        panel.addButtons([fontSetup])

        // The update check. The build decides whether the check is in the
        // app at all, so the box is off and cannot be turned on in a
        // build without the check.
        let updateCheck = NSButton(checkboxWithTitle: Text.settingsUpdateCheck, target: self, action: #selector(updateCheckChanged))
        updateCheck.state = settings.updateCheckEnabled() && AppConfiguration.current.updateCheckInBuild ? .on : .off
        updateCheck.setAccessibilityLabel(Text.settingsUpdateCheck)
        panel.addRow(updateCheck)

        // The privacy.
        panel.addLabel(Text.settingsPrivacy, bold: true)
        let showNotice = panel.makeButton(Text.settingsShowNotice, target: self, action: #selector(showNotice))
        let showPayload = panel.makeButton(Text.settingsShowPayload, target: self, action: #selector(showPayload))
        panel.addButtons([showNotice, showPayload])

        panel.addLabel(Text.settingsInstallID, bold: true)
        panel.addLabel(settings.installID())
        let copy = panel.makeButton(Text.settingsCopy, target: self, action: #selector(copyInstallID))
        panel.addButtons([copy])

        let document = panel.makeButton(Text.settingsPrivacyDocument, target: self, action: #selector(showPrivacyDocument))
        panel.addButtons([document])

        panel.present()
    }

    @objc private func clearChoice() {
        settings.setRememberedFormat(nil)
        // The line is updated in place. The window is not closed to show
        // the new state: closing it would quit the app, because the app
        // quits when its last window is closed and this window was the
        // last one.
        let text = L10n.text("settings.noChoice")
        choiceLabel?.stringValue = text
        choiceLabel?.setAccessibilityLabel(text)
    }

    @objc private func makeDefault() {
        // The system does not ask the user to confirm for an imported type,
        // because the app does not own the type. The app asks here, so the
        // default is never changed without the user saying so.
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = Text.settingsMakeDefault
        alert.informativeText = Text.settingsMakeDefaultNote
        alert.addButton(withTitle: Text.ok)
        alert.addButton(withTitle: Text.cancel)
        alert.alertStyle = .warning
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self else { return }
            let confirmed = response == .alertFirstButtonReturn
            guard DefaultApplicationRule.mayChange(confirmed: confirmed) else { return }
            // Both kinds of document, HWPX and binary HWP. The first
            // refusal of the system is the one the user is told about.
            var refusal: Error?
            for identifier in DocumentType.sources {
                if let failure = self.system.requestDefaultApplication(forTypeIdentifier: identifier), refusal == nil {
                    refusal = failure
                }
            }
            if let failure = refusal {
                let refused = NSAlert()
                refused.messageText = Text.settingsMakeDefaultFailed
                refused.informativeText = failure.localizedDescription
                refused.addButton(withTitle: Text.ok)
                refused.beginSheetModal(for: window) { _ in }
            }
        }
    }

    @objc private func memosChanged(_ sender: NSPopUpButton) {
        settings.setMemoHandling(sender.indexOfSelectedItem == 1 ? .appendix : .omit)
    }

    @objc private func updateCheckChanged(_ sender: NSButton) {
        settings.setUpdateCheckEnabled(sender.state == .on)
    }

    @objc private func runFontSetup() {
        let panel = FontSetupPanel()
        panel.show { install in
            if install {
                FontSetup.install(files: FontSetup.bundledFonts(in: Bundle.main))
            }
            self.settings.setFontSetupDone(true)
        }
    }

    @objc private func showNotice() {
        let panel = NoticePanel()
        panel.show { _ in }
    }

    @objc private func showPayload() {
        let panel = PanelWindow(title: Text.settingsShowPayload, width: 620)
        // The window holds this panel, or the panel is gone when this
        // method returns and the window goes with it.
        panel.hold(self)
        // The app sends nothing beyond the request of the update check, so
        // the payload of the update check is the whole payload.
        let text = NSTextField(labelWithString: L10n.text("settings.payload"))
        text.isSelectable = true
        text.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        text.setAccessibilityLabel(Text.settingsShowPayload)
        panel.addRow(text)
        panel.present()
    }

    @objc private func copyInstallID() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(settings.installID(), forType: .string)
    }

    @objc private func showPrivacyDocument() {
        // The document travels in the bundle. There is no fallback to a
        // folder of the disk: a missing document is a fault of the
        // build, and a button that opens nothing is worse than a
        // button that says nothing can be opened.
        guard let url = Bundle.main.url(forResource: "PRIVACY", withExtension: "md") else { return }
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try? system.open(url, with: nil)
    }

    /// The window was closed.
    ///
    /// The app quits after the last window is closed, unless the settings
    /// window is open. The app has to know when the settings window is
    /// gone.
    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}
