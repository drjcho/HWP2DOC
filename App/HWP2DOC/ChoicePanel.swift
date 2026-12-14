// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// What a window of the app is for.
///
/// Section 11: the app quits after the last result panel is closed. The
/// other panels are not result panels, so closing one of them does not
/// make the app quit.
enum PanelKind {
    /// The choice window.
    case choice
    /// The panel that shows the conversion running.
    case progress
    /// The panel that shows the result of a conversion.
    case result
    /// The prompt for the password of a protected file.
    case password
    /// The panel that shows a failure.
    case failure
    /// The panel that holds the detail of a report or of a failure.
    case detail
    /// A panel of the first launch.
    case firstLaunch
}

/// The window the app shows.
///
/// Every panel of the app is a window of this kind, so the accessibility
/// labels, the title and the way the window closes are in one place.
class PanelWindow: NSWindow {
    /// The stack of the content of the window.
    let stack: NSStackView

    /// What the window is for.
    let kind: PanelKind

    /// The panel that owns the window.
    ///
    /// A button of the window has the panel as its target, and the target
    /// of a control is a weak reference. The window therefore holds the
    /// panel, so the panel lives as long as the window the user sees.
    private var owner: AnyObject?

    init(title: String, width: CGFloat = 460, kind: PanelKind = .detail) {
        stack = NSStackView()
        self.kind = kind
        let frame = NSRect(x: 0, y: 0, width: width, height: 200)
        super.init(
            contentRect: frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        self.title = title
        isReleasedWhenClosed = false
        center()
        let content = NSView(frame: frame)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        contentView = content
    }

    /// Adds a row of controls to the window.
    func addRow(_ view: NSView) {
        stack.addArrangedSubview(view)
    }

    /// Adds a line of text to the window.
    func addLabel(_ text: String, bold: Bool = false) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = bold ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .systemFont(ofSize: NSFont.systemFontSize)
        field.isSelectable = false
        field.setAccessibilityLabel(text)
        addRow(field)
        return field
    }

    /// Adds a row of buttons to the window.
    func addButtons(_ buttons: [NSButton]) {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        for button in buttons {
            row.addArrangedSubview(button)
        }
        addRow(row)
    }

    /// Makes a button of the window.
    ///
    /// The target is the panel that owns the window, not the window: the
    /// action of the button lives on the panel.
    func makeButton(_ title: String, target: AnyObject, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.bezelStyle = .rounded
        button.setAccessibilityLabel(title)
        return button
    }

    /// Gives the window the panel that owns it.
    ///
    /// The window holds the panel, so the target of the buttons of the
    /// window stays alive as long as the user sees the window.
    func hold(_ panel: AnyObject) {
        owner = panel
    }

    /// Shows the window and makes it the front window.
    ///
    /// The window is added to the registry of the app, so the app knows
    /// how many windows it has open. The rule of quitting of section 11
    /// is built on that count.
    func present() {
        NSApp.activate(ignoringOtherApps: true)
        WindowRegistry.shared.add(self)
        makeKeyAndOrderFront(nil)
    }
}

/// The choice window. Section 11.
///
/// The window shows the name of the file, a button for DOCX and a button for
/// PDF, and a checkbox that remembers the choice. When the DOCX handler
/// check finds no capable application, the DOCX button stays available and a
/// line recommends PDF.
final class ChoicePanel: NSObject {
    private var window: PanelWindow?
    private var format: OutputFormat = .docx
    private var remember = false
    private var completion: ((OutputFormat, Bool) -> Void)?

    /// Shows the window.
    func show(
        fileName: String,
        file: URL,
        completion: @escaping (OutputFormat, Bool) -> Void
    ) {
        self.completion = completion
        let panel = PanelWindow(title: Text.choiceTitle, kind: .choice)
        window = panel
        panel.hold(self)

        panel.addLabel(Text.file(fileName), bold: true)

        let recommendation = NSTextField(labelWithString: Text.choicePdfRecommended)
        recommendation.isSelectable = false
        recommendation.textColor = .secondaryLabelColor
        recommendation.setAccessibilityLabel(Text.choicePdfRecommended)
        recommendation.isHidden = true

        let docxButton = panel.makeButton(Text.choiceDocx, target: self, action: #selector(chooseDocx))
        panel.addButtons([docxButton])
        // The PDF button is in the build only when the build writes a PDF.
        // The path is compiled out, not hidden at run time.
        #if PDF_ENABLED
        let pdfButton = panel.makeButton(Text.choicePdf, target: self, action: #selector(choosePDF))
        panel.addButtons([pdfButton])
        #endif

        let checkbox = NSButton(checkboxWithTitle: Text.choiceRemember, target: self, action: #selector(toggleRemember))
        checkbox.state = .off
        checkbox.setAccessibilityLabel(Text.choiceRemember)
        panel.addRow(checkbox)

        panel.addRow(recommendation)

        // The DOCX handler check: when no capable application is on the
        // Mac, the line recommends PDF. The DOCX button stays available.
        let check = HandlerCheck(query: WorkspaceActions())
        if case .showLocationOnly = check.docxChoice() {
            recommendation.isHidden = false
        }

        panel.present()
    }

    @objc private func chooseDocx() {
        finish(.docx)
    }

    #if PDF_ENABLED
    @objc private func choosePDF() {
        finish(.pdf)
    }
    #endif

    @objc private func toggleRemember() {
        remember.toggle()
    }

    private func finish(_ chosen: OutputFormat) {
        let handler = completion
        completion = nil
        window?.close()
        window = nil
        handler?(chosen, remember)
    }
}
