// Copyright (c) 2026 Academetry. All rights reserved.
// Licensed under the PolyForm Strict License 1.0.0 with an additional
// restriction. See LICENSE.md in the project root.

import Foundation

/// The version the update check found.
public struct AvailableUpdate: Equatable, Sendable {
    /// The version that is available, as a string.
    public var version: String
    /// The page the user goes to when they want the update.
    public var downloadPage: String

    public init(version: String, downloadPage: String) {
        self.version = version
        self.downloadPage = downloadPage
    }

    /// Whether the version is newer than the one that is running.
    ///
    /// The versions are compared as lists of numbers, so `1.10.0` is newer
    /// than `1.9.0`. A version that cannot be read is not newer.
    public func isNewer(than running: String) -> Bool {
        let left = version.split(separator: ".").map { Int($0) ?? 0 }
        let right = running.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(left.count, right.count) {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// Reads the update from the JSON of the update file.
    ///
    /// The file holds an object with a `version` and a `downloadPage`.
    public static func read(data: Data) throws -> AvailableUpdate {
        struct Payload: Decodable {
            var version: String
            var downloadPage: String
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        return AvailableUpdate(version: payload.version, downloadPage: payload.downloadPage)
    }
}

/// How often the update check runs.
///
/// Section 11: at most once per day.
public enum UpdateSchedule {
    /// The shortest time between two checks.
    public static let interval: TimeInterval = 24 * 60 * 60

    /// Whether the check may run now.
    ///
    /// - Parameters:
    ///   - lastCheck: when the last check ran.
    ///   - now: the current time.
    public static func mayRun(lastCheck: Date?, now: Date) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval
    }
}

/// The update check of section 11.
///
/// The check is own code, with no update framework. It fetches one small
/// JSON file from the web site of the product. It sends nothing beyond the
/// request itself, it never downloads an update and it never replaces the
/// app.
public struct UpdateCheck {
    /// The file the check fetches.
    public var url: URL
    /// The version that is running.
    public var runningVersion: String
    /// The clock, so the test can hold a time.
    public var now: () -> Date
    /// The fetcher, so the test does not touch the network.
    public var fetch: (URL) throws -> Data

    public init(
        url: URL = AppConfiguration.current.updateFileURL,
        runningVersion: String = AppConfiguration.current.appVersion,
        now: @escaping () -> Date = { Date() },
        fetch: @escaping (URL) throws -> Data = UpdateCheck.urlSessionFetch
    ) {
        self.url = url
        self.runningVersion = runningVersion
        self.now = now
        self.fetch = fetch
    }

    /// Fetches the update file.
    ///
    /// The request carries nothing beyond the request itself: no install id,
    /// no version, no address. The call is made on a session that is thrown
    /// away after the answer, so nothing is kept of the connection.
    public static func urlSessionFetch(_ url: URL) throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<Data, Error>?
        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                result = .failure(error)
                semaphore.signal()
                return
            }
            guard let data else {
                result = .failure(UpdateCheckError.noData)
                semaphore.signal()
                return
            }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(UpdateCheckError.badStatus(http.statusCode))
            } else {
                result = .success(data)
            }
            semaphore.signal()
        }
        task.resume()
        semaphore.wait()
        guard let result else { throw UpdateCheckError.noData }
        return try result.get()
    }

    /// Runs the check, when it may run.
    ///
    /// - Parameters:
    ///   - lastCheck: when the last check ran.
    /// - Returns: the newer version, when there is one.
    public func run(lastCheck: Date?) -> AvailableUpdate? {
        guard UpdateSchedule.mayRun(lastCheck: lastCheck, now: now()) else { return nil }
        guard let data = try? fetch(url),
              let update = try? AvailableUpdate.read(data: data),
              update.isNewer(than: runningVersion) else {
            return nil
        }
        return update
    }
}

/// The failures of the update check.
public enum UpdateCheckError: Error, Equatable, Sendable {
    /// The server answered with a status that is not a success.
    case badStatus(Int)
    /// The answer carried no data.
    case noData
}
