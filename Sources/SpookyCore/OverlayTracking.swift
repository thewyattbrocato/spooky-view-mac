// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent). This program is free
// software under the GNU GPL v3.0 or later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Decisions of the tracking loop and the capture code, kept free of AppKit and
// ScreenCaptureKit so they can be tested without a screen.

// MARK: - What to do with one window

public enum OverlayAction: Equatable, Sendable {
    /// Change nothing (no overlay, or nothing is known about the window yet).
    case leave
    case remove
    case show(WindowEffect, pinned: Bool)
}

public enum OverlayPlanner {
    /// - Parameters:
    ///   - current: the effect of the overlay the window has now, if any.
    ///   - wanted: the effect its rule asks for; nil when the owning app is unknown.
    public static func action(isPaused: Bool, isFocused: Bool, current: WindowEffect?,
                              wanted: @autoclosure () -> WindowEffect?) -> OverlayAction {
        if isPaused {
            // Frozen: no new overlays and no new opacity. Only the floating copy still
            // gives way to its real window when that becomes active, because the copy
            // takes the clicks and would make the window unusable.
            guard let current else { return .leave }
            return .show(current, pinned: current.alwaysOnTop && !isFocused)
        }
        guard let effect = wanted() else { return .leave }
        if effect.isNeutral { return current == nil ? .leave : .remove }
        return .show(effect, pinned: effect.alwaysOnTop && !isFocused)
    }
}

// MARK: - Capture that stops

public enum CaptureStopReason: Equatable, Sendable {
    /// The person stopped the recording from the macOS menu bar.
    /// Starting it again by itself would override them.
    case user
    /// Anything else, such as the display going to sleep: worth trying again.
    case failure

    /// `SCStreamErrorDomain`, and its code for "user stopped". "User declined" (-3801) is
    /// about the permission, which can still be given: that is worth trying again.
    static let streamErrorDomain = "com.apple.ScreenCaptureKit.SCStreamErrorDomain"
    static let userStopped = -3817

    public init(_ error: Error?) {
        guard let error = error as NSError?, error.domain == Self.streamErrorDomain,
              error.code == Self.userStopped else { self = .failure; return }
        self = .user
    }
}

/// When to try again after a failure: soon at first, then less and less often.
public struct RetryBackoff: Equatable, Sendable {
    public let first: TimeInterval
    public let limit: TimeInterval
    public private(set) var failures = 0
    private var failedAt = Date.distantPast
    private var retryAt = Date.distantPast

    public init(first: TimeInterval, limit: TimeInterval) {
        self.first = first
        self.limit = limit
    }

    /// Also due when the clock was set back, or the wait could take hours.
    public func isDue(at now: Date) -> Bool { now >= retryAt || now < failedAt }

    public mutating func failed(at now: Date) {
        // Capped exponent: the delay is at its limit long before 2^16.
        retryAt = now.addingTimeInterval(min(limit, first * pow(2, Double(min(failures, 16)))))
        failedAt = now
        failures += 1
    }

    public mutating func reset() {
        failures = 0
        retryAt = .distantPast
    }
}

// MARK: - Window types

/// Remembers the Accessibility subrole of each window.
///
/// Reading subroles is a blocking call into the other app, made from the 10 Hz
/// loop. An app that hangs, or a window that Accessibility does not list, must
/// therefore not be asked again on every tick. An app that does answer may list a new
/// window a moment later, so that is asked again soon. A window seen for the first time is
/// always asked for: an app that opens windows is not hanging (any more).
public struct SubroleCache: Sendable {
    private var known: [UInt32: String] = [:]
    private var misses: [UInt32: RetryBackoff] = [:]
    private var silentApps: [Int32: RetryBackoff] = [:]
    private var lastFetch: [Int32: Date] = [:]

    public init() {}

    /// - Parameters:
    ///   - now: the time of this tick; an app is asked at most once per tick.
    ///   - fetch: reads the subroles of all windows of the app; nil when it does not answer.
    public mutating func subrole(of window: UInt32, pid: Int32, now: Date,
                                 fetch: () -> [UInt32: String]?) -> String? {
        if let hit = known[window] { return hit }
        if let miss = misses[window] {
            guard miss.isDue(at: now), silentApps[pid]?.isDue(at: now) ?? true else { return nil }
        }
        var backoff = misses[window] ?? RetryBackoff(first: 0.2, limit: 0.5)
        if lastFetch[pid] != now {
            lastFetch[pid] = now
            if let answer = fetch() {
                silentApps[pid] = nil
                known.merge(answer) { _, new in new }
            } else {
                silentApps[pid, default: RetryBackoff(first: 0.2, limit: 2)].failed(at: now)
            }
        }
        if let found = known[window] {
            misses[window] = nil
            return found
        }
        backoff.failed(at: now)
        misses[window] = backoff
        return nil
    }

    /// Forgets windows and apps that are gone.
    public mutating func prune(windows: Set<UInt32>, pids: Set<Int32>) {
        known = known.filter { windows.contains($0.key) }
        misses = misses.filter { windows.contains($0.key) }
        silentApps = silentApps.filter { pids.contains($0.key) }
        lastFetch = lastFetch.filter { pids.contains($0.key) }
    }
}
