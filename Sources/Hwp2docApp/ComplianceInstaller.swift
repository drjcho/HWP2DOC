// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// What the app does when the user refuses the notice.
///
/// Owner decision D2: the app needs the agreement to run. The shipped
/// behaviour is `block`: the notice explains that the agreement is
/// required and the app quits.
///
/// `minimal` is the fallback that is not shipped. It is kept in case a
/// legal review asks for a build that does not quit: the app runs and
/// sends only the name of the app, the version, the identifier of the
/// installation and the version of the notice.
public enum DeclinePolicy: String, Equatable, Sendable, CaseIterable {
    /// The app quits when the notice is refused. This is the shipped
    /// behaviour.
    case block
    /// The app runs and sends the smallest payload. This is not shipped.
    case minimal
}

/// The version of the notice.
///
/// The version changes when the text of the notice changes. The server
/// uses it to know which text the user has seen.
public enum ComplianceNotice {
    /// The version of the notice.
    public static let version = "1"

    /// The number of days of the evaluation period of the license choice.
    ///
    /// Owner decision D4: thirty days, then a reminder at each launch. The
    /// app never locks.
    public static let evaluationDays = 30
}

/// The answer of the notice of the first launch.
///
/// The answer is the choice of the user and whether the user agreed.
public struct ComplianceAnswer: Equatable, Sendable {
    /// Whether the user agreed.
    public var agreed: Bool
    /// The choice of the user.
    public var declaredUse: DeclaredUse

    public init(agreed: Bool, declaredUse: DeclaredUse) {
        self.agreed = agreed
        self.declaredUse = declaredUse
    }
}

/// The failure of the install report.
public enum ComplianceError: Error, Equatable, Sendable {
    /// The server answered with a status that is not a success.
    case badStatus(Int)
    /// The report could not be built.
    case noPayload
    /// There is no sender, so the report could not be sent.
    ///
    /// The library holds no session of its own, so a flow that was made
    /// without an installer has no way to reach the network.
    case noSender
}

/// The sender of the install report.
///
/// The report is one HTTPS request of a small JSON object. The request
/// carries no cookie and no header beyond the type of the content and the
/// name of the app. The validation of the certificate is the one of the
/// system: there is no pinning, because a pinned certificate is a
/// certificate that has to be replaced when it ends.
///
/// The library holds no session of its own. The sender is given to the
/// installer, so the request lives in the app target and the library stays
/// free of any network code.
public struct ComplianceInstaller: Sendable {
    /// The endpoint of the report.
    ///
    /// The address is the constant of the configuration, and the path is
    /// the one of the service of section 12.
    public var endpoint: URL
    /// The name and the version of the app, which the user agent carries.
    public var appName: String
    public var appVersion: String
    /// The sender of the request, so the test does not touch the network.
    public var send: @Sendable (URL, Data) async throws -> Int

    /// The name of the app and the version, which the user agent carries.
    ///
    /// The header names the app and nothing else: no identifier, no
    /// version of the system, no address.
    public var userAgent: String {
        "\(appName)/\(appVersion)"
    }

    /// An installer that sends with the given sender.
    ///
    /// - Parameters:
    ///   - endpoint: the endpoint of the report.
    ///   - appName: the name of the app.
    ///   - appVersion: the version of the app.
    ///   - send: the sender of the request.
    public init(
        endpoint: URL? = nil,
        appName: String = AppConfiguration.current.appName,
        appVersion: String = AppConfiguration.current.appVersion,
        send: @escaping @Sendable (URL, Data) async throws -> Int
    ) {
        let configuration = AppConfiguration.current
        self.endpoint = endpoint ?? configuration.installEndpoint
        self.appName = appName
        self.appVersion = appVersion
        self.send = send
    }

    /// Sends the payload to the service.
    ///
    /// The body is the JSON object of the payload. The request is made
    /// once: the app does not try again in the same launch, because a
    /// second try would be a second request of the same report.
    ///
    /// - Parameter payload: the payload of the report.
    /// - Returns: whether the report was taken.
    public func send(_ payload: CompliancePayload) async throws -> Bool {
        let body = try JSONSerialization.data(
            withJSONObject: payload.jsonObject,
            options: [.sortedKeys]
        )
        let status = try await send(endpoint, body)
        guard (200..<300).contains(status) else {
            throw ComplianceError.badStatus(status)
        }
        return true
    }
}

extension AppConfiguration {
    /// The endpoint of the install report.
    ///
    /// The address of the server is one constant and the path is the one
    /// of the service of section 12.
    public var installEndpoint: URL {
        URL(string: apiServer + "/v1/install") ?? URL(string: apiServer)!
    }
}
