// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import SpookyCore

@Suite struct HotkeyTests {
    let window = WindowIdentity(appID: "com.example.Editor", subrole: "AXStandardWindow", title: "Doc")

    @Test func toggleCreatesDisabledAppRuleThenEnablesIt() {
        var s = Settings()
        let ref = HotkeyLogic.apply(.toggleTransparency, to: &s, window: window, appDisplayName: "Editor")
        #expect(ref == .app(0))
        #expect(s.apps[0].displayName == "Editor")
        #expect(s.apps[0].settings.foreground == 128)
        // Created disabled (setEnabledOnCreated = false), then toggled on.
        #expect(s.apps[0].settings.enabled)
        HotkeyLogic.apply(.toggleTransparency, to: &s, window: window)
        #expect(!s.apps[0].settings.enabled)
    }

    @Test func increaseCreatesEnabledRuleAndSteps() {
        var s = Settings()
        HotkeyLogic.apply(.increaseForegroundTransparency, to: &s, window: window)
        #expect(s.apps[0].settings.enabled)
        #expect(s.apps[0].settings.foreground == 112) // 128 - 16
        HotkeyLogic.apply(.reduceForegroundTransparency, to: &s, window: window)
        #expect(s.apps[0].settings.foreground == 128)
    }

    @Test func backgroundActionsTurnOnSeparateValue() {
        var s = Settings()
        HotkeyLogic.apply(.increaseBackgroundTransparency, to: &s, window: window)
        #expect(s.apps[0].settings.separateBackgroundValue)
        #expect(s.apps[0].settings.background == 239)
        HotkeyLogic.apply(.reduceBackgroundTransparency, to: &s, window: window)
        #expect(s.apps[0].settings.background == 255)
        HotkeyLogic.apply(.toggleSeparateBackground, to: &s, window: window)
        #expect(!s.apps[0].settings.separateBackgroundValue)
    }

    @Test func hotkeysChangeTheWindowRuleWhenOneMatches() {
        var s = Settings()
        let a = s.addApp(appID: "com.example.editor")
        s.addWindow(appIndex: a, kind: .windowType, pattern: "AXStandardWindow")
        let ref = HotkeyLogic.apply(.toggleAlwaysOnTop, to: &s, window: window)
        #expect(ref == .window(app: 0, window: 0))
        #expect(s.apps[0].windows[0].settings.alwaysOnTop)
        #expect(!s.apps[0].settings.alwaysOnTop)
    }

    @Test func hotkeysNeverTouchTheGlobalRule() {
        var s = Settings()
        s.global = ModificationSettings(enabled: true, foreground: 200)
        HotkeyLogic.apply(.increaseForegroundTransparency, to: &s, window: window)
        #expect(s.global.foreground == 200)
        #expect(s.apps.count == 1)
    }

    @Test func fullTransparencyLowersTheFloor() {
        var s = Settings()
        s.allowFullTransparency = true
        for _ in 0..<20 { HotkeyLogic.apply(.increaseForegroundTransparency, to: &s, window: window) }
        #expect(s.apps[0].settings.foreground == 0)
        s.allowFullTransparency = false
        HotkeyLogic.apply(.reduceForegroundTransparency, to: &s, window: window)
        for _ in 0..<20 { HotkeyLogic.apply(.increaseForegroundTransparency, to: &s, window: window) }
        #expect(s.apps[0].settings.foreground == 16)
    }

    @Test func defaultKeysAreUniqueAndShown() {
        let codes = HotkeyAction.allCases.map { $0.defaultKey.keyCode }
        #expect(Set(codes).count == HotkeyAction.allCases.count)
        #expect(HotkeyLogic.shortcutText(.toggleTransparency) == "⌃⌥⌘T")
        #expect(HotkeyAction.allCases.map(\.rawValue) == [1, 2, 3, 4, 5, 6, 7])
    }
}

@Suite struct SettingsPersistenceTests {
    @Test func missingDataGivesDefaults() {
        let store = SettingsStore(store: MemoryKeyValueStore())
        let (settings, result) = store.load()
        #expect(result == .defaults)
        #expect(settings == Settings())
        #expect(!settings.enableHotkeys)
        #expect(settings.global.foreground == 255)
    }

    @Test func roundTripKeepsEverything() throws {
        let memory = MemoryKeyValueStore()
        let store = SettingsStore(store: memory)
        var s = Settings(global: ModificationSettings(enabled: true, separateBackgroundValue: true, foreground: 77, background: 33))
        let a = s.addApp(appID: "com.apple.Safari", displayName: "Safari")
        s.apps[a].settings = ModificationSettings(enabled: true, alwaysOnTop: true, foreground: 128)
        s.addWindow(appIndex: a, kind: .titleContains, pattern: "Private")
        s.apps[a].windows[0].settings.foreground = 12
        s.disableUpdateCheck = true
        s.skipWelcome = true
        s.enableHotkeys = true
        s.allowFullTransparency = true
        s.disableHotkeyAutosave = true
        s.restoreOnPause = true
        try store.save(s)

        let (loaded, result) = SettingsStore(store: memory).load()
        #expect(result == .loaded)
        #expect(loaded == s)
    }

    @Test func corruptDataFallsBackAndIsKept() {
        let memory = MemoryKeyValueStore()
        let junk = Data("not json".utf8)
        memory.set(junk, forKey: SettingsStore.settingsKey)
        let (settings, result) = SettingsStore(store: memory).load()
        #expect(result == .corrupt)
        #expect(settings == Settings())
        #expect(memory.data(forKey: SettingsStore.corruptBackupKey) == junk)
    }

    @Test func olderDocumentsWithMissingKeysStillLoad() {
        let memory = MemoryKeyValueStore()
        let json = #"{"formatVersion":1,"settings":{"apps":[{"appID":"com.x","windows":[{"kind":"windowType","pattern":"AXDialog","settings":{"enabled":true}}]}],"enableHotkeys":true}}"#
        memory.set(Data(json.utf8), forKey: SettingsStore.settingsKey)
        let (s, result) = SettingsStore(store: memory).load()
        #expect(result == .loaded)
        #expect(s.enableHotkeys)
        #expect(s.apps[0].displayName == "com.x")
        #expect(s.apps[0].windows[0].settings.enabled)
        #expect(s.apps[0].windows[0].settings.foreground == 255)
        #expect(s.global == ModificationSettings())
    }

    @Test func globalAlwaysOnTopIsDroppedOnLoad() {
        let memory = MemoryKeyValueStore()
        let json = #"{"formatVersion":1,"settings":{"global":{"alwaysOnTop":true,"enabled":true}}}"#
        memory.set(Data(json.utf8), forKey: SettingsStore.settingsKey)
        let (s, _) = SettingsStore(store: memory).load()
        #expect(s.global.enabled)
        #expect(!s.global.alwaysOnTop)
    }

    @Test func worksWithRealUserDefaults() throws {
        // A path as the name keeps the file out of ~/Library/Preferences, where macOS leaves
        // an empty one behind some seconds after the domain was removed.
        let suite = FileManager.default.temporaryDirectory.appendingPathComponent("SpookyViewTests-\(UUID().uuidString)").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var s = Settings()
        s.addApp(appID: "com.apple.Notes")
        try SettingsStore(store: defaults).save(s)
        #expect(SettingsStore(store: defaults).load().0 == s)
    }
}

@Suite struct LocalizationTests {
    @Test func everyKeyIsTranslatedInBothLanguages() {
        for language in Language.allCases {
            let table = L10n.table(for: language)
            for key in L10nKey.allCases {
                #expect(table[key]?.isEmpty == false, "\(language) is missing \(key)")
            }
        }
    }

    @Test func placeholdersMatchBetweenLanguages() {
        for key in L10nKey.allCases {
            let en = L10n.string(key, .english).components(separatedBy: "%@").count
            let nl = L10n.string(key, .dutch).components(separatedBy: "%@").count
            #expect(en == nl, "placeholder mismatch in \(key)")
        }
    }

    @Test func languageSelection() {
        #expect(Language.preferred(from: ["nl-NL", "en"]) == .dutch)
        #expect(Language.preferred(from: ["nl-BE"]) == .dutch)
        #expect(Language.preferred(from: ["de-DE", "nl"]) == .english)
        #expect(Language.preferred(from: []) == .english)
        #expect(L10n.format(.menuQuit, "X", .dutch) == "Stop X")
        #expect(L10n.string(.allOtherApps, .dutch) == "[Alle andere apps]")
    }
}

@Suite struct HotkeyMirrorTests {
    private let window = WindowIdentity(appID: "com.example.editor")

    private func copy(_ rule: ModificationSettings) -> Settings {
        var settings = Settings()
        settings.addApp(appID: window.appID)
        settings.apps[0].settings = rule
        return settings
    }

    /// Setup has the box ticked but not applied; the hotkey then turns the live rule on.
    @Test func togglesTakeTheResultInsteadOfFlippingAgain() {
        for action in [HotkeyAction.toggleTransparency, .toggleAlwaysOnTop, .toggleSeparateBackground] {
            for copyIsOn in [true, false] {
                var live = copy(ModificationSettings(enabled: false, foreground: 100))
                var working = live
                if copyIsOn { HotkeyLogic.apply(action, to: &working, window: window) }
                let reference = HotkeyLogic.apply(action, to: &live, window: window)
                HotkeyLogic.mirror(action, from: live, reference, to: &working, window: window)
                #expect(working.apps[0].settings.enabled == live.apps[0].settings.enabled)
                #expect(working.apps[0].settings.alwaysOnTop == live.apps[0].settings.alwaysOnTop)
                #expect(working.apps[0].settings.separateBackgroundValue == live.apps[0].settings.separateBackgroundValue)
            }
        }
    }

    @Test func otherUnappliedEditsAreKept() {
        var live = copy(ModificationSettings(enabled: true, foreground: 200))
        var working = copy(ModificationSettings(enabled: true, foreground: 40))
        let reference = HotkeyLogic.apply(.toggleAlwaysOnTop, to: &live, window: window)
        HotkeyLogic.mirror(.toggleAlwaysOnTop, from: live, reference, to: &working, window: window)
        #expect(working.apps[0].settings.alwaysOnTop)
        #expect(working.apps[0].settings.foreground == 40)
    }

    @Test func equalCopiesStayEqualForEveryAction() {
        for action in HotkeyAction.allCases {
            var live = copy(ModificationSettings(enabled: true, foreground: 128))
            var working = live
            let reference = HotkeyLogic.apply(action, to: &live, window: window)
            HotkeyLogic.mirror(action, from: live, reference, to: &working, window: window)
            #expect(working == live, "\(action)")
        }
    }

    /// The rule was removed in Setup and that is not applied yet. The values of a rule for one
    /// window must not become the rule for all windows of the app.
    @Test(arguments: [true, false]) func aRemovedWindowRuleComesBackAsAWindowRule(appIsRemoved: Bool) {
        var live = copy(ModificationSettings(enabled: false, foreground: 255))
        live.addWindow(appIndex: 0, kind: .titleContains, pattern: "Inbox")
        live.apps[0].windows[0].settings = ModificationSettings(enabled: true, foreground: 60)
        var working = live
        if appIsRemoved { working.removeApp(at: 0) } else { working.removeWindow(appIndex: 0, windowIndex: 0) }
        let inbox = WindowIdentity(appID: window.appID, title: "Inbox")
        let reference = HotkeyLogic.apply(.increaseForegroundTransparency, to: &live, window: inbox)
        HotkeyLogic.mirror(.increaseForegroundTransparency, from: live, reference, to: &working, window: inbox)
        #expect(working.apps[0].settings == ModificationSettings())
        #expect(working.apps[0].windows == live.apps[0].windows)
    }

    /// Setup has another rule for the window than the live settings, which is not applied yet.
    /// It takes the step from its own value and does not jump to the value of the live rule.
    @Test(arguments: [true, false]) func anotherWindowRuleTakesItsOwnStep(liveIsWindowRule: Bool) {
        let inbox = WindowIdentity(appID: window.appID, title: "Inbox")
        var live = copy(ModificationSettings(enabled: true, foreground: 100))
        if liveIsWindowRule {
            live.addWindow(appIndex: 0, kind: .titleContains, pattern: "Inbox")
            live.apps[0].windows[0].settings = ModificationSettings(enabled: true, foreground: 100)
        }
        var working = copy(ModificationSettings(enabled: true, foreground: 100))
        working.addWindow(appIndex: 0, kind: .titleContains, pattern: "In")
        working.apps[0].windows[0].settings = ModificationSettings(enabled: false, foreground: 150)
        var expected = working
        HotkeyLogic.apply(.increaseForegroundTransparency, to: &expected, window: inbox)
        let step = HotkeyLogic.apply(.increaseForegroundTransparency, to: &live, window: inbox)
        HotkeyLogic.mirror(.increaseForegroundTransparency, from: live, step, to: &working, window: inbox)
        #expect(working == expected)
        #expect(working.apps[0].windows[0].settings.foreground < 150)
        #expect(working.apps[0].windows[0].settings.foreground > 100)
        // A switch does take over what the hotkey did: on is on in both.
        let toggle = HotkeyLogic.apply(.toggleTransparency, to: &live, window: inbox)
        HotkeyLogic.mirror(.toggleTransparency, from: live, toggle, to: &working, window: inbox)
        #expect(working.apps[0].windows[0].settings.enabled == live[toggle].enabled)
    }

    @Test func aNewAppIsAddedWithTheLiveRule() {
        var live = Settings()
        var working = Settings()
        let reference = HotkeyLogic.apply(.toggleTransparency, to: &live, window: window, appDisplayName: "Editor")
        HotkeyLogic.mirror(.toggleTransparency, from: live, reference, to: &working, window: window, appDisplayName: "Editor")
        #expect(working == live)
    }
}
