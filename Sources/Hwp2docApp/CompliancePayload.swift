// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The payload of the install report.
///
/// The payload holds exactly the fifteen fields of the table of section 12.
/// The type is the proof of that: a field that is not written here cannot
/// reach the server, and a field that is written here is in the table.
///
/// The fields that name a person or a Mac are not in the table and not in
/// the type. There is no login name, no full name, no Apple ID, no email
/// address, no computer name, no host name, no serial number, no hardware
/// UUID, no MAC address, no local address, no network name of the Wi Fi,
/// no file name, no file path, no document content, no document count and
/// no document password.
public struct CompliancePayload: Equatable, Sendable {
    /// The name of the app.
    public var app: String
    /// The version of the app.
    public var version: String
    /// The build of the app.
    public var build: String
    /// The identifier of the installation. It is not a name and holds
    /// nothing that names a person or a Mac.
    public var installID: String
    /// The version of the system.
    public var os: String
    /// The model of the Mac.
    public var model: String
    /// The architecture of the Mac.
    public var arch: String
    /// The language of the system.
    public var locale: String
    /// The time zone of the system.
    public var timezone: String
    /// Whether the Mac is under a management system.
    public var managed: Bool
    /// The host part of the address of the management server.
    public var mdmHost: String
    /// The domain of the directory the Mac is bound to.
    public var directoryDomain: String
    /// The search domains of the name server.
    public var dnsSearch: [String]
    /// The choice of the user: personal, organization or license.
    public var declaredUse: DeclaredUse
    /// The version of the notice the user has seen.
    public var noticeVersion: String
    /// The names of the fields this payload sends.
    ///
    /// The list is the whole of the table for the shipped payload and the
    /// four fields of the fallback for the fallback. The request holds
    /// exactly the fields of the list.
    public var fields: [String]

    /// A payload that sends every field of the table.
    public init(
        app: String,
        version: String,
        build: String,
        installID: String,
        os: String,
        model: String,
        arch: String,
        locale: String,
        timezone: String,
        managed: Bool,
        mdmHost: String,
        directoryDomain: String,
        dnsSearch: [String],
        declaredUse: DeclaredUse,
        noticeVersion: String
    ) {
        self.app = app
        self.version = version
        self.build = build
        self.installID = installID
        self.os = os
        self.model = model
        self.arch = arch
        self.locale = locale
        self.timezone = timezone
        self.managed = managed
        self.mdmHost = mdmHost
        self.directoryDomain = directoryDomain
        self.dnsSearch = dnsSearch
        self.declaredUse = declaredUse
        self.noticeVersion = noticeVersion
        self.fields = CompliancePayload.fieldNames
    }

    /// The names of the fields, in the order of the table of section 12.
    ///
    /// The server refuses a key that is not in this list, so the list is
    /// the contract with the server.
    public static let fieldNames = [
        "app",
        "version",
        "build",
        "install_id",
        "os",
        "model",
        "arch",
        "locale",
        "timezone",
        "managed",
        "mdm_host",
        "directory_domain",
        "dns_search",
        "declared_use",
        "notice_version",
    ]

    /// The names of the fields that the fallback policy sends.
    ///
    /// The fallback sends the name of the app, the version, the identifier
    /// of the installation and the version of the notice, and nothing else.
    public static let minimalFieldNames = [
        "app",
        "version",
        "install_id",
        "notice_version",
    ]

    /// The fields that are never collected, under any circumstance.
    ///
    /// The list is here so the test can hold it against the payload. A
    /// field that is not in the type cannot be in the payload, but a name
    /// that is on this list must not come back in a different spelling.
    public static let neverCollected = [
        "login_name",
        "full_name",
        "apple_id",
        "email",
        "email_address",
        "computer_name",
        "host_name",
        "hostname",
        "serial_number",
        "hardware_uuid",
        "uuid",
        "mac_address",
        "local_ip",
        "ip_address",
        "wifi_ssid",
        "ssid",
        "file_name",
        "filename",
        "file_path",
        "path",
        "document_content",
        "document_count",
        "document_password",
        "password",
    ]

    /// The payload as the JSON object of the report.
    ///
    /// The keys are the names of the table, so the object the server reads
    /// and the object the user sees in the disclosure are the same object.
    public var jsonObject: [String: Any] {
        jsonObject(fields: fields)
    }

    /// The payload as the JSON object, with only the given fields.
    ///
    /// The fallback policy sends only four fields. The fields that are not
    /// sent are not in the object at all, so a name that must not leave
    /// the Mac cannot be in the request.
    ///
    /// - Parameter fields: the names of the fields to send.
    public func jsonObject(fields: [String]) -> [String: Any] {
        let all = fullObject
        var object: [String: Any] = [:]
        for name in fields {
            guard let value = all[name] else { continue }
            object[name] = value
        }
        return object
    }

    /// The payload as the JSON object with every field of the table.
    private var fullObject: [String: Any] {
        [
            "app": app,
            "version": version,
            "build": build,
            "install_id": installID,
            "os": os,
            "model": model,
            "arch": arch,
            "locale": locale,
            "timezone": timezone,
            "managed": managed,
            "mdm_host": mdmHost,
            "directory_domain": directoryDomain,
            "dns_search": dnsSearch,
            "declared_use": declaredUse.rawValue,
            "notice_version": noticeVersion,
        ]
    }

    /// The payload as the text of the report.
    ///
    /// The keys are in the order of the table, so two payloads of two Macs
    /// can be compared by looking at them.
    public var jsonText: String {
        let object = jsonObject
        var lines: [String] = []
        lines.append("{")
        for (index, name) in fields.enumerated() {
            let value = CompliancePayload.text(of: object[name])
            let comma = index == fields.count - 1 ? "" : ","
            lines.append("  \"\(name)\": \(value)\(comma)")
        }
        lines.append("}")
        return lines.joined(separator: "\n")
    }

    /// The text of a value of the payload.
    ///
    /// A string is quoted and the characters that would break the text are
    /// escaped, so the text is a JSON document and can be read by a person
    /// and by a parser.
    private static func text(of value: Any?) -> String {
        guard let value else { return "null" }
        if let list = value as? [String] {
            let items = list.map { "\"\(escape($0))\"" }
            return "[\(items.joined(separator: ", "))]"
        }
        if let text = value as? String {
            return "\"\(escape(text))\""
        }
        if let flag = value as? Bool {
            return flag ? "true" : "false"
        }
        return String(describing: value)
    }

    /// The text of a string with the characters that break a JSON string
    /// escaped.
    private static func escape(_ text: String) -> String {
        var escaped = ""
        for character in text {
            switch character {
            case "\\": escaped += "\\\\"
            case "\"": escaped += "\\\""
            case "\n": escaped += "\\n"
            case "\r": escaped += "\\r"
            case "\t": escaped += "\\t"
            default: escaped.append(character)
            }
        }
        return escaped
    }

    /// The payload with only the fields of the fallback policy.
    ///
    /// The fallback is not shipped. It is kept in case a legal review asks
    /// for a build that sends as little as possible. The fields that are
    /// not sent are not in the request at all, so a name that must not
    /// leave the Mac cannot be in it.
    public var minimalPayload: CompliancePayload {
        var reduced = self
        reduced.fields = CompliancePayload.minimalFieldNames
        return reduced
    }

    /// The keys the payload actually holds.
    ///
    /// A key that is not in the list of the table is a defect, so the list
    /// is what the test holds against the table.
    public var keys: [String] {
        Array(jsonObject.keys)
    }
}

/// The choice of the user of the license.
///
/// The three choices are the ones of the first launch dialog. The values
/// are the ones of the table of section 12, so the server and the app
/// speak the same word.
public enum DeclaredUse: String, Equatable, Sendable, CaseIterable {
    /// The use is personal.
    case personal
    /// The use is inside a charity, a government body or another
    /// noncommercial organization that the license permits.
    case noncommercialOrg = "noncommercial_org"
    /// The use is for a company or an educational institution, so a
    /// license has to be asked for.
    case licenseNeeded = "license_needed"
}
