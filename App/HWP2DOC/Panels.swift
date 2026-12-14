// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The panel that shows the conversion running. Section 11.
///
/// The conversion runs on a background task, so the window shows a progress
/// indicator and a Cancel button. The interface never blocks.
final class ProgressPanel: NSObject {
    private var window: PanelWindow?
    private var cancel: (() -> Void)?

    /// Shows the panel.
    func show(fileName: String, onCancel: @escaping () -> Void) {
        cancel = onCancel
        let panel = PanelWindow(title: Text.progressTitle, kind: .progress)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.file(fileName), bold: true)

        let indicator = NSProgressIndicator()
        indicator.style = .spinning
        indicator.startAnimation(nil)
        indicator.setAccessibilityLabel(Text.progressTitle)
        panel.addRow(indicator)

        let button = panel.makeButton(Text.cancel, target: self, action: #selector(cancelPressed))
        panel.addButtons([button])

        panel.present()
    }

    /// Closes the panel.
    func close() {
        window?.close()
        window = nil
        cancel = nil
    }

    @objc private func cancelPressed() {
        let handler = cancel
        cancel = nil
        window?.close()
        window = nil
        handler?()
    }
}

/// The panel that shows the result of a conversion. Section 11.
///
/// The panel shows the path of the file that was saved, a Reveal in Finder
/// button, and a one line report summary. A report with a loss is shown
/// without the user asking.
final class ResultPanel: NSObject {
    private var window: PanelWindow?
    private var detailsWindow: PanelWindow?

    /// Shows the panel.
    func show(
        outcome: ConversionOutcome,
        summary: String,
        reveal: @escaping () -> Void,
        open: @escaping () -> Void
    ) {
        let panel = PanelWindow(title: Text.resultTitle, kind: .result)
        window = panel
        panel.hold(self)

        panel.addLabel(summary, bold: true)
        panel.addLabel(outcome.outputURL.path)

        if outcome.destination == .downloads {
            panel.addLabel(Text.resultDownloads)
        }
        if outcome.sourceWasProtected {
            // The source was protected, the output is not. The user decides
            // where to keep the file from this line.
            panel.addLabel(Text.resultNotProtected)
        }
        if outcome.hasLosses {
            // A report with a loss is shown without the user asking.
            panel.addLabel(outcome.reportText)
        }

        let revealButton = panel.makeButton(Text.reveal, target: self, action: #selector(revealPressed))
        let openButton = panel.makeButton(Text.open, target: self, action: #selector(openPressed))
        let detailsButton = panel.makeButton(Text.details, target: self, action: #selector(detailsPressed))
        panel.addButtons([revealButton, openButton, detailsButton])

        self.revealHandler = reveal
        self.openHandler = open
        self.reportText = outcome.reportText

        panel.present()
    }

    private var revealHandler: (() -> Void)?
    private var openHandler: (() -> Void)?
    private var reportText = ""

    @objc private func revealPressed() {
        revealHandler?()
    }

    @objc private func openPressed() {
        openHandler?()
    }

    @objc private func detailsPressed() {
        let panel = PanelWindow(title: Text.details, width: 620)
        let text = NSTextField(labelWithString: reportText)
        text.isSelectable = true
        text.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        text.setAccessibilityLabel(Text.details)
        panel.addRow(text)
        detailsWindow = panel
        panel.present()
    }
}

/// The prompt for the password of a protected file. Section 11.
///
/// The prompt shows the name of the file, a secure text field, and an Open
/// button and a Cancel button. A wrong password shows the prompt again with
/// a short message. There is no attempt limit.
final class PasswordPanel: NSObject {
    private var window: PanelWindow?
    private var field: NSSecureTextField!
    private var message: NSTextField?
    private var completion: ((String?) -> Void)?
    private var fileName = ""

    /// Shows the prompt.
    func show(fileName: String, wrong: Bool = false, completion: @escaping (String?) -> Void) {
        self.completion = completion
        self.fileName = fileName
        let panel = PanelWindow(title: Text.passwordTitle, kind: .password)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.file(fileName), bold: true)

        field = NSSecureTextField()
        field.setAccessibilityLabel(Text.passwordField)
        panel.addRow(field)

        if wrong {
            let line = NSTextField(labelWithString: Text.passwordWrong)
            line.textColor = .systemRed
            line.isSelectable = false
            line.setAccessibilityLabel(Text.passwordWrong)
            panel.addRow(line)
            message = line
        }

        let openButton = panel.makeButton(Text.passwordOpen, target: self, action: #selector(openPressed))
        let cancelButton = panel.makeButton(Text.cancel, target: self, action: #selector(cancelPressed))
        panel.addButtons([openButton, cancelButton])

        panel.present()
        window?.makeFirstResponder(field)
    }

    @objc private func openPressed() {
        let given = field.stringValue
        guard !given.isEmpty else { return }
        finish(given)
    }

    @objc private func cancelPressed() {
        finish(nil)
    }

    private func finish(_ value: String?) {
        let handler = completion
        completion = nil
        window?.close()
        window = nil
        handler?(value)
    }
}

/// The panel that shows a failure. Section 11.
///
/// The panel shows a plain message. The technical detail is behind a
/// button. A stack trace is never shown.
final class FailurePanel: NSObject {
    private var window: PanelWindow?
    private var detailsWindow: PanelWindow?
    private var detail = ""

    /// Shows the panel.
    func show(fileName: String, message: String, detail: String) {
        self.detail = detail
        let panel = PanelWindow(title: Text.failureTitle, kind: .failure)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.file(fileName), bold: true)
        panel.addLabel(message)

        let detailsButton = panel.makeButton(Text.details, target: self, action: #selector(detailsPressed))
        panel.addButtons([detailsButton])

        panel.present()
    }

    @objc private func detailsPressed() {
        let panel = PanelWindow(title: Text.details, width: 620)
        let text = NSTextField(labelWithString: detail)
        text.isSelectable = true
        text.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        text.setAccessibilityLabel(Text.details)
        panel.addRow(text)
        detailsWindow = panel
        panel.present()
    }
}
