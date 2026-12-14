// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import XCTest
@testable import Hwp2docApp

/// The rule of quitting of section 11.
///
/// The rule is in the library, so it is tested without a screen.
final class QuitRuleTests: XCTestCase {
    /// The rule of the windows of the app.
    ///
    /// The windows themselves are AppKit and cannot be made here, so the
    /// rule is asked with the counts the app would hold.
    func testTheAppQuitsWhenItsLastWindowIsGone() {
        XCTAssertTrue(QuitRule.mayQuit(windowCount: 0, settingsWindowIsOpen: false, hasPendingWork: false))
    }

    func testTheAppStaysWhileAWindowIsOpen() {
        XCTAssertFalse(QuitRule.mayQuit(windowCount: 1, settingsWindowIsOpen: false, hasPendingWork: false))
    }

    func testTheAppStaysWhileTheSettingsWindowIsOpen() {
        XCTAssertFalse(QuitRule.mayQuit(windowCount: 0, settingsWindowIsOpen: true, hasPendingWork: false))
    }

    func testTheAppStaysWhileAFileIsWaitingToBeConverted() {
        XCTAssertFalse(QuitRule.mayQuit(windowCount: 0, settingsWindowIsOpen: false, hasPendingWork: true))
    }

    /// The first launch holds windows that are not result panels.
    ///
    /// The app quit in the middle of the first launch because macOS was
    /// asked to quit the app when the last window of any kind was closed,
    /// and the font setup panel was that window.
    func testTheFirstLaunchHoldsTheApp() {
        XCTAssertFalse(QuitRule.mayQuit(windowCount: 0, settingsWindowIsOpen: false, hasPendingWork: true))
    }

    /// An app that showed no window stays.
    ///
    /// The app quits when its last window is closed. An app that was
    /// opened from the Dock with no document showed no window, so it
    /// stays and the user reaches the settings through the menu.
    func testAnAppWithoutAWindowStays() {
        XCTAssertFalse(
            QuitRule.mayQuit(
                windowCount: 0,
                settingsWindowIsOpen: false,
                hasPendingWork: false,
                showedWindow: false
            )
        )
    }

    func testAnAppWithAWindowQuits() {
        XCTAssertTrue(
            QuitRule.mayQuit(
                windowCount: 0,
                settingsWindowIsOpen: false,
                hasPendingWork: false,
                showedWindow: true
            )
        )
    }

    /// The app quits after the last result panel is closed.
    ///
    /// The specification says so in words. Testing found that the app also
    /// quit when a failure panel was closed and when the password prompt
    /// was cancelled, so the file that was in hand was lost and the app
    /// could not take the next file.
    func testTheAppQuitsAfterTheLastResultPanelIsClosed() {
        XCTAssertTrue(
            QuitRule.mayQuit(
                windowCount: 0,
                settingsWindowIsOpen: false,
                hasPendingWork: false,
                showedWindow: true,
                resultPanelWasClosed: true
            )
        )
    }

    /// A failure panel is not a result panel.
    func testTheAppStaysAfterAFailurePanelIsClosed() {
        XCTAssertFalse(
            QuitRule.mayQuit(
                windowCount: 0,
                settingsWindowIsOpen: false,
                hasPendingWork: false,
                showedWindow: true,
                resultPanelWasClosed: false
            )
        )
    }

    /// A cancelled password prompt is not a result panel.
    func testTheAppStaysAfterThePasswordPromptIsCancelled() {
        XCTAssertFalse(
            QuitRule.mayQuit(
                windowCount: 0,
                settingsWindowIsOpen: false,
                hasPendingWork: false,
                showedWindow: true,
                resultPanelWasClosed: false
            )
        )
    }
}
