// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: WindowsEnum.cpp
// (GetOrCreateCurrentActiveWindowSettings, Toggle*/Increase*/Decrease*ActiveWindow)
// and the hotkey ids in CMainWindow.cpp. Modified 2026-12-08: the default keys
// were remapped for Mac keyboards (see HotkeyAction.defaultKey).
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The seven global hotkey actions. Raw values match upstream hotkey ids.
public enum HotkeyAction: Int, CaseIterable, Sendable {
    case toggleTransparency = 1          // upstream Ctrl+Shift+Insert
    case toggleSeparateBackground = 2    // upstream Ctrl+Shift+Delete
    case reduceForegroundTransparency = 3   // upstream Ctrl+Shift+Page Down
    case increaseForegroundTransparency = 4 // upstream Ctrl+Shift+Page Up
    case increaseBackgroundTransparency = 5 // upstream Ctrl+Shift+Home
    case reduceBackgroundTransparency = 6   // upstream Ctrl+Shift+End
    case toggleAlwaysOnTop = 7           // upstream Ctrl+Shift+=

    /// Mac default key, always with Control+Option+Command held.
    /// MacBook keyboards have no Insert, Home, End or Page keys, so those became
    /// letters and arrow keys (Page Up/Down ≈ Fn+↑/↓). V and N are the keys to the left and
    /// right of B, which switches the value they change. ← and → are not used, because
    /// Rectangle moves windows between displays with them; it has all of the keys that
    /// were used here with only Control+Option.
    public var defaultKey: HotkeyKey {
        switch self {
        case .toggleTransparency: return .letterT
        case .toggleSeparateBackground: return .letterB
        case .increaseForegroundTransparency: return .upArrow
        case .reduceForegroundTransparency: return .downArrow
        case .increaseBackgroundTransparency: return .letterV
        case .reduceBackgroundTransparency: return .letterN
        case .toggleAlwaysOnTop: return .equals
        }
    }

    /// Moves a value one step (increase, reduce) instead of switching something on or off.
    var isStep: Bool {
        switch self {
        case .toggleTransparency, .toggleSeparateBackground, .toggleAlwaysOnTop: return false
        default: return true
        }
    }

    /// Whether a rule created by this action starts enabled (upstream passes
    /// `true` for the increase/decrease actions and `false` for the toggles).
    var enablesCreatedRule: Bool { isStep }
}

/// Keys used by the default hotkeys, with their macOS virtual key codes.
public enum HotkeyKey: Sendable {
    case letterT, letterB, letterV, letterN, upArrow, downArrow, equals

    /// Carbon virtual key code (kVK_*).
    public var keyCode: UInt32 {
        switch self {
        case .letterT: return 0x11
        case .letterB: return 0x0B
        case .upArrow: return 0x7E
        case .downArrow: return 0x7D
        case .letterV: return 0x09
        case .letterN: return 0x2D
        case .equals: return 0x18
        }
    }

    /// Symbol shown in menus and the Settings window.
    public var symbol: String {
        switch self {
        case .letterT: return "T"
        case .letterB: return "B"
        case .upArrow: return "↑"
        case .downArrow: return "↓"
        case .letterV: return "V"
        case .letterN: return "N"
        case .equals: return "="
        }
    }
}

public enum HotkeyLogic {
    /// Modifier symbols shown for every default hotkey (Control + Option + Command).
    public static let modifierSymbols = "⌃⌥⌘"

    /// Display text for an action's key, e.g. "⌃⌥⌘T".
    public static func shortcutText(_ action: HotkeyAction) -> String {
        modifierSymbols + action.defaultKey.symbol
    }

    /// Finds the rule a hotkey should change for the focused window: its window
    /// rule, else its app rule. If neither exists, an app rule is created with
    /// alpha 128 (~50%), enabled only for the increase/decrease actions.
    public static func referenceForHotkey(
        _ action: HotkeyAction,
        settings: inout Settings,
        window: WindowIdentity,
        appDisplayName: String?
    ) -> RuleReference {
        if let existing = RuleMatcher.reference(in: settings, for: window, includeGlobal: false) {
            return existing
        }
        let index = settings.addApp(appID: window.appID, displayName: appDisplayName)
        settings.apps[index].settings.foreground = 128
        if action.enablesCreatedRule {
            settings.apps[index].settings.enabled = true
        }
        return .app(index)
    }

    /// Applies a hotkey action to the focused window's rule and returns the
    /// reference of the rule that changed.
    @discardableResult
    public static func apply(
        _ action: HotkeyAction,
        to settings: inout Settings,
        window: WindowIdentity,
        appDisplayName: String? = nil
    ) -> RuleReference {
        let reference = referenceForHotkey(action, settings: &settings, window: window, appDisplayName: appDisplayName)
        apply(action, to: &settings, at: reference)
        return reference
    }

    private static func apply(_ action: HotkeyAction, to settings: inout Settings, at reference: RuleReference) {
        var rule = settings[reference]
        let full = settings.allowFullTransparency
        switch action {
        case .toggleAlwaysOnTop:
            rule.alwaysOnTop.toggle()
        case .toggleTransparency:
            rule.enabled.toggle()
        case .toggleSeparateBackground:
            rule.separateBackgroundValue.toggle()
        case .increaseForegroundTransparency:
            rule.foreground = OpacityMath.increasedTransparency(rule.foreground, allowFullTransparency: full)
            rule.enabled = true
        case .reduceForegroundTransparency:
            rule.foreground = OpacityMath.reducedTransparency(rule.foreground)
            rule.enabled = true
        case .increaseBackgroundTransparency:
            rule.background = OpacityMath.increasedTransparency(rule.background, allowFullTransparency: full)
            rule.enabled = true
            rule.separateBackgroundValue = true
        case .reduceBackgroundTransparency:
            rule.background = OpacityMath.reducedTransparency(rule.background)
            rule.enabled = true
            rule.separateBackgroundValue = true
        }
        settings[reference] = rule
    }

    /// Copies what a hotkey just changed (the rule at `reference` in `live`, after `apply`)
    /// into another copy of the settings, such as the one open in the Setup window.
    ///
    /// Like upstream's ApplyHotkeySettings this copies the resulting values. Applying
    /// the action a second time would give the opposite result for the toggles when
    /// the copy has edits that are not applied yet.
    ///
    /// A rule that was removed from the copy comes back as it is now. The values of a window
    /// rule must not end up in the app's rule, or they would apply to all its windows. When
    /// the copy has a different window rule for this window, that one takes the step itself.
    public static func mirror(
        _ action: HotkeyAction,
        from live: Settings,
        _ liveReference: RuleReference,
        to settings: inout Settings,
        window: WindowIdentity,
        appDisplayName: String? = nil
    ) {
        let rule = live[liveReference]
        let reference: RuleReference
        switch (liveReference, RuleMatcher.reference(in: settings, for: window, includeGlobal: false)) {
        case (.window(let app, let index), .window(let copyApp, let copyIndex)?):
            reference = .window(app: copyApp, window: copyIndex)
            let isSameRule = live.apps[app].windows[index].hasSameMatcher(as: settings.apps[copyApp].windows[copyIndex])
            if !isSameRule, action.isStep { return apply(action, to: &settings, at: reference) }
        case (.window(let app, let index), _):
            let matcher = live.apps[app].windows[index]
            let copyApp = settings.addApp(appID: window.appID, displayName: appDisplayName)
            if let added = settings.addWindow(appIndex: copyApp, kind: matcher.kind, pattern: matcher.pattern) {
                settings.apps[copyApp].windows[added].settings = rule
            }
            return
        case (_, .window(let copyApp, let copyIndex)?):
            reference = .window(app: copyApp, window: copyIndex)
            if action.isStep { return apply(action, to: &settings, at: reference) }
        case (_, let found?):
            reference = found
        case (_, nil):
            let index = settings.addApp(appID: window.appID, displayName: appDisplayName)
            settings.apps[index].settings = rule
            return
        }
        switch action {
        case .toggleAlwaysOnTop:
            settings[reference].alwaysOnTop = rule.alwaysOnTop
        case .toggleTransparency:
            settings[reference].enabled = rule.enabled
        case .toggleSeparateBackground:
            settings[reference].separateBackgroundValue = rule.separateBackgroundValue
        case .increaseForegroundTransparency, .reduceForegroundTransparency:
            settings[reference].enabled = rule.enabled
            settings[reference].foreground = rule.foreground
        case .increaseBackgroundTransparency, .reduceBackgroundTransparency:
            settings[reference].enabled = rule.enabled
            settings[reference].separateBackgroundValue = rule.separateBackgroundValue
            settings[reference].background = rule.background
        }
    }
}
