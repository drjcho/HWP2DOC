// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The menu of the app.
///
/// The app has one window of its own, the settings window, so the menu
/// holds the items of the application menu and the settings item.
enum MainMenu {
    /// Builds the menu and puts it in place.
    ///
    /// - Parameter controller: the controller of the app. The menu item of
    ///   the settings window opens the window of **this** controller, so
    ///   the app knows that the settings window is open and does not quit
    ///   while it is.
    static func build(controller: AppController) {
        let mainMenu = NSMenu()

        // The application menu.
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let name = ProcessInfo.processInfo.processName
        appMenu.addItem(
            withTitle: Text.settings,
            action: #selector(NSApplication.showSettingsWindow(_:)),
            keyEquivalent: ","
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: Text.menuHide(name),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: Text.menuQuit(name),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // The file menu.
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: Text.menuFile)
        fileMenu.addItem(
            withTitle: Text.menuOpen,
            action: #selector(NSDocumentController.openDocument(_:)),
            keyEquivalent: "o"
        )
        fileMenu.addItem(.separator())
        fileMenu.addItem(
            withTitle: Text.menuClose,
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // The edit menu, so the copy and paste of the text fields work.
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: Text.menuEdit)
        editMenu.addItem(withTitle: Text.menuCut, action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: Text.menuCopy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: Text.menuPaste, action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: Text.menuSelectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu

        // The menu item of the settings window opens the window of the
        // controller of the app.
        SettingsOpener.shared.controller = controller
    }
}

extension NSApplication {
    /// The settings window of the app.
    ///
    /// The window is made here, because the menu item needs a target that
    /// lives for the life of the app.
    @objc func showSettingsWindow(_ sender: Any?) {
        SettingsOpener.shared.show()
    }
}

/// The holder of the settings window.
///
/// The menu item needs a target that lives as long as the app, so the
/// window is kept here. The window is made once: a second press of the
/// menu item brings the window that is already there to the front, instead
/// of making a second one.
///
/// The holder keeps the controller of the app, and not a controller of its
/// own. A second controller would have its own state, so the app would not
/// know that the settings window was open, and the rule of quitting of
/// section 11 would close the app while the settings window was on the
/// screen.
final class SettingsOpener {
    static let shared = SettingsOpener()

    /// The controller of the app, the one the settings window belongs to.
    var controller: AppController?

    private init() {}

    /// Shows the settings window.
    func show() {
        controller?.showSettings()
    }
}
