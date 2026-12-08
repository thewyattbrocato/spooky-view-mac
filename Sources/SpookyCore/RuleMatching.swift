// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CSettings::GetModificationSetting
// (CSettings.cpp) and WindowsEnum::SetWindowAlpha (WindowsEnum.cpp).
// Modified 2026-12-08 for macOS: a window is identified by its app's bundle
// identifier plus its Accessibility subrole and title instead of an exe name
// and Win32 class name.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The facts about a window that rules can match on.
public struct WindowIdentity: Equatable, Sendable {
    /// Bundle identifier (or executable name) of the owning app.
    public var appID: String
    /// Accessibility subrole, e.g. "AXStandardWindow". Nil when unknown.
    public var subrole: String?
    /// Window title. Nil when unknown (for example without Screen Recording access).
    public var title: String?

    public init(appID: String, subrole: String? = nil, title: String? = nil) {
        self.appID = appID
        self.subrole = subrole
        self.title = title
    }
}

public enum RuleMatcher {
    /// Finds the rule that applies to a window, most specific first:
    /// 1. a window rule of the window's app (title rules, then window-type rules,
    ///    each in list order),
    /// 2. the app rule ("[All other windows]" of that app),
    /// 3. the global rule ("[All other apps]"), only when `includeGlobal` is true.
    ///
    /// Like upstream, an app rule that exists always wins over the global rule,
    /// even when it is disabled, so an app can be excluded from the global rule.
    public static func reference(
        in settings: Settings,
        for window: WindowIdentity,
        includeGlobal: Bool = true
    ) -> RuleReference? {
        guard let appIndex = settings.appIndex(for: window.appID) else {
            return includeGlobal ? .global : nil
        }
        let rules = settings.apps[appIndex].windows
        if let title = window.title?.lowercased(), !title.isEmpty {
            for (i, rule) in rules.enumerated() where rule.kind == .titleContains {
                let pattern = rule.pattern.lowercased()
                if !pattern.isEmpty, title.contains(pattern) {
                    return .window(app: appIndex, window: i)
                }
            }
        }
        if let subrole = window.subrole {
            for (i, rule) in rules.enumerated() where rule.kind == .windowType && rule.pattern == subrole {
                return .window(app: appIndex, window: i)
            }
        }
        return .app(appIndex)
    }

    /// The settings that apply to a window, or nil when no rule applies.
    public static func settings(
        in settings: Settings,
        for window: WindowIdentity,
        includeGlobal: Bool = true
    ) -> ModificationSettings? {
        reference(in: settings, for: window, includeGlobal: includeGlobal).map { settings[$0] }
    }

    /// True when any window rule of this app needs the window's subrole.
    public static func needsSubrole(in settings: Settings, appID: String) -> Bool {
        guard let i = settings.appIndex(for: appID) else { return false }
        return settings.apps[i].windows.contains { $0.kind == .windowType }
    }

    /// What should happen to one window right now.
    public static func effect(
        in settings: Settings,
        for window: WindowIdentity,
        isFocused: Bool
    ) -> WindowEffect {
        let rule = Self.settings(in: settings, for: window)
        let alpha = OpacityMath.effectiveAlpha(rule, isFocused: isFocused)
        // Always on top is never applied from the global rule (upstream
        // CheckAndSetWindowAlwaysOnTop looks up without global settings).
        let pinned = Self.settings(in: settings, for: window, includeGlobal: false)?.alwaysOnTop ?? false
        return WindowEffect(alpha: alpha, alwaysOnTop: pinned)
    }
}

/// The resolved effect for one window.
public struct WindowEffect: Equatable, Sendable {
    /// 0...255; 255 means no transparency.
    public var alpha: UInt8
    public var alwaysOnTop: Bool

    public init(alpha: UInt8, alwaysOnTop: Bool) {
        self.alpha = alpha
        self.alwaysOnTop = alwaysOnTop
    }

    /// True when the window needs no overlay at all.
    public var isNeutral: Bool { alpha == 255 && !alwaysOnTop }
}
