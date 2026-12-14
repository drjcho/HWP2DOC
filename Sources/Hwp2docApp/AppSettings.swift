// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The settings of the app. Section 11, the settings window.
///
/// The settings live in the user defaults of the app. The remembered output
/// choice, the memo handling, the update check and the state of the first
/// launch panels are the four values the window shows.
public struct AppSettings: Equatable, Sendable {
    /// The output format the user remembered, when there is one.
    public var rememberedFormat: OutputFormat?
    /// How the memos are handled in the PDF.
    public var memoHandling: MemoHandling
    /// Whether the app checks for a newer version.
    public var updateCheckEnabled: Bool
    /// Whether the license and privacy notice has been answered.
    public var noticeAnswered: Bool
    /// Whether the font setup panel has run.
    public var fontSetupDone: Bool
    /// The date of the last update check.
    public var lastUpdateCheck: Date?
    /// The install id of this installation.
    ///
    /// The install id is a random identifier the app keeps. It is not tied to
    /// the person or the Mac.
    public var installID: String

    public init(
        rememberedFormat: OutputFormat? = nil,
        memoHandling: MemoHandling = .omit,
        updateCheckEnabled: Bool = true,
        noticeAnswered: Bool = false,
        fontSetupDone: Bool = false,
        lastUpdateCheck: Date? = nil,
        installID: String = ""
    ) {
        self.rememberedFormat = rememberedFormat
        self.memoHandling = memoHandling
        self.updateCheckEnabled = updateCheckEnabled
        self.noticeAnswered = noticeAnswered
        self.fontSetupDone = fontSetupDone
        self.lastUpdateCheck = lastUpdateCheck
        self.installID = installID
    }
}

/// The store the settings live in.
///
/// The protocol keeps the rules of the settings testable without a user
/// defaults database: the rules are about what the store holds, not about
/// where it holds it.
public protocol SettingsStoring: AnyObject {
    /// The remembered output format, when there is one.
    func rememberedFormat() -> OutputFormat?
    /// Remembers an output format, or forgets it when the format is nil.
    func setRememberedFormat(_ format: OutputFormat?)
    /// How the memos are handled in the PDF.
    func memoHandling() -> MemoHandling
    /// Sets how the memos are handled in the PDF.
    func setMemoHandling(_ handling: MemoHandling)
    /// Whether the app checks for a newer version.
    func updateCheckEnabled() -> Bool
    /// Turns the update check on or off.
    func setUpdateCheckEnabled(_ enabled: Bool)
    /// Whether the license and privacy notice has been answered.
    func noticeAnswered() -> Bool
    /// Records that the notice has been answered.
    func setNoticeAnswered(_ answered: Bool)
    /// Whether the font setup panel has run.
    func fontSetupDone() -> Bool
    /// Records that the font setup panel has run.
    func setFontSetupDone(_ done: Bool)
    /// The date of the last update check.
    func lastUpdateCheck() -> Date?
    /// Records the date of the last update check.
    func setLastUpdateCheck(_ date: Date?)
    /// The install id of this installation.
    func installID() -> String
    /// Whether a report of the installation is waiting to be sent.
    func pendingInstallReport() -> Bool
    /// Records that a report of the installation is waiting, or that it
    /// has been sent.
    func setPendingInstallReport(_ pending: Bool)
}

/// The settings store of the app, on the user defaults of the app.
public final class UserDefaultsSettingsStore: SettingsStoring {
    private enum Key {
        static let rememberedFormat = "settings.rememberedFormat"
        static let memoHandling = "settings.memoHandling"
        static let updateCheckEnabled = "settings.updateCheckEnabled"
        static let noticeAnswered = "settings.noticeAnswered"
        static let fontSetupDone = "settings.fontSetupDone"
        static let lastUpdateCheck = "settings.lastUpdateCheck"
        static let installID = "settings.installID"
        static let pendingInstallReport = "settings.pendingInstallReport"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func rememberedFormat() -> OutputFormat? {
        guard let raw = defaults.string(forKey: Key.rememberedFormat) else { return nil }
        return OutputFormat(rawValue: raw)
    }

    public func setRememberedFormat(_ format: OutputFormat?) {
        defaults.set(format?.rawValue, forKey: Key.rememberedFormat)
    }

    public func memoHandling() -> MemoHandling {
        guard let raw = defaults.string(forKey: Key.memoHandling),
              let handling = MemoHandling(rawValue: raw) else { return .omit }
        return handling
    }

    public func setMemoHandling(_ handling: MemoHandling) {
        defaults.set(handling.rawValue, forKey: Key.memoHandling)
    }

    public func updateCheckEnabled() -> Bool {
        // The update check is off until it is turned on. The update check
        // is off in the development build, so the
        // default is off and the settings window turns it on. The build
        // setting is read by the app, which is where the bundle lives.
        if defaults.object(forKey: Key.updateCheckEnabled) == nil {
            return false
        }
        return defaults.bool(forKey: Key.updateCheckEnabled)
    }

    public func setUpdateCheckEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Key.updateCheckEnabled)
    }

    public func noticeAnswered() -> Bool {
        defaults.bool(forKey: Key.noticeAnswered)
    }

    public func setNoticeAnswered(_ answered: Bool) {
        defaults.set(answered, forKey: Key.noticeAnswered)
    }

    public func fontSetupDone() -> Bool {
        defaults.bool(forKey: Key.fontSetupDone)
    }

    public func setFontSetupDone(_ done: Bool) {
        defaults.set(done, forKey: Key.fontSetupDone)
    }

    public func lastUpdateCheck() -> Date? {
        defaults.object(forKey: Key.lastUpdateCheck) as? Date
    }

    public func setLastUpdateCheck(_ date: Date?) {
        defaults.set(date, forKey: Key.lastUpdateCheck)
    }

    public func installID() -> String {
        if let existing = defaults.string(forKey: Key.installID), !existing.isEmpty {
            return existing
        }
        let fresh = InstallID.make()
        defaults.set(fresh, forKey: Key.installID)
        return fresh
    }

    public func pendingInstallReport() -> Bool {
        defaults.bool(forKey: Key.pendingInstallReport)
    }

    public func setPendingInstallReport(_ pending: Bool) {
        defaults.set(pending, forKey: Key.pendingInstallReport)
    }
}

/// The install id of an installation.
///
/// The id is a random string. It carries no information about the person or
/// the Mac, so it cannot be traced back to either.
public enum InstallID {
    /// Makes a new install id.
    public static func make() -> String {
        let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        var characters: [Character] = []
        for _ in 0..<32 {
            characters.append(alphabet.randomElement() ?? "0")
        }
        return String(characters)
    }
}

/// The state of the first launch sequence.
///
/// Section 11: two panels appear before any conversion, each shown once.
/// The license and privacy notice comes first. Until it is answered the app
/// makes no network request of any kind.
public enum FirstLaunchStep: Equatable, Sendable {
    /// Nothing is left of the first launch sequence.
    case none
    /// The license and privacy notice is to be shown.
    case notice
    /// The font setup panel is to be shown.
    case fontSetup

    /// The next step of the sequence, given what has been done.
    ///
    /// - Parameters:
    ///   - noticeAnswered: whether the notice has been answered.
    ///   - fontSetupDone: whether the font setup panel has run.
    public static func next(noticeAnswered: Bool, fontSetupDone: Bool) -> FirstLaunchStep {
        if !noticeAnswered { return .notice }
        if !fontSetupDone { return .fontSetup }
        return .none
    }
}
