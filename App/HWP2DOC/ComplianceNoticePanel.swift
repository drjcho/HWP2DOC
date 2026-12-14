// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The license and privacy notice of the first launch. Section 12.
///
/// The panel shows the notice, the exact payload of this Mac, the choice
/// of the use and the two buttons. Nothing is sent before the panel is
/// answered: the app makes no network request of any kind until the user
/// has agreed.
///
/// The build without the compliance module shows the notice and the
/// choice of use, and it has no disclosure and sends nothing.
final class ComplianceNoticePanel: NSObject {
    private var window: PanelWindow?
    private var completion: ((ComplianceAnswer) -> Void)?
    private var chosenUse: DeclaredUse = .personal
    private var disclosure: NSButton?
    private var payloadView: NSTextView?
    private var licenseNote: NSTextField?
    private let payload: CompliancePayload

    /// Shows the panel.
    ///
    /// - Parameters:
    ///   - payload: the payload of this Mac, for the disclosure.
    ///   - completion: the answer of the user.
    init(
        payload: CompliancePayload,
        completion: @escaping (ComplianceAnswer) -> Void
    ) {
        self.payload = payload
        self.completion = completion
        super.init()
    }

    /// Shows the panel on the screen.
    func show() {
        let panel = PanelWindow(title: Text.complianceTitle, width: 620, kind: .firstLaunch)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.complianceTitle, bold: true)

        let body = NSTextView(frame: NSRect(x: 0, y: 0, width: 580, height: 150))
        body.isEditable = false
        body.isSelectable = true
        body.drawsBackground = false
        body.font = .systemFont(ofSize: NSFont.systemFontSize)
        body.string = Text.complianceBody
        body.setAccessibilityLabel(Text.complianceTitle)
        panel.addRow(body)

        if ComplianceSupport.enabled {
            addDisclosure(to: panel)
        }

        addChoice(to: panel)

        let agree = panel.makeButton(
            Text.complianceAgree,
            target: self,
            action: #selector(agreePressed)
        )
        let decline = panel.makeButton(
            Text.complianceDecline,
            target: self,
            action: #selector(declinePressed)
        )
        panel.addButtons([agree, decline])

        panel.present()
    }

    /// Adds the disclosure of the payload.
    ///
    /// The disclosure holds the real JSON payload of this Mac, so the user
    /// sees the exact object that will be sent. The line beside it says
    /// that the server also records the address of the request.
    private func addDisclosure(to panel: PanelWindow) {
        let button = NSButton(checkboxWithTitle: Text.complianceShowPayload, target: self, action: #selector(toggleDisclosure))
        disclosure = button
        button.setAccessibilityLabel(Text.complianceShowPayload)
        panel.addRow(button)

        let note = NSTextField(labelWithString: Text.complianceIPNote)
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.setAccessibilityLabel(Text.complianceIPNote)
        panel.addRow(note)

        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 580, height: 190))
        text.isEditable = false
        text.isSelectable = true
        text.drawsBackground = false
        text.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        text.string = payload.jsonText
        text.isHidden = true
        text.setAccessibilityLabel(Text.complianceShowPayload)
        payloadView = text
        panel.addRow(text)
    }

    /// Adds the three choices of the use.
    private func addChoice(to panel: PanelWindow) {
        panel.addLabel(Text.complianceChoiceLabel, bold: true)

        let personal = NSButton(radioButtonWithTitle: Text.complianceUsePersonal, target: self, action: #selector(choosePersonal))
        personal.state = .on
        personal.setAccessibilityLabel(Text.complianceUsePersonal)
        panel.addRow(personal)

        let organization = NSButton(radioButtonWithTitle: Text.complianceUseOrganization, target: self, action: #selector(chooseOrganization))
        organization.setAccessibilityLabel(Text.complianceUseOrganization)
        panel.addRow(organization)

        let license = NSButton(radioButtonWithTitle: Text.complianceUseLicense, target: self, action: #selector(chooseLicense))
        license.setAccessibilityLabel(Text.complianceUseLicense)
        panel.addRow(license)

        let note = NSTextField(labelWithString: Text.complianceLicenseNote)
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.isHidden = true
        note.setAccessibilityLabel(Text.complianceLicenseNote)
        licenseNote = note
        panel.addRow(note)
    }

    /// Shows or hides the payload.
    @objc private func toggleDisclosure() {
        let hidden = !(disclosure?.state == .on)
        payloadView?.isHidden = hidden
    }

    @objc private func choosePersonal() {
        chosenUse = .personal
        licenseNote?.isHidden = true
    }

    @objc private func chooseOrganization() {
        chosenUse = .noncommercialOrg
        licenseNote?.isHidden = true
    }

    @objc private func chooseLicense() {
        chosenUse = .licenseNeeded
        // The third choice shows how to ask for a license, and the app
        // still runs during the evaluation period.
        licenseNote?.isHidden = false
    }

    @objc private func agreePressed() {
        finish(agreed: true)
    }

    @objc private func declinePressed() {
        finish(agreed: false)
    }

    private func finish(agreed: Bool) {
        let handler = completion
        completion = nil
        window?.close()
        window = nil
        handler?(ComplianceAnswer(agreed: agreed, declaredUse: chosenUse))
    }
}
