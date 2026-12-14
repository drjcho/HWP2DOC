// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp
import HwpxLayout

/// The controller of the flow of the app.
///
/// The specification: the files the user opens are converted one
/// after another with the same choice. The conversion runs on a background
/// task with a progress indicator and a Cancel button; the interface never
/// blocks.
final class AppController {
    private let settings = UserDefaultsSettingsStore()
    private let system = WorkspaceActions()
    private let handlerCheck = HandlerCheck(query: WorkspaceActions())

    /// The files that are waiting to be converted.
    private var queue: [URL] = []
    /// The file that is being converted.
    private var current: URL?
    /// The task that runs the conversion.
    private var task: Task<Void, Never>?
    /// Whether the settings window is open.
    private(set) var settingsWindowIsOpen = false

    /// The rule of quitting is asked when the windows of the app change.
    ///
    /// The app sets this, because the rule of quitting is a rule of the
    /// app and the app is the one that quits.
    var onWindowsChanged: (() -> Void)?

    /// The queue of the files.
    var pendingCount: Int { queue.count + (current == nil ? 0 : 1) }

    /// Whether the app still has work to do.
    ///
    /// The app must not quit while a file is waiting to be converted or
    /// while a conversion runs.
    var hasPendingWork: Bool {
        !queue.isEmpty || current != nil || task != nil
    }

    /// Starts the flow.
    func start() {
        NSApp.activate(ignoringOtherApps: true)
    }

    /// The files the user opened.
    func receive(urls: [URL]) {
        receive(urls: urls, forceChoice: false)
    }

    /// The files the user opened.
    ///
    /// - Parameters:
    ///   - urls: the files.
    ///   - forceChoice: whether the choice window is shown even when a
    ///     choice is remembered. Section 11: holding Option while opening
    ///     shows the window again.
    func receive(urls: [URL], forceChoice: Bool) {
        for url in urls {
            queue.append(url)
        }
        convertNext(forceChoice: forceChoice)
    }

    /// Converts the next file of the queue.
    ///
    /// - Parameter forceChoice: whether the choice window is shown even
    ///   when a choice is remembered.
    private func convertNext(forceChoice: Bool = false) {
        guard current == nil, let next = queue.first else {
            // The queue is empty. The app may have no window at all now,
            // so the rule of quitting is asked again.
            if queue.isEmpty && current == nil {
                onWindowsChanged?()
            }
            return
        }
        queue.removeFirst()
        current = next

        // A Word document has one way to go: it becomes an HWPX file.
        if next.pathExtension.lowercased() == "docx" {
            runConversion(of: next, format: .hwpx)
            return
        }

        // The choice of the user. A remembered choice starts the conversion
        // at once; holding Option while opening shows the window again.
        let decision = ChoiceRule.decision(
            remembered: settings.rememberedFormat(),
            optionHeld: forceChoice
        )
        if case .convert(let format) = decision {
            runConversion(of: next, format: format)
            return
        }
        let choice = ChoicePanel()
        choice.show(fileName: next.lastPathComponent, file: next) { [weak self] format, remember in
            guard let self else { return }
            if remember {
                self.settings.setRememberedFormat(format)
            }
            self.runConversion(of: next, format: format)
        }
    }

    /// Runs the conversion of one file on a background task.
    private func runConversion(of file: URL, format: OutputFormat) {
        let progress = ProgressPanel()
        progress.show(fileName: file.lastPathComponent) { [weak self] in
            self?.cancel()
        }

        let job = ConversionJob()
        let options = ConversionJob.Options(
            format: format,
            fonts: FontOptions(mode: .resolved),
            memos: settings.memoHandling()
        )

        task = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            var password: String?
            while true {
                let outcome: Result<ConversionOutcome, Error>
                do {
                    // The flag of the task is what tells the conversion to
                    // stop. The conversion asks at every step where it can.
                    outcome = .success(try job.convert(source: file, options: options, password: password) {
                        Task.isCancelled
                    })
                } catch let failure as ConversionFailure {
                    outcome = .failure(failure)
                } catch {
                    outcome = .failure(error)
                }
                // The result is shown on the main thread. The panel asks for
                // the password of a protected file and hands it back, and the
                // conversion is tried again. There is no attempt limit.
                let next = await self.finish(outcome, file: file, format: format, progress: progress)
                switch next {
                case .stop:
                    return
                case .retry(with: let given):
                    password = given
                }
            }
        }
    }

    /// What the app does after a conversion.
    ///
    /// The type names the three things that can happen, so the loop of the
    /// conversion cannot run again by accident.
    enum ConversionStep {
        /// The conversion is done.
        case stop
        /// The conversion is tried again with the password.
        case retry(with: String)
    }

    /// Finishes one conversion and shows the result.
    ///
    /// - Returns: what the app does next.
    @MainActor
    private func finish(
        _ outcome: Result<ConversionOutcome, Error>,
        file: URL,
        format: OutputFormat,
        progress: ProgressPanel
    ) async -> ConversionStep {
        progress.close()
        current = nil
        switch outcome {
        case .success(let conversion):
            // The task is done, so the app has no work to do. Without this
            // the app never quits: the rule of quitting of section 11 asks
            // whether a conversion runs, and the answer was always yes.
            task = nil
            showResult(conversion, format: format)
            convertNext()
            return .stop
        case .failure(let failure):
            guard let known = failure as? ConversionFailure, known.needsPassword else {
                // The task is done, for the same reason.
                task = nil
                // A cancelled conversion is not a failure. Nothing is
                // written and no panel of a failure is shown: the user
                // asked for it.
                if let known = failure as? ConversionFailure, known == .cancelled {
                    convertNext()
                    return .stop
                }
                let message: String
                let detail: String
                if let known = failure as? ConversionFailure {
                    message = known.plainMessage
                    detail = known.technicalDetail
                } else {
                    message = Text.failureUnknown
                    detail = failure.localizedDescription
                }
                let alert = FailurePanel()
                alert.show(fileName: file.lastPathComponent, message: message, detail: detail)
                convertNext()
                return .stop
            }
            // The file is protected: the prompt comes again with a short
            // message when the password was wrong. There is no attempt
            // limit. The task is not done, so the task stays.
            passwordWasWrong = known.wasWrongPassword
            guard let given = await askForPassword(for: file) else {
                // The user cancelled: the conversion of the file ends with
                // no output.
                task = nil
                convertNext()
                // The app may have no window at all now, so the rule of
                // quitting is asked again.
                onWindowsChanged?()
                return .stop
            }
            return .retry(with: given)
        }
    }

    /// Asks the user for the password of a protected file.
    ///
    /// The prompt comes again with a short message when the password was
    /// wrong. There is no attempt limit.
    @MainActor
    private func askForPassword(for file: URL) async -> String? {
        await withCheckedContinuation { continuation in
            let prompt = PasswordPanel()
            prompt.show(fileName: file.lastPathComponent, wrong: passwordWasWrong) { [weak self] given in
                self?.passwordWasWrong = false
                continuation.resume(returning: given)
            }
        }
    }

    /// Whether the last password was wrong.
    ///
    /// The prompt shows a short message the next time it comes, so the user
    /// knows the password did not work.
    private var passwordWasWrong = false

    /// Shows the result panel of a conversion.
    @MainActor
    private func showResult(_ conversion: ConversionOutcome, format: OutputFormat) {
        let panel = ResultPanel()
        panel.show(
            outcome: conversion,
            summary: ReportSummary.line(for: conversion),
            reveal: { [weak self] in
                self?.system.revealInFinder(conversion.outputURL)
            },
            open: { [weak self] in
                self?.open(conversion.outputURL, format: format)
            }
        )
    }

    /// Opens the converted file with the application the rule names.
    @MainActor
    private func open(_ url: URL, format: OutputFormat) {
        let choice = handlerCheck.choice(for: format)
        switch choice {
        case .open(let bundleIdentifier):
            try? system.open(url, with: bundleIdentifier)
        case .openWithSystemDefault:
            try? system.open(url, with: nil)
        case .showLocationOnly:
            // No capable application: the file is not opened, the location
            // is shown and the Reveal in Finder button is there.
            system.revealInFinder(url)
        }
    }

    /// Cancels the conversion that runs.
    func cancel() {
        task?.cancel()
        task = nil
        current = nil
        convertNext()
    }

    /// Opens the settings window.
    ///
    /// The window is made once. A second press of the menu item brings the
    /// window that is already there to the front, instead of making a
    /// second one.
    ///
    /// The app is told when the window is closed, because the rule of
    /// quitting of section 11 leaves the app running while the settings
    /// window is open, and the app must ask the rule again once it is
    /// gone.
    func showSettings() {
        settingsWindowIsOpen = true
        if let settingsWindow {
            settingsWindow.present()
            return
        }
        let window = SettingsWindow(
            settings: settings,
            system: system,
            onClose: { [weak self] in
                self?.settingsWindowIsOpen = false
                self?.settingsWindow = nil
                self?.onWindowsChanged?()
            }
        )
        settingsWindow = window
        window.show()
    }

    /// The settings window, when it is there.
    private var settingsWindow: SettingsWindow?
}
