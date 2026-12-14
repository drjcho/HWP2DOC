// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The values of the product that are kept in one place.
///
/// The specification asks for the bundle identifier, the app name,
/// the domain, the API server and the contact address to be kept in one
/// configuration file. The type is the file: there is no second copy of any
/// of these values anywhere else in the repository.
public struct AppConfiguration: Equatable, Sendable {
    /// The name of the app, as it appears in the menu bar and in the
    /// settings window.
    public var appName: String
    /// The bundle identifier of the app.
    public var bundleIdentifier: String
    /// The web site of the product.
    public var webSite: String
    /// The address of the API server.
    public var apiServer: String
    /// The address to write to about the app.
    public var contactAddress: String
    /// The version of the app.
    public var appVersion: String

    public init(
        appName: String = "HWP2DOC",
        bundleIdentifier: String = "ai.academetry.hwp2doc",
        webSite: String = "https://academetry.ai",
        apiServer: String = "https://api.academetry.ai",
        contactAddress: String = "app@academetry.ai",
        appVersion: String = "1.0.0"
    ) {
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.webSite = webSite
        self.apiServer = apiServer
        self.contactAddress = contactAddress
        self.appVersion = appVersion
    }

    /// The configuration of the product.
    public static let current = AppConfiguration()

    /// The URL of the update file the update check fetches.
    ///
    /// The update check fetches one small JSON file from the web site of the
    /// product. The path is fixed here so the check and the documentation
    /// name the same file.
    public var updateFileURL: URL {
        URL(string: webSite + "/hwp2doc/latest.json") ?? URL(string: webSite)!
    }

    /// Whether the update check is in this build.
    ///
    /// The check is behind a build setting, so the development build does
    /// not make the request even when the setting of the app is on: the
    /// check must not fire on a development Mac.
    ///
    /// The value comes from the `Info.plist` of the bundle, where the
    /// build setting is written as `UpdateCheckEnabled`.
    public var updateCheckInBuild: Bool {
        BuildFlag.value(forInfoKey: "UpdateCheckEnabled")
    }

    /// Whether the compliance module is in this build.
    ///
    /// The module is behind the build setting `COMPLIANCE_ENABLED`, which
    /// is off in the published build. The value comes from the
    /// `Info.plist` of the bundle, where the build setting is written as
    /// `ComplianceEnabled`.
    public var complianceInBuild: Bool {
        BuildFlag.value(forInfoKey: "ComplianceEnabled")
    }
}

/// A flag of the build, read from the `Info.plist` of the bundle.
///
/// The build settings of the app are written into the `Info.plist` as
/// they are, so a flag that is not there is off.
public enum BuildFlag {
    /// Whether the flag is on in this build.
    ///
    /// - Parameter forInfoKey: the key of the flag in the `Info.plist`.
    /// - Returns: whether the flag is on.
    public static func value(forInfoKey key: String) -> Bool {
        if let value = Bundle.main.object(forInfoDictionaryKey: key) as? Bool {
            return value
        }
        if let value = Bundle.main.object(forInfoDictionaryKey: key) as? String {
            return value == "YES" || value == "true" || value == "1"
        }
        return false
    }
}

/// The type of the document the app converts.
public enum DocumentType {
    /// The type identifier of the HWPX document.
    ///
    /// The app does not own the format, so the type is declared as an
    /// imported type identifier. Hancom Office is not installed on the
    /// development Mac, so the identifier could not be read from its
    /// `Info.plist`. The identifier of the Hancom family is used instead,
    /// as recorded in the tests.
    public static let hwpx = "ai.academetry.hwpx"

    /// The filename extension of the document.
    public static let hwpxExtension = "hwpx"

    /// The type identifier of the binary HWP 5.0 document. The app reads
    /// it into the same model as an HWPX document, so the two are handled
    /// the same from the first step on.
    public static let hwp = "ai.academetry.hwp"

    /// The filename extension of the binary document.
    public static let hwpExtension = "hwp"

    /// The type identifiers of every document the app converts.
    public static let sources = [hwpx, hwp]

    /// The type identifier of the DOCX document.
    public static let docx = "org.openxmlformats.wordprocessingml.document"

    /// The type identifier of the PDF document.
    public static let pdf = "com.adobe.pdf"
}
