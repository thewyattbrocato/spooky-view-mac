// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import SpookyCore

@Suite struct RuleMatchingTests {
    func sample() -> Settings {
        var s = Settings()
        s.global = ModificationSettings(enabled: true, foreground: 200)
        var safari = AppRule(appID: "com.apple.Safari", displayName: "Safari",
                             settings: ModificationSettings(enabled: true, foreground: 150))
        safari.windows = [
            WindowRule(kind: .windowType, pattern: "AXDialog", settings: ModificationSettings(enabled: true, foreground: 100)),
            WindowRule(kind: .titleContains, pattern: "Private", settings: ModificationSettings(enabled: true, foreground: 50)),
        ]
        s.apps = [safari, AppRule(appID: "com.apple.Terminal", settings: ModificationSettings(enabled: false, foreground: 30))]
        return s
    }

    @Test func unknownAppUsesGlobalRule() {
        let s = sample()
        #expect(RuleMatcher.reference(in: s, for: WindowIdentity(appID: "com.example.Other")) == .global)
        #expect(RuleMatcher.reference(in: s, for: WindowIdentity(appID: "com.example.Other"), includeGlobal: false) == nil)
    }

    @Test func appRuleWinsOverGlobalAndIsCaseInsensitive() {
        let s = sample()
        #expect(RuleMatcher.reference(in: s, for: WindowIdentity(appID: "COM.APPLE.SAFARI", subrole: "AXStandardWindow")) == .app(0))
    }

    @Test func disabledAppRuleStillShadowsGlobal() {
        let s = sample()
        let window = WindowIdentity(appID: "com.apple.Terminal")
        #expect(RuleMatcher.reference(in: s, for: window) == .app(1))
        #expect(RuleMatcher.effect(in: s, for: window, isFocused: true).alpha == 255)
    }

    @Test func windowTypeRuleMatchesExactSubrole() {
        let s = sample()
        #expect(RuleMatcher.reference(in: s, for: WindowIdentity(appID: "com.apple.Safari", subrole: "AXDialog")) == .window(app: 0, window: 0))
        // Subroles are compared exactly, like Win32 class names.
        #expect(RuleMatcher.reference(in: s, for: WindowIdentity(appID: "com.apple.Safari", subrole: "axdialog")) == .app(0))
    }

    @Test func titleRuleBeatsTypeRuleAndIgnoresCase() {
        let s = sample()
        let w = WindowIdentity(appID: "com.apple.Safari", subrole: "AXDialog", title: "my private window")
        #expect(RuleMatcher.reference(in: s, for: w) == .window(app: 0, window: 1))
    }

    @Test func emptyTitlePatternNeverMatches() {
        var s = sample()
        s.apps[0].windows.append(WindowRule(kind: .titleContains, pattern: ""))
        let w = WindowIdentity(appID: "com.apple.Safari", title: "Anything")
        #expect(RuleMatcher.reference(in: s, for: w) == .app(0))
    }

    @Test func effectUsesForegroundOrBackground() {
        var s = sample()
        s.apps[0].settings.separateBackgroundValue = true
        s.apps[0].settings.background = 60
        let w = WindowIdentity(appID: "com.apple.Safari")
        #expect(RuleMatcher.effect(in: s, for: w, isFocused: true).alpha == 150)
        #expect(RuleMatcher.effect(in: s, for: w, isFocused: false).alpha == 60)
    }

    @Test func alwaysOnTopNeverComesFromGlobalRule() {
        var s = sample()
        s.global.alwaysOnTop = true // the setter strips it
        #expect(s.global.alwaysOnTop == false)
        s.apps[0].settings.alwaysOnTop = true
        #expect(RuleMatcher.effect(in: s, for: WindowIdentity(appID: "com.apple.Safari"), isFocused: false).alwaysOnTop)
        #expect(!RuleMatcher.effect(in: s, for: WindowIdentity(appID: "x"), isFocused: false).alwaysOnTop)
    }

    @Test func neutralEffect() {
        #expect(WindowEffect(alpha: 255, alwaysOnTop: false).isNeutral)
        #expect(!WindowEffect(alpha: 254, alwaysOnTop: false).isNeutral)
        #expect(!WindowEffect(alpha: 255, alwaysOnTop: true).isNeutral)
    }

    @Test func needsSubroleOnlyWithTypeRules() {
        let s = sample()
        #expect(RuleMatcher.needsSubrole(in: s, appID: "com.apple.safari"))
        #expect(!RuleMatcher.needsSubrole(in: s, appID: "com.apple.Terminal"))
        #expect(!RuleMatcher.needsSubrole(in: s, appID: "nope"))
    }

    @Test func addingDuplicatesReturnsExistingRule() {
        var s = sample()
        #expect(s.addApp(appID: "COM.apple.safari") == 0)
        #expect(s.apps.count == 2)
        #expect(s.addWindow(appIndex: 0, kind: .titleContains, pattern: "PRIVATE") == 1)
        #expect(s.addWindow(appIndex: 0, kind: .windowType, pattern: "AXFloatingWindow") == 2)
        s.removeWindow(appIndex: 0, windowIndex: 2)
        #expect(s.apps[0].windows.count == 2)
        s.removeApp(at: 1)
        #expect(s.apps.count == 1)
        #expect(s.addWindow(appIndex: 9, kind: .windowType, pattern: "x") == nil)
    }
}
