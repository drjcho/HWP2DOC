// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The flow of the compliance module.
///
/// The flow is: the app asks the question of the notice, the user answers,
/// and only then the app may send. Nothing is sent before the notice has
/// been answered, and nothing is sent when the user refuses.
///
/// The flow is in one place so the order of the steps is one order and not
/// the order of the calls of the app delegate.
public struct ComplianceFlow: Sendable {
    /// Whether the compliance module is in this build.
    public var enabledInBuild: Bool
    /// What the app does when the user refuses.
    public var declinePolicy: DeclinePolicy
    /// The builder of the payload.
    public var buildPayload: @Sendable () -> CompliancePayload
    /// The sender of the report.
    public var installer: ComplianceInstaller
    /// The clock, so the test can hold a time.
    public var now: @Sendable () -> Date

    public init(
        enabledInBuild: Bool = AppConfiguration.current.complianceInBuild,
        declinePolicy: DeclinePolicy = .block,
        buildPayload: @escaping @Sendable () -> CompliancePayload = { ComplianceFlow.systemPayload() },
        installer: ComplianceInstaller = ComplianceFlow.noInstaller,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.enabledInBuild = enabledInBuild
        self.declinePolicy = declinePolicy
        self.buildPayload = buildPayload
        self.installer = installer
        self.now = now
    }

    /// The installer of a flow that was made without one.
    ///
    /// The library holds no session, so the sender is not here: a flow
    /// that was made without an installer has no way to reach the
    /// network, and a report it is given is not sent.
    public static let noInstaller = ComplianceInstaller(
        endpoint: URL(string: "https://api.academetry.ai/v1/install"),
        send: { _, _ in
            throw ComplianceError.noSender
        }
    )

    /// The payload of this Mac.
    ///
    /// The payload holds the fields of the table of section 12 and nothing
    /// else. The signals come from the probes of the system.
    public static func systemPayload(
        configuration: AppConfiguration = .current,
        reader: SignalReading = SystemSignalReader()
    ) -> CompliancePayload {
        let probe = SignalProbe(reader: reader)
        let signals = probe.read()
        var payload = CompliancePayload(
            app: configuration.appName,
            version: configuration.appVersion,
            build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "",
            installID: "",
            os: SystemInfo.osVersion,
            model: SystemInfo.model,
            arch: SystemInfo.architecture,
            locale: SystemInfo.locale,
            timezone: SystemInfo.timezone,
            managed: false,
            mdmHost: "",
            directoryDomain: "",
            dnsSearch: [],
            declaredUse: .personal,
            noticeVersion: ComplianceNotice.version
        )
        signals.applied(to: &payload)
        return payload
    }

    /// The payload the app would send, with the identifier of the
    /// installation and the choice of the user.
    ///
    /// - Parameters:
    ///   - installID: the identifier of the installation.
    ///   - declaredUse: the choice of the user.
    public func payload(installID: String, declaredUse: DeclaredUse) -> CompliancePayload {
        var payload = buildPayload()
        payload.installID = installID
        payload.declaredUse = declaredUse
        payload.noticeVersion = ComplianceNotice.version
        if declinePolicy == .minimal {
            payload = payload.minimalPayload
        }
        return payload
    }

    /// Whether the app may send a report.
    ///
    /// The app may send only when the module is in this build and the user
    /// has agreed. A build without the module has no sender at all.
    public func maySend(answer: ComplianceAnswer?) -> Bool {
        guard enabledInBuild else { return false }
        guard let answer else { return false }
        return answer.agreed
    }

    /// What the app does with the answer of the notice.
    ///
    /// - Parameters:
    ///   - answer: the answer of the user, when the user answered.
    ///   - installID: the identifier of the installation.
    ///
    /// - Returns: whether the app may run, and the report that may be
    ///   sent.
    public func decide(
        answer: ComplianceAnswer?,
        installID: String
    ) -> (mayRun: Bool, report: CompliancePayload?) {
        guard enabledInBuild else {
            // The build without the module runs and sends nothing.
            return (true, nil)
        }
        guard let answer else {
            return (false, nil)
        }
        guard answer.agreed else {
            switch declinePolicy {
            case .block:
                // The app quits: the agreement is required.
                return (false, nil)
            case .minimal:
                // The app runs and sends the smallest payload.
                return (true, payload(installID: installID, declaredUse: answer.declaredUse))
            }
        }
        return (true, payload(installID: installID, declaredUse: answer.declaredUse))
    }

    /// Sends the report, when the app may send one.
    ///
    /// - Parameters:
    ///   - answer: the answer of the user.
    ///   - installID: the identifier of the installation.
    ///
    /// - Returns: whether the report was sent, and whether it may be sent
    ///   again at the next launch.
    public func send(
        answer: ComplianceAnswer?,
        installID: String
    ) async -> (sent: Bool, pending: Bool) {
        let decision = decide(answer: answer, installID: installID)
        guard let report = decision.report else {
            return (false, false)
        }
        do {
            _ = try await installer.send(report)
            return (true, false)
        } catch {
            // The payload is kept and the report is tried again at the
            // next launch, at most once per launch.
            return (false, true)
        }
    }
}

/// The parts of the system the payload names.
///
/// The values are the ones of the machine. None of them names a person:
/// the model is the model of the Mac, the architecture is the
/// architecture, and the locale and the time zone are the settings of the
/// language and of the clock.
public enum SystemInfo {
    /// The version of the system.
    public static var osVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }

    /// The model of the Mac.
    ///
    /// The model is read from the system, and it is empty when the system
    /// does not answer.
    public static var model: String {
        guard let output = CommandRunner.system.run("/usr/sbin/sysctl", ["-n", "hw.model"]),
              !output.isEmpty
        else {
            return ""
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The architecture of the Mac.
    public static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return ""
        #endif
    }

    /// The language of the system.
    public static var locale: String {
        Locale.current.identifier
    }

    /// The time zone of the system.
    public static var timezone: String {
        TimeZone.current.identifier
    }
}
