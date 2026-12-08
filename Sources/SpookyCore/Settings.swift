// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CModificationSettings.h,
// CProgramSetting.h, CWindowSetting.h, CSettings.h and the app-wide flags of
// CRegistrySettingsManager.cpp. Modified 2026-12-08 for macOS: apps are keyed
// by bundle identifier instead of exe name, and window classes became window
// matchers (window type = Accessibility subrole, or a title substring).
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// What a rule does to matching windows (upstream `CModificationSettings`).
/// Alpha values are 0...255, where 255 is fully opaque.
public struct ModificationSettings: Codable, Equatable, Sendable {
    public var enabled: Bool = false
    public var alwaysOnTop: Bool = false
    public var separateBackgroundValue: Bool = false
    public var foreground: UInt8 = 255
    public var background: UInt8 = 255

    public init(
        enabled: Bool = false,
        alwaysOnTop: Bool = false,
        separateBackgroundValue: Bool = false,
        foreground: UInt8 = 255,
        background: UInt8 = 255
    ) {
        self.enabled = enabled
        self.alwaysOnTop = alwaysOnTop
        self.separateBackgroundValue = separateBackgroundValue
        self.foreground = foreground
        self.background = background
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        alwaysOnTop = try c.decodeIfPresent(Bool.self, forKey: .alwaysOnTop) ?? false
        separateBackgroundValue = try c.decodeIfPresent(Bool.self, forKey: .separateBackgroundValue) ?? false
        foreground = try c.decodeIfPresent(UInt8.self, forKey: .foreground) ?? 255
        background = try c.decodeIfPresent(UInt8.self, forKey: .background) ?? 255
    }
}

/// How a window rule picks windows inside an app. macOS has no Win32 window
/// classes; the closest equivalent is the Accessibility subrole
/// (for example `AXStandardWindow`, `AXDialog`, `AXFloatingWindow`).
public enum WindowMatchKind: String, Codable, CaseIterable, Sendable {
    /// Exact match on the window's Accessibility subrole (like a Win32 class name).
    case windowType
    /// Case-insensitive substring match on the window title.
    case titleContains
}

/// A per-window rule inside an app (upstream `CWindowSetting`).
public struct WindowRule: Codable, Equatable, Sendable {
    public var kind: WindowMatchKind
    public var pattern: String
    public var settings: ModificationSettings

    public init(kind: WindowMatchKind, pattern: String, settings: ModificationSettings = ModificationSettings()) {
        self.kind = kind
        self.pattern = pattern
        self.settings = settings
    }

    /// True when this rule describes the same matcher (kind and pattern).
    public func hasSameMatcher(as other: WindowRule) -> Bool {
        kind == other.kind && WindowRule.normalized(pattern, kind) == WindowRule.normalized(other.pattern, other.kind)
    }

    static func normalized(_ pattern: String, _ kind: WindowMatchKind) -> String {
        switch kind {
        case .windowType: return pattern
        case .titleContains: return pattern.lowercased()
        }
    }
}

/// A per-app rule (upstream `CProgramSetting`), with optional window rules.
public struct AppRule: Codable, Equatable, Sendable {
    /// Bundle identifier, or the executable name for apps without one.
    /// Compared case-insensitively, like upstream compares exe names.
    public var appID: String
    /// Human-readable app name shown in the Setup window.
    public var displayName: String
    public var settings: ModificationSettings
    public var windows: [WindowRule]

    public init(appID: String, displayName: String? = nil, settings: ModificationSettings = ModificationSettings(), windows: [WindowRule] = []) {
        self.appID = appID
        self.displayName = displayName ?? appID
        self.settings = settings
        self.windows = windows
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appID = try c.decode(String.self, forKey: .appID)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? appID
        settings = try c.decodeIfPresent(ModificationSettings.self, forKey: .settings) ?? ModificationSettings()
        windows = try c.decodeIfPresent([WindowRule].self, forKey: .windows) ?? []
    }
}

/// Everything the app stores (upstream `CSettings` plus the registry flags).
public struct Settings: Codable, Equatable, Sendable {
    /// The "[All other apps]" rule. Upstream never stores always on top at this
    /// level, so it is always cleared here.
    public var global: ModificationSettings {
        didSet { if global.alwaysOnTop { global.alwaysOnTop = false } }
    }
    public var apps: [AppRule]

    // App-wide flags, same meaning and defaults as upstream.
    public var disableUpdateCheck: Bool = false
    public var skipWelcome: Bool = false
    public var enableHotkeys: Bool = false
    public var allowFullTransparency: Bool = false
    public var disableHotkeyAutosave: Bool = false
    public var restoreOnPause: Bool = false
    /// Version the user chose to skip in the update dialog.
    public var skippedVersion: String? = nil

    public init(global: ModificationSettings = ModificationSettings(), apps: [AppRule] = []) {
        var value = global
        value.alwaysOnTop = false
        self.global = value
        self.apps = apps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        global = try c.decodeIfPresent(ModificationSettings.self, forKey: .global) ?? ModificationSettings()
        apps = try c.decodeIfPresent([AppRule].self, forKey: .apps) ?? []
        disableUpdateCheck = try c.decodeIfPresent(Bool.self, forKey: .disableUpdateCheck) ?? false
        skipWelcome = try c.decodeIfPresent(Bool.self, forKey: .skipWelcome) ?? false
        enableHotkeys = try c.decodeIfPresent(Bool.self, forKey: .enableHotkeys) ?? false
        allowFullTransparency = try c.decodeIfPresent(Bool.self, forKey: .allowFullTransparency) ?? false
        disableHotkeyAutosave = try c.decodeIfPresent(Bool.self, forKey: .disableHotkeyAutosave) ?? false
        restoreOnPause = try c.decodeIfPresent(Bool.self, forKey: .restoreOnPause) ?? false
        skippedVersion = try c.decodeIfPresent(String.self, forKey: .skippedVersion)
        // Upstream never stores always-on-top globally.
        global.alwaysOnTop = false
    }

    // MARK: - Editing helpers

    /// Index of the app rule for `appID` (case-insensitive), if any.
    public func appIndex(for appID: String) -> Int? {
        let key = appID.lowercased()
        return apps.firstIndex { $0.appID.lowercased() == key }
    }

    /// Adds an app rule, or returns the existing one's index.
    @discardableResult
    public mutating func addApp(appID: String, displayName: String? = nil) -> Int {
        if let i = appIndex(for: appID) { return i }
        apps.append(AppRule(appID: appID, displayName: displayName))
        return apps.count - 1
    }

    public mutating func removeApp(at index: Int) {
        guard apps.indices.contains(index) else { return }
        apps.remove(at: index)
    }

    /// Adds a window rule to an app, or returns the existing one's index.
    @discardableResult
    public mutating func addWindow(appIndex: Int, kind: WindowMatchKind, pattern: String) -> Int? {
        guard apps.indices.contains(appIndex) else { return nil }
        let rule = WindowRule(kind: kind, pattern: pattern)
        if let i = apps[appIndex].windows.firstIndex(where: { $0.hasSameMatcher(as: rule) }) { return i }
        apps[appIndex].windows.append(rule)
        return apps[appIndex].windows.count - 1
    }

    public mutating func removeWindow(appIndex: Int, windowIndex: Int) {
        guard apps.indices.contains(appIndex), apps[appIndex].windows.indices.contains(windowIndex) else { return }
        apps[appIndex].windows.remove(at: windowIndex)
    }

    /// Read access to the settings a `RuleReference` points at.
    public subscript(reference: RuleReference) -> ModificationSettings {
        get {
            switch reference {
            case .global: return global
            case .app(let a): return apps[a].settings
            case .window(let a, let w): return apps[a].windows[w].settings
            }
        }
        set {
            switch reference {
            case .global: global = newValue
            case .app(let a): apps[a].settings = newValue
            case .window(let a, let w): apps[a].windows[w].settings = newValue
            }
        }
    }
}

/// Points at one rule inside `Settings`.
public enum RuleReference: Equatable, Hashable, Sendable {
    case global
    case app(Int)
    case window(app: Int, window: Int)
}
