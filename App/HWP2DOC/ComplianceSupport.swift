// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import AppKit
import Hwp2docApp

/// Whether the compliance module is in this build.
///
/// The module is behind the build setting
/// `COMPLIANCE_ENABLED`, and the code path is compiled out rather than
/// merely disabled at run time.
///
/// The condition is set by the build, so a build without it carries no
/// sender at all: the app has no code that could make the request of the
/// report of the installation.
public enum ComplianceSupport {
    /// Whether the compliance module is in this build.
    public static let enabled: Bool = {
        #if COMPLIANCE_ENABLED
        return true
        #else
        return false
        #endif
    }()

    /// The payload of this Mac.
    ///
    /// A build without the module has no payload: the panel has no
    /// disclosure, and the app sends nothing.
    public static func payload() -> CompliancePayload {
        #if COMPLIANCE_ENABLED
        return ComplianceFlow.systemPayload()
        #else
        return CompliancePayload(
            app: AppConfiguration.current.appName,
            version: AppConfiguration.current.appVersion,
            build: "",
            installID: "",
            os: "",
            model: "",
            arch: "",
            locale: "",
            timezone: "",
            managed: false,
            mdmHost: "",
            directoryDomain: "",
            dnsSearch: [],
            declaredUse: .personal,
            noticeVersion: ComplianceNotice.version
        )
        #endif
    }

    /// The installer of the report.
    ///
    /// The session lives here, in the app target, and not in the library:
    /// the library of the app holds no session, and the request of the
    /// report is the second request of the app next to the check of a
    /// newer version.
    ///
    /// The session is created for the one request and is thrown away after
    /// the answer, so no cookie of the request is kept. The validation of
    /// the certificate is the one of the system: there is no pinning.
    public static func installer() -> ComplianceInstaller {
        #if COMPLIANCE_ENABLED
        let configuration = AppConfiguration.current
        let agent = "\(configuration.appName)/\(configuration.appVersion)"
        return ComplianceInstaller(send: { url, body in
            try await post(url: url, body: body, userAgent: agent)
        })
        #else
        return ComplianceFlow.noInstaller
        #endif
    }

    /// Sends the request of the report.
    ///
    /// The request carries no cookie and no header beyond the type of the
    /// content and the name of the app.
    private static func post(url: URL, body: Data, userAgent: String) async throws -> Int {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData

        // The session is an ephemeral one, so it holds no cookie and
        // accepts none: the request carries no cookie and the answer
        // leaves none behind.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse {
            _ = data
            return http.statusCode
        }
        return 0
    }

    /// Sends the report of the installation.
    ///
    /// A build without the module does nothing here: there is no code
    /// that could make the request.
    ///
    /// - Parameters:
    ///   - answer: the answer of the user.
    ///   - installID: the identifier of the installation.
    ///   - onFailure: called when the report failed and is waiting to be
    ///   sent again at the next launch.
    public static func sendInstallReport(
        answer: ComplianceAnswer,
        installID: String,
        onFailure: @escaping @Sendable () -> Void
    ) async {
        #if COMPLIANCE_ENABLED
        let flow = ComplianceFlow(installer: installer())
        let result = await flow.send(answer: answer, installID: installID)
        if result.pending {
            onFailure()
        }
        #else
        return
        #endif
    }
}
