// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The app delegate of HWP2DOC.
///
/// The specification: the app receives the files the user opens
/// through the standard entry point, converts them one after another with
/// the same choice, and shows the first launch panels before any
/// conversion.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// The delegate is held by the app, because the reference of the
    /// application is weak.
    static var holder: AppDelegate?

    private let settings = UserDefaultsSettingsStore()
    private let system = WorkspaceActions()
    private let controller = AppController()

    /// The window of the app.
    ///
    /// The app has no main window: the panels of a conversion are the
    /// windows the user sees.
    private var windows: [NSWindow] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        MainMenu.build(controller: controller)
        // The service of the Finder: "Convert to HWPX" on a Word document.
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        // The rule of quitting is asked every time a window goes away.
        WindowRegistry.shared.onWindowClosed = { [weak self] in
            self?.quitIfTheRuleSaysSo()
        }
        controller.onWindowsChanged = { [weak self] in
            self?.quitIfTheRuleSaysSo()
        }
        // The app has launched, so the files that waited may be converted.
        // The sequence of the first launch runs first, and it calls
        // `convertWaiting` again when it is over.
        appIsLaunched = true
        runFirstLaunchSequenceIfNeeded()
        controller.start()
        // The update check runs on a background task, so the app is not
        // held while the answer comes. It runs only after the notice of
        // the first launch has been answered, and only when the setting
        // is on.
        runUpdateCheckIfAllowed()
    }

    /// Runs the update check, when it may run.
    ///
    /// Section 11: the check runs at most once a day, it sends nothing
    /// beyond the request itself, it runs only after the notice of the
    /// first launch has been answered, and it can be turned off in the
    /// settings window. The setting is off until the user turns it on,
    /// so the check does not fire on the development Mac.
    private func runUpdateCheckIfAllowed() {
        guard settings.noticeAnswered() else { return }
        // The build decides whether the check is in the app at all. The
        // development build has it off, so the check does not fire on a
        // development Mac.
        guard AppConfiguration.current.updateCheckInBuild else { return }
        guard settings.updateCheckEnabled() else { return }
        guard UpdateSchedule.mayRun(lastCheck: settings.lastUpdateCheck(), now: Date()) else { return }

        // The time of the check is remembered before the request is made,
        // so a check that fails is not made again at once.
        settings.setLastUpdateCheck(Date())

        let check = UpdateCheck()
        let runningVersion = AppConfiguration.current.appVersion
        Task.detached(priority: .utility) {
            guard let update = check.run(lastCheck: nil) else { return }
            await MainActor.run {
                let panel = UpdatePanel()
                panel.show(update: update, runningVersion: runningVersion) {
                    guard let page = URL(string: update.downloadPage) else { return }
                    NSWorkspace.shared.open(page)
                }
            }
        }
    }

    /// The service the Finder offers on a Word document: the files are
    /// converted to HWPX files next to them.
    @objc func convertToHwpx(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let urls = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        let words = urls.filter { $0.pathExtension.lowercased() == "docx" }
        guard !words.isEmpty else {
            error.pointee = "Choose a Word document (.docx)." as NSString
            return
        }
        receive(files: words)
    }

    /// The files the user opened with the app.
    func application(_ application: NSApplication, open urls: [URL]) {
        // The modifier keys are read here, while the open is being handled.
        // The keys are let go before the app runs, so the flags of the
        // current event are the only place they are.
        optionHeld = NSEvent.modifierFlags.contains(.option)
        receive(files: urls)
    }

    /// Whether the option key was held down while the app was opened.
    ///
    /// Section 11: holding Option while opening shows the choice window
    /// again, even when a choice is remembered.
    private var optionHeld = false

    /// The files the app converts.
    ///
    /// The files wait for the first launch sequence to finish: the app
    /// shows the panels of the first launch before any conversion, and the
    /// file that triggered the launch is then converted as usual.
    func receive(files: [URL]) {
        guard !files.isEmpty else { return }
        // The files are added to the ones that wait, and not put in their
        // place: the system may hand the same file over twice, once as an
        // argument of the command line and once through
        // `application(_:open:)`, and a file that is given twice is
        // converted once.
        for file in files where !waiting.contains(file) {
            waiting.append(file)
        }
        convertWaiting()
    }

    /// The files that wait for the first launch sequence.
    private var waiting: [URL] = []

    /// Whether the app has launched.
    ///
    /// The files on the command line are handed to the delegate before the
    /// run loop starts, and the system may hand the files over through
    /// `application(_:open:)` at any moment. Neither may start a
    /// conversion: the menu of the app is not in place yet, and the panels
    /// of the first launch have to come before any conversion. So the
    /// files wait here until the app has launched and the sequence of the
    /// first launch is over.
    private var appIsLaunched = false

    /// Converts the files that waited for the first launch sequence.
    private func convertWaiting() {
        guard appIsLaunched, !firstLaunchRunning else { return }
        controller.receive(urls: waiting, forceChoice: optionHeld)
        waiting = []
        optionHeld = false
    }

    /// The app quits after the last result panel is closed, unless the
    /// settings window is open.
    ///
    /// The app does not quit while it still has work to do: while the first
    /// launch sequence runs, and while a file is waiting to be converted.
    ///
    /// The rule is not left to macOS. The delegate of
    /// `applicationShouldTerminateAfterLastWindowClosed` is asked when the
    /// last window of any kind goes away, and the app has windows that are
    /// not result panels: the notice and the font setup of the first launch
    /// and the choice window. The app quit in the middle of the first
    /// launch because one of those was the last window. The delegate
    /// therefore says no, and the app quits itself when its own rule says
    /// so.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// The app quits itself when the rule of quitting is met.
    ///
    /// The call comes after a window was closed, so the count of the
    /// windows of the app is already the count without that window.
    func quitIfTheRuleSaysSo() {
        let mayQuit = WindowRegistry.shared.mayQuit(
            settingsWindowIsOpen: controller.settingsWindowIsOpen,
            hasPendingWork: controller.hasPendingWork || firstLaunchRunning
        )
        if mayQuit {
            NSApp.terminate(nil)
        }
    }

    /// Whether the first launch sequence is on the screen.
    ///
    /// The app must not quit while a panel of the first launch is open.
    private var firstLaunchRunning = false

    /// The first launch sequence of section 11.
    ///
    /// Two panels appear before any conversion, each shown once: the
    /// license and privacy notice, then the font setup. Until the notice is
    /// answered the app makes no network request of any kind.
    ///
    /// The flag is set before the panel is shown and cleared after the
    /// panel is closed. The app must never be in a state with no window at
    /// all while the sequence runs: the app quits when its last window is
    /// closed, and the sequence is two panels, one after the other.
    private func runFirstLaunchSequenceIfNeeded() {
        let step = FirstLaunchStep.next(
            noticeAnswered: settings.noticeAnswered(),
            fontSetupDone: settings.fontSetupDone()
        )
        switch step {
        case .none:
            firstLaunchRunning = false
            convertWaiting()
            break
        case .notice:
            firstLaunchRunning = true
            showComplianceNotice()
        case .fontSetup:
            firstLaunchRunning = true
            let panel = FontSetupPanel()
            panel.show { [weak self] install in
                guard let self else { return }
                if install {
                    _ = FontSetup.install(files: FontSetup.bundledFonts(in: Bundle.main))
                }
                self.settings.setFontSetupDone(true)
                self.controller.start()
                // The flag is cleared before the files are handed over: the
                // flag keeps the app from quitting while the sequence runs,
                // and `convertWaiting` hands the files over only when the
                // flag is down. The flag was left up across the call, so
                // the file that triggered the launch was never converted
                // and the app quit with nothing on the screen.
                self.firstLaunchRunning = false
                self.convertWaiting()
            }
        }
    }

    /// Shows the license and privacy notice of the first launch.
    ///
    /// Section 12: the panel shows the notice, the exact payload of this
    /// Mac, the choice of the use and the two buttons. The app makes no
    /// network request of any kind until the panel is answered, and the
    /// report of the installation goes out only after the user agreed.
    ///
    /// The build without the compliance module shows the notice and the
    /// choice of use, and it has no disclosure and sends nothing.
    private func showComplianceNotice() {
        let payload = ComplianceSupport.payload()
        let panel = ComplianceNoticePanel(payload: payload) { [weak self] answer in
            guard let self else { return }
            if answer.agreed {
                self.settings.setNoticeAnswered(true)
                self.runFirstLaunchSequenceIfNeeded()
                self.controller.start()
                // The notice has been answered, so the update check
                // may run now.
                self.runUpdateCheckIfAllowed()
                // The report of the installation goes out only now, and
                // only after the agreement.
                self.sendInstallReport(answer: answer)
            } else {
                // The agreement is required, so the app closes. The
                // message says so before the app goes away.
                let alert = NSAlert()
                alert.messageText = Text.complianceRequired
                alert.informativeText = Text.complianceBody
                alert.runModal()
                NSApp.terminate(nil)
            }
        }
        panel.show()
    }

    /// Sends the report of the installation.
    ///
    /// The report goes out once at the first launch and once again after
    /// each app update. A report that fails is kept and tried again at the
    /// next launch, at most once per launch.
    ///
    /// A build without the compliance module has no code that could make
    /// the request, so nothing goes out from that build.
    private func sendInstallReport(answer: ComplianceAnswer) {
        let installID = settings.installID()
        Task.detached(priority: .utility) { [weak self] in
            await ComplianceSupport.sendInstallReport(
                answer: answer,
                installID: installID
            ) { [weak self] in
                // The report is kept and tried again at the next launch.
                Task { @MainActor in
                    self?.settings.setPendingInstallReport(true)
                }
            }
        }
    }
}
