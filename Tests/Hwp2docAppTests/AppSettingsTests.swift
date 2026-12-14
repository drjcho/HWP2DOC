// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The settings of the app. Section 11, the settings window.
final class AppSettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        suiteName = "hwp2doc.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        // The system keeps an empty file for the domain; it goes too, so the
        // tests leave nothing behind in the preferences folder.
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let file = library.appendingPathComponent("Preferences/\(suiteName!).plist")
        try? FileManager.default.removeItem(at: file)
    }

    func testThereIsNoRememberedChoiceAtTheStart() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        XCTAssertNil(store.rememberedFormat())
    }

    func testAChoiceIsRememberedAndCleared() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        store.setRememberedFormat(.docx)
        XCTAssertEqual(store.rememberedFormat(), .docx)
        store.setRememberedFormat(nil)
        XCTAssertNil(store.rememberedFormat())
    }

    func testTheMemoHandlingHasADefault() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        XCTAssertEqual(store.memoHandling(), .omit)
        store.setMemoHandling(.appendix)
        XCTAssertEqual(store.memoHandling(), .appendix)
    }

    func testTheUpdateCheckIsOffUntilItIsTurnedOn() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        XCTAssertFalse(store.updateCheckEnabled(), "the update check must be off in the development build")
        store.setUpdateCheckEnabled(true)
        XCTAssertTrue(store.updateCheckEnabled())
        store.setUpdateCheckEnabled(false)
        XCTAssertFalse(store.updateCheckEnabled())
    }

    func testTheNoticeIsNotAnsweredAtTheStart() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        XCTAssertFalse(store.noticeAnswered())
        store.setNoticeAnswered(true)
        XCTAssertTrue(store.noticeAnswered())
    }

    func testTheInstallIDIsMadeOnceAndKept() {
        let store = UserDefaultsSettingsStore(defaults: defaults)
        let first = store.installID()
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(store.installID(), first)
    }

    func testTwoInstallIDsAreNotTheSame() {
        XCTAssertNotEqual(InstallID.make(), InstallID.make())
    }
}

/// The first launch sequence. Section 11.
final class FirstLaunchTests: XCTestCase {
    func testTheNoticeComesFirst() {
        XCTAssertEqual(
            FirstLaunchStep.next(noticeAnswered: false, fontSetupDone: false),
            .notice
        )
    }

    func testTheFontSetupComesAfterTheNotice() {
        XCTAssertEqual(
            FirstLaunchStep.next(noticeAnswered: true, fontSetupDone: false),
            .fontSetup
        )
    }

    func testNothingIsLeftWhenBothPanelsHaveRun() {
        XCTAssertEqual(
            FirstLaunchStep.next(noticeAnswered: true, fontSetupDone: true),
            .none
        )
    }

    func testTheNoticeIsShownEvenWhenTheFontSetupHasRun() {
        XCTAssertEqual(
            FirstLaunchStep.next(noticeAnswered: false, fontSetupDone: true),
            .notice
        )
    }
}

/// The update check. Section 11.
final class UpdateCheckTests: XCTestCase {
    private func makePayload(version: String) -> Data {
        Data("{\"version\":\"\(version)\",\"downloadPage\":\"https://academetry.ai/download\"}".utf8)
    }

    func testANewerVersionIsFound() {
        let check = UpdateCheck(
            runningVersion: "1.0.0",
            now: { Date() },
            fetch: { _ in self.makePayload(version: "1.2.0") }
        )
        XCTAssertEqual(check.run(lastCheck: nil)?.version, "1.2.0")
    }

    func testTheSameVersionIsNotAnUpdate() {
        let check = UpdateCheck(
            runningVersion: "1.0.0",
            now: { Date() },
            fetch: { _ in self.makePayload(version: "1.0.0") }
        )
        XCTAssertNil(check.run(lastCheck: nil))
    }

    func testAnOlderVersionIsNotAnUpdate() {
        let check = UpdateCheck(
            runningVersion: "1.2.0",
            now: { Date() },
            fetch: { _ in self.makePayload(version: "1.1.0") }
        )
        XCTAssertNil(check.run(lastCheck: nil))
    }

    func testTheCheckRunsAtMostOnceADay() {
        var fetched = 0
        let check = UpdateCheck(
            runningVersion: "1.0.0",
            now: { Date(timeIntervalSince1970: 1_000_000) },
            fetch: { _ in
                fetched += 1
                return self.makePayload(version: "2.0.0")
            }
        )
        // A day ago is a day ago: the check runs.
        let aDayAgo = Date(timeIntervalSince1970: 1_000_000 - 24 * 3600)
        XCTAssertNotNil(check.run(lastCheck: aDayAgo))
        XCTAssertEqual(fetched, 1)
        // The app records the time of the check, so the next call carries
        // that time and the check does not run again on the same day.
        let justNow = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(check.run(lastCheck: justNow))
        XCTAssertEqual(fetched, 1)
    }

    func testTheCheckDoesNotRunWithinTheDay() {
        var fetched = 0
        let check = UpdateCheck(
            runningVersion: "1.0.0",
            now: { Date(timeIntervalSince1970: 1_000_000) },
            fetch: { _ in
                fetched += 1
                return self.makePayload(version: "2.0.0")
            }
        )
        let hoursAgo = Date(timeIntervalSince1970: 1_000_000 - 23 * 3600)
        XCTAssertNil(check.run(lastCheck: hoursAgo))
        XCTAssertEqual(fetched, 0, "the check must not run more than once a day")
    }

    func testTheCheckRunsAgainAfterADay() {
        let check = UpdateCheck(
            runningVersion: "1.0.0",
            now: { Date(timeIntervalSince1970: 1_000_000) },
            fetch: { _ in self.makePayload(version: "2.0.0") }
        )
        let twoDaysAgo = Date(timeIntervalSince1970: 1_000_000 - 25 * 3600)
        XCTAssertNotNil(check.run(lastCheck: twoDaysAgo))
    }

    func testAFailedFetchIsNotAnUpdate() {
        let check = UpdateCheck(
            runningVersion: "1.0.0",
            now: { Date() },
            fetch: { _ in throw UpdateCheckError.badStatus(500) }
        )
        XCTAssertNil(check.run(lastCheck: nil))
    }

    func testTheVersionIsComparedByItsNumbers() {
        let update = AvailableUpdate(version: "1.10.0", downloadPage: "")
        XCTAssertTrue(update.isNewer(than: "1.9.0"))
        XCTAssertFalse(update.isNewer(than: "1.10.0"))
        XCTAssertTrue(AvailableUpdate(version: "2.0.0", downloadPage: "").isNewer(than: "1.99.99"))
        XCTAssertFalse(AvailableUpdate(version: "1.0", downloadPage: "").isNewer(than: "1.0.0"))
    }
}

/// The font setup. Section 11.
final class FontSetupTests: XCTestCase {
    func testTheBundledFontNamesAreTheFourNanumFiles() {
        XCTAssertEqual(FontSetup.bundledFontNames.count, 4)
        XCTAssertTrue(FontSetup.bundledFontNames.contains("NanumGothic.ttf"))
        XCTAssertTrue(FontSetup.bundledFontNames.contains("NanumMyeongjoBold.ttf"))
    }

    func testTheSetupCopiesTheFontsIntoTheFolder() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-fonts-\(UUID().uuidString)")
        let source = root.appendingPathComponent("bundle")
        let target = root.appendingPathComponent("user-fonts")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        for name in FontSetup.bundledFontNames {
            try Data("fake font \(name)".utf8).write(to: source.appendingPathComponent(name))
        }
        defer { try? FileManager.default.removeItem(at: root) }

        let outcome = FontSetup.install(bundledIn: source, into: target)
        XCTAssertNil(outcome.failure)
        XCTAssertEqual(outcome.installed.count, 4)
        for name in FontSetup.bundledFontNames {
            XCTAssertTrue(FileManager.default.fileExists(atPath: target.appendingPathComponent(name).path))
        }
    }

    func testTheSetupDoesNothingWhenTheFontIsAlreadyThere() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("hwp2doc-fonts-\(UUID().uuidString)")
        let source = root.appendingPathComponent("bundle")
        let target = root.appendingPathComponent("user-fonts")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        for name in FontSetup.bundledFontNames {
            try Data("fake font \(name)".utf8).write(to: source.appendingPathComponent(name))
            try Data("old".utf8).write(to: target.appendingPathComponent(name))
        }
        defer { try? FileManager.default.removeItem(at: root) }

        let outcome = FontSetup.install(bundledIn: source, into: target)
        XCTAssertNil(outcome.failure)
        XCTAssertTrue(outcome.installed.isEmpty)
        XCTAssertEqual(outcome.alreadyPresent.count, 4)
        XCTAssertEqual(try String(contentsOf: target.appendingPathComponent("NanumGothic.ttf"), encoding: .utf8), "old")
    }

    func testTheUserFontFolderIsInTheLibraryOfTheUser() {
        let folder = FontSetup.userFontFolder
        XCTAssertTrue(folder.path.hasSuffix("/Library/Fonts"), folder.path)
        XCTAssertFalse(folder.path.hasPrefix("/Library/Fonts"), "the system folder must never be written to")
    }
}

/// The configuration of the product. Section 11.
final class AppConfigurationTests: XCTestCase {
    func testTheBundleIdentifierIsTheOneOfTheProduct() {
        XCTAssertEqual(AppConfiguration.current.bundleIdentifier, "ai.academetry.hwp2doc")
    }

    func testTheWebSiteIsTheOneOfTheProduct() {
        XCTAssertEqual(AppConfiguration.current.webSite, "https://academetry.ai")
    }

    func testTheUpdateFileIsOnTheWebSiteOfTheProduct() {
        let url = AppConfiguration.current.updateFileURL
        XCTAssertEqual(url.absoluteString, "https://academetry.ai/hwp2doc/latest.json")
    }

    func testTheDocumentTypeIsAnImportedIdentifier() {
        XCTAssertEqual(DocumentType.hwpx, "ai.academetry.hwpx")
        XCTAssertEqual(DocumentType.hwp, "ai.academetry.hwp")
        XCTAssertEqual(DocumentType.hwpExtension, "hwp")
        XCTAssertEqual(DocumentType.hwpxExtension, "hwpx")
    }
}
