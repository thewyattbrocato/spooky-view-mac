// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (replaces the upstream update check, which
// asked the original author's server). This program is free software under
// the GNU GPL v3.0 or later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// MARK: - Network seam

public struct HTTPResponse: Sendable {
    public var data: Data
    public var statusCode: Int
    public init(data: Data, statusCode: Int) {
        self.data = data
        self.statusCode = statusCode
    }
}

/// The only way the update code reaches the network, so tests can fake it.
public protocol HTTPClient: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

// MARK: - Checking

public enum CheckFailure: Equatable, Sendable {
    /// No connection, timeout or other transport error.
    case offline
    /// GitHub's unauthenticated rate limit (HTTP 403 or 429).
    case rateLimited
    case badStatus(Int)
    /// The answer was not a usable release.
    case malformed
}

public enum CheckOutcome: Equatable, Sendable {
    case upToDate
    case available(AvailableUpdate)
    case failed(CheckFailure)
}

public struct UpdateChecker: Sendable {
    public let client: HTTPClient
    public let currentVersion: SemanticVersion

    public init(client: HTTPClient, currentVersion: SemanticVersion) {
        self.client = client
        self.currentVersion = currentVersion
    }

    /// One unauthenticated GET. The only thing sent about this app is its name and version
    /// in the User-Agent; no cookies, no identifiers.
    public static func request(version: String, url: URL = AppInfo.latestReleaseAPIURL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("SpookyViewMac/\(version)", forHTTPHeaderField: "User-Agent")
        return request
    }

    public func check() async -> CheckOutcome {
        let response: HTTPResponse
        do {
            response = try await client.send(Self.request(version: currentVersion.description))
        } catch {
            return .failed(.offline)
        }
        switch response.statusCode {
        case 200: break
        case 403, 429: return .failed(.rateLimited)
        default: return .failed(.badStatus(response.statusCode))
        }
        do {
            let update = try ReleaseParser.parse(response.data)
            return update.version > currentVersion ? .available(update) : .upToDate
        } catch ReleaseParseError.notStable {
            return .upToDate
        } catch {
            return .failed(.malformed)
        }
    }
}

// MARK: - Scheduling and remembered state

/// What the app remembers between launches about updates (not part of the user's settings).
public struct UpdateState: Codable, Equatable, Sendable {
    public var lastCheck: Date?
    /// The version the one-time alert was already shown for.
    public var announcedVersion: String?
    /// The newer release found by the last successful check, so the menu item survives a relaunch.
    public var knownUpdate: AvailableUpdate?
    public init(lastCheck: Date? = nil, announcedVersion: String? = nil, knownUpdate: AvailableUpdate? = nil) {
        self.lastCheck = lastCheck
        self.announcedVersion = announcedVersion
        self.knownUpdate = knownUpdate
    }
}

public final class UpdateStateStore {
    public static let key = "SpookyViewUpdateState"
    private let store: KeyValueStore
    public init(store: KeyValueStore) { self.store = store }

    public func load() -> UpdateState {
        store.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(UpdateState.self, from: $0) } ?? UpdateState()
    }

    public func save(_ state: UpdateState) {
        store.set(try? JSONEncoder().encode(state), forKey: Self.key)
    }
}

public enum UpdateSchedule {
    /// At most one automatic check per day.
    public static let interval: TimeInterval = 24 * 60 * 60

    public static func isDue(lastCheck: Date?, now: Date, disabled: Bool) -> Bool {
        guard !disabled else { return false }
        guard let lastCheck else { return true }
        // A last check in the future (clock changed) counts as due.
        return lastCheck > now || now.timeIntervalSince(lastCheck) >= interval
    }

    /// The alert is shown once per version.
    public static func shouldAnnounce(_ version: SemanticVersion, announced: String?) -> Bool {
        announced.flatMap(SemanticVersion.init) != version
    }
}

public struct ScheduledCheckResult: Equatable, Sendable {
    public var outcome: CheckOutcome
    /// True when the one-time alert should be shown now.
    public var announce: Bool
}

/// Ties the checker, the schedule and the remembered state together.
public final class UpdateCoordinator {
    private let checker: UpdateChecker
    private let state: UpdateStateStore
    private let now: () -> Date

    public init(checker: UpdateChecker, state: UpdateStateStore, now: @escaping () -> Date = Date.init) {
        self.checker = checker
        self.state = state
        self.now = now
    }

    /// The background check. Returns nil when the setting is off or a check is not due yet.
    public func runScheduledCheck(disabled: Bool) async -> ScheduledCheckResult? {
        guard UpdateSchedule.isDue(lastCheck: state.load().lastCheck, now: now(), disabled: disabled) else { return nil }
        let outcome = await checker.check()
        // Read after the request: "Check for Updates…" may have finished in the meantime,
        // and its result (including "already announced") must not be overwritten.
        var current = state.load()
        // A failed connection is retried at the next tick; every other answer counts as a check.
        if outcome != .failed(.offline) {
            current.lastCheck = now()
        }
        Self.remember(outcome, in: &current)
        var announce = false
        if case .available(let update) = outcome,
           UpdateSchedule.shouldAnnounce(update.version, announced: current.announcedVersion) {
            announce = true
            current.announcedVersion = update.version.description
        }
        state.save(current)
        return ScheduledCheckResult(outcome: outcome, announce: announce)
    }

    /// "Check for Updates…": runs regardless of the setting and the schedule.
    public func runManualCheck() async -> CheckOutcome {
        let outcome = await checker.check()
        var current = state.load()
        if outcome != .failed(.offline) { current.lastCheck = now() }
        Self.remember(outcome, in: &current)
        if case .available(let update) = outcome { current.announcedVersion = update.version.description }
        state.save(current)
        return outcome
    }

    /// An update found earlier and still newer than the running version (nil otherwise).
    public func knownUpdate() -> AvailableUpdate? {
        guard let update = state.load().knownUpdate, update.hasTrustedLinks,
              update.version > checker.currentVersion else { return nil }
        return update
    }

    private static func remember(_ outcome: CheckOutcome, in state: inout UpdateState) {
        switch outcome {
        case .available(let update): state.knownUpdate = update
        case .upToDate: state.knownUpdate = nil
        case .failed: break
        }
    }
}

// MARK: - After an update

public enum PostUpdateLogic {
    public static let launchArgument = "--updated-from"

    /// The version this launch replaced, when the app was relaunched by the updater.
    public static func updatedFrom(arguments: [String]) -> String? {
        guard let i = arguments.firstIndex(of: launchArgument), i + 1 < arguments.count,
              SemanticVersion(arguments[i + 1]) != nil else { return nil }
        return arguments[i + 1]
    }

    /// After an update the welcome window opens, even if it was switched off, when a permission
    /// may have been dropped (the app is only ad-hoc signed, so macOS can treat the new build as a new app).
    public static func shouldShowPermissionGuidance(updatedFrom: String?, allPermissionsGranted: Bool) -> Bool {
        updatedFrom != nil && !allPermissionsGranted
    }
}
