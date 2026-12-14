// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// The strings of the app.
///
/// The strings live in the string catalogs of the app, in Korean and in
/// English. The type holds the keys, so a string that is missing from a
/// catalog is a name that does not compile.
enum Text {
    /// The name of the app.
    static var appName: String { L10n.text("app.name") }
    /// The name of a file.
    static func file(_ name: String) -> String { L10n.text("file.name", name) }
    /// The title of the choice window.
    static var choiceTitle: String { L10n.text("choice.title") }
    /// The label of the DOCX button.
    static var choiceDocx: String { L10n.text("choice.docx") }
    /// The label of the PDF button.
    static var choicePdf: String { L10n.text("choice.pdf") }
    /// The label of the remember checkbox.
    static var choiceRemember: String { L10n.text("choice.remember") }
    /// The line that recommends PDF when no DOCX application can open the
    /// file.
    static var choicePdfRecommended: String { L10n.text("choice.pdfRecommended") }
    /// The title of the progress window.
    static var progressTitle: String { L10n.text("progress.title") }
    /// The label of the cancel button.
    static var cancel: String { L10n.text("button.cancel") }
    /// The label of the OK button.
    static var ok: String { L10n.text("button.ok") }
    /// The label of the skip button.
    static var skip: String { L10n.text("button.skip") }
    /// The label of the reveal button.
    static var reveal: String { L10n.text("button.reveal") }
    /// The label of the details button.
    static var details: String { L10n.text("button.details") }
    /// The label of the open button.
    static var open: String { L10n.text("button.open") }
    /// The label of the settings button.
    static var settings: String { L10n.text("button.settings") }
    /// The title of the result panel.
    static var resultTitle: String { L10n.text("result.title") }
    /// The title of the password prompt.
    static var passwordTitle: String { L10n.text("password.title") }
    /// The label of the password field.
    static var passwordField: String { L10n.text("password.field") }
    /// The label of the open button of the password prompt.
    static var passwordOpen: String { L10n.text("password.open") }
    /// The message of a wrong password.
    static var passwordWrong: String { L10n.text("password.wrong") }
    /// The title of the notice panel.
    static var noticeTitle: String { L10n.text("notice.title") }
    /// The button that accepts the notice.
    static var noticeAccept: String { L10n.text("notice.accept") }
    /// The button that refuses the notice.
    static var noticeRefuse: String { L10n.text("notice.refuse") }
    /// The title of the compliance panel.
    static var complianceTitle: String { L10n.text("compliance.title") }
    /// The text of the compliance panel.
    static var complianceBody: String { L10n.text("compliance.body") }
    /// The label of the disclosure of the payload.
    static var complianceShowPayload: String { L10n.text("compliance.showPayload") }
    /// The line that says that the server records the address.
    static var complianceIPNote: String { L10n.text("compliance.ipNote") }
    /// The label of the choice of the use.
    static var complianceChoiceLabel: String { L10n.text("compliance.choiceLabel") }
    /// The first choice of the use.
    static var complianceUsePersonal: String { L10n.text("compliance.usePersonal") }
    /// The second choice of the use.
    static var complianceUseOrganization: String { L10n.text("compliance.useOrganization") }
    /// The third choice of the use.
    static var complianceUseLicense: String { L10n.text("compliance.useLicense") }
    /// The note under the third choice of the use.
    static var complianceLicenseNote: String { L10n.text("compliance.licenseNote") }
    /// The button that agrees with the notice.
    static var complianceAgree: String { L10n.text("compliance.agree") }
    /// The button that refuses the notice.
    static var complianceDecline: String { L10n.text("compliance.decline") }
    /// The text that says that the agreement is required.
    static var complianceRequired: String { L10n.text("compliance.required") }
    /// The title of the font setup panel.
    static var fontSetupTitle: String { L10n.text("fontSetup.title") }
    /// The label of the checkbox of the font setup.
    static var fontSetupInstall: String { L10n.text("fontSetup.install") }
    /// The title of the failure panel.
    static var failureTitle: String { L10n.text("failure.title") }
    /// The title of the settings window.
    static var settingsTitle: String { L10n.text("settings.title") }
    /// The label of the remembered choice in the settings window.
    static var settingsChoice: String { L10n.text("settings.choice") }
    /// The label of the button that clears the remembered choice.
    static var settingsClearChoice: String { L10n.text("settings.clearChoice") }
    /// The label of the button that asks to be the default application.
    static var settingsMakeDefault: String { L10n.text("settings.makeDefault") }
    /// The line of the confirmation of the default application.
    static var settingsMakeDefaultNote: String { L10n.text("settings.makeDefaultNote") }
    /// The line that says the change was refused.
    static var settingsMakeDefaultFailed: String { L10n.text("settings.makeDefaultFailed") }
    /// The label of the memo handling in the settings window.
    static var settingsMemos: String { L10n.text("settings.memos") }
    /// The label of the font setup in the settings window.
    static var settingsFontSetup: String { L10n.text("settings.fontSetup") }
    /// The label of the update check in the settings window.
    static var settingsUpdateCheck: String { L10n.text("settings.updateCheck") }
    /// The label of the privacy section in the settings window.
    static var settingsPrivacy: String { L10n.text("settings.privacy") }
    /// The button that shows the notice again.
    static var settingsShowNotice: String { L10n.text("settings.showNotice") }
    /// The button that shows the last payload.
    static var settingsShowPayload: String { L10n.text("settings.showPayload") }
    /// The label of the install id.
    static var settingsInstallID: String { L10n.text("settings.installID") }
    /// The button that copies the install id.
    static var settingsCopy: String { L10n.text("settings.copy") }
    /// The button that opens the privacy document.
    static var settingsPrivacyDocument: String { L10n.text("settings.privacyDocument") }
    /// The line that says the output went to the Downloads folder.
    static var resultDownloads: String { L10n.text("result.downloads") }
    /// The line that says the output is not password protected.
    static var resultNotProtected: String { L10n.text("result.notProtected") }
    /// The label of the memo handling "omit".
    static var memosOmit: String { L10n.text("memos.omit") }
    /// The label of the memo handling "appendix".
    static var memosAppendix: String { L10n.text("memos.appendix") }
    /// The title of the notice of a newer version.
    static var updateTitle: String { L10n.text("update.title") }
    /// The line of the notice of a newer version.
    static func updateMessage(available: String, running: String) -> String {
        L10n.text("update.message", available, running)
    }
    /// The button that opens the download page.
    static var updateOpenPage: String { L10n.text("update.openPage") }
    /// The button that puts the notice away.
    static var updateLater: String { L10n.text("update.later") }
    /// The title of the file menu.
    static var menuFile: String { L10n.text("menu.file") }
    /// The title of the open item of the file menu.
    static var menuOpen: String { L10n.text("menu.open") }
    /// The title of the close item of the file menu.
    static var menuClose: String { L10n.text("menu.close") }
    /// The title of the edit menu.
    static var menuEdit: String { L10n.text("menu.edit") }
    /// The title of the cut item of the edit menu.
    static var menuCut: String { L10n.text("menu.cut") }
    /// The title of the copy item of the edit menu.
    static var menuCopy: String { L10n.text("menu.copy") }
    /// The title of the paste item of the edit menu.
    static var menuPaste: String { L10n.text("menu.paste") }
    /// The title of the select all item of the edit menu.
    static var menuSelectAll: String { L10n.text("menu.selectAll") }
    /// The title of the hide item of the application menu.
    static func menuHide(_ name: String) -> String { L10n.text("menu.hide", name) }
    /// The title of the quit item of the application menu.
    static func menuQuit(_ name: String) -> String { L10n.text("menu.quit", name) }
    /// The failure that has no known cause.
    static var failureUnknown: String { L10n.text("failure.unknown") }
}

/// The access to the string catalogs.
///
/// The strings of the app are in `Localizable.strings` and in
///`Localizable.ko.strings`. The access is in one place, so a string that is
/// missing from a catalog shows the key and not an empty field.
enum L10n {
    /// The table of the strings.
    static let table = "Localizable"

    /// The string of a key.
    static func text(_ key: String, _ argument: String? = nil) -> String {
        if let argument {
            return String(format: NSLocalizedString(key, tableName: table, comment: ""), argument)
        }
        return NSLocalizedString(key, tableName: table, comment: "")
    }

    /// The string of a key with two arguments.
    ///
    /// The arguments are placed with the numbered form of the format, so
    /// the order of the words can differ between the two languages.
    static func text(_ key: String, _ first: String, _ second: String) -> String {
        String(
            format: NSLocalizedString(key, tableName: table, comment: ""),
            first, second
        )
    }
}
