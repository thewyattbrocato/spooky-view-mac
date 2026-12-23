// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Settings pre-processed for the 10 Hz tracking loop.
///
/// `RuleMatcher` lowercases every app ID and every pattern on every lookup and
/// scans all apps linearly. This builds the lowercase forms once and finds an
/// app with one dictionary lookup. It must give exactly the same answers as
/// `RuleMatcher` (the tests compare the two on generated settings).
public struct CompiledRules: Sendable {
    private struct App: Sendable {
        var settings: ModificationSettings
        /// Lowercased, non-empty title patterns with the window rule they came from, in list order.
        var titleRules: [(pattern: String, ascii: [UInt8]?, rule: Int)]
        /// Window-type rules, in list order.
        var typeRules: [(subrole: String, rule: Int)]
        var windowSettings: [ModificationSettings]
    }

    private let global: ModificationSettings
    /// Lowercased app ID to the first app rule with that ID (like `Settings.appIndex(for:)`).
    private let appIndexByID: [String: Int]
    private let apps: [App]
    /// False when no rule can change any window, so the windows need not be looked at.
    public let canChangeWindows: Bool

    public init(_ settings: Settings) {
        global = settings.global
        var byID: [String: Int] = [:]
        var compiled: [App] = []
        compiled.reserveCapacity(settings.apps.count)
        for (i, app) in settings.apps.enumerated() {
            let key = app.appID.lowercased()
            if byID[key] == nil { byID[key] = i }
            var titles: [(String, [UInt8]?, Int)] = []
            var types: [(String, Int)] = []
            for (w, rule) in app.windows.enumerated() {
                switch rule.kind {
                case .titleContains:
                    let pattern = rule.pattern.lowercased()
                    let bytes = Array(pattern.utf8)
                    if !pattern.isEmpty { titles.append((pattern, bytes.allSatisfy { $0 < 0x80 } ? bytes : nil, w)) }
                case .windowType:
                    types.append((rule.pattern, w))
                }
            }
            compiled.append(App(settings: app.settings, titleRules: titles, typeRules: types,
                                windowSettings: app.windows.map(\.settings)))
        }
        appIndexByID = byID
        apps = compiled
        func changes(_ rule: ModificationSettings, pinnable: Bool) -> Bool {
            (pinnable && rule.alwaysOnTop)
                || [true, false].contains { OpacityMath.effectiveAlpha(rule, isFocused: $0) < 255 }
        }
        canChangeWindows = changes(settings.global, pinnable: false) || settings.apps.contains { app in
            changes(app.settings, pinnable: true) || app.windows.contains { changes($0.settings, pinnable: true) }
        }
    }

    /// Same answer as `RuleMatcher.needsSubrole`.
    public func needsSubrole(appID: String) -> Bool {
        guard let i = appIndexByID[appID.lowercased()] else { return false }
        return !apps[i].typeRules.isEmpty
    }

    /// Same answer as `RuleMatcher.effect`.
    public func effect(for window: WindowIdentity, isFocused: Bool) -> WindowEffect {
        let rule: ModificationSettings
        let pinnable: Bool
        if let i = appIndexByID[window.appID.lowercased()] {
            let app = apps[i]
            rule = resolve(app, window)
            pinnable = true
        } else {
            rule = global
            pinnable = false
        }
        let alpha = OpacityMath.effectiveAlpha(rule, isFocused: isFocused)
        // Always on top is never applied from the global rule.
        return WindowEffect(alpha: alpha, alwaysOnTop: pinnable && rule.alwaysOnTop)
    }

    private func resolve(_ app: App, _ window: WindowIdentity) -> ModificationSettings {
        if !app.titleRules.isEmpty, let title = window.title, !title.isEmpty {
            // Fast path: an ASCII title is searched byte by byte with ASCII case
            // folding (identical to lowercased().contains for ASCII text).
            // Anything else takes the exact path below.
            var title = title
            let hit: Int? = title.withUTF8 { bytes -> Int? in
                // Non-ASCII text, and CR (which can join with LF into one
                // Character), take the exact path.
                for b in bytes where b >= 0x80 || b == 0x0D { return nil }
                for entry in app.titleRules {
                    guard let needle = entry.ascii else { return nil }
                    if Self.containsFolded(bytes, needle) { return entry.rule }
                }
                return -1
            }
            if let hit {
                if hit >= 0 { return app.windowSettings[hit] }
            } else {
                let lowered = title.lowercased()
                for entry in app.titleRules where lowered.contains(entry.pattern) {
                    return app.windowSettings[entry.rule]
                }
            }
        }
        if let subrole = window.subrole {
            for entry in app.typeRules where entry.subrole == subrole {
                return app.windowSettings[entry.rule]
            }
        }
        return app.settings
    }

    /// True when `needle` (already lowercase ASCII) occurs in `haystack` (ASCII)
    /// after folding A-Z to a-z.
    private static func containsFolded(_ haystack: UnsafeBufferPointer<UInt8>, _ needle: [UInt8]) -> Bool {
        let n = needle.count
        if n > haystack.count { return false }
        let first = needle[0]
        var i = 0
        let last = haystack.count - n
        while i <= last {
            var b = haystack[i]
            if b >= 0x41 && b <= 0x5A { b |= 0x20 }
            if b == first {
                var j = 1
                while j < n {
                    var c = haystack[i + j]
                    if c >= 0x41 && c <= 0x5A { c |= 0x20 }
                    if c != needle[j] { break }
                    j += 1
                }
                if j == n { return true }
            }
            i += 1
        }
        return false
    }
}
