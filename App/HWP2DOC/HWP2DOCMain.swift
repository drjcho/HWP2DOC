// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit

/// The entry point of the app.
///
/// The app is an ordinary AppKit app: the delegate is set and the run loop
/// starts. The delegate holds the flow of the app.
@main
enum HWP2DOCApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        // The delegate of the application is a weak reference, so the app
        // holds it here for as long as the app runs.
        AppDelegate.holder = delegate
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        // The files on the command line are given to the app when the
        // system opens them. When the app is started from a terminal, the
        // system does not open them, so the app takes them itself.
        let files = CommandLine.arguments
            .dropFirst()
            .filter { !$0.hasPrefix("-") }
            .map { URL(fileURLWithPath: $0) }
        delegate.receive(files: files)
        application.run()
    }
}
