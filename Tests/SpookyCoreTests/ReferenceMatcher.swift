// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
@testable import SpookyCore

/// The straightforward matcher that the app used before `CompiledRules`.
/// It is kept here as the executable specification the compiled rules are
/// checked against (see CompiledRulesEquivalenceTests).
extension RuleMatcher {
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
