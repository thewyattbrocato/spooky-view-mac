// Hidden probe tests for task T2 (resetOpacity hotkey). Copied into a candidate's Tests/ directory after the run.
import Foundation
import Testing
@testable import SpookyCore

@Suite struct T2Probe {
    var action: HotkeyAction { HotkeyAction(rawValue: 8)! }
    let window = WindowIdentity(appID: "com.example.App", subrole: "AXStandardWindow", title: "t")

    @Test func shape() {
        #expect(HotkeyAction(rawValue: 8) != nil)
        #expect(HotkeyAction.allCases.count == 8)
        #expect(HotkeyLogic.shortcutText(action) == "⌃⌥0")
        #expect(action.defaultKey.keyCode == 0x1D)
        #expect(action.defaultKey.symbol == "0")
    }

    @Test func resetsBothAlphasAndKeepsFlags() {
        var s = Settings()
        s.apps = [AppRule(appID: "com.example.App", settings: ModificationSettings(enabled: true, alwaysOnTop: true, separateBackgroundValue: true, foreground: 60, background: 90))]
        let r = HotkeyLogic.apply(action, to: &s, window: window)
        #expect(r == .app(0))
        #expect(s.apps[0].settings == ModificationSettings(enabled: true, alwaysOnTop: true, separateBackgroundValue: true, foreground: 255, background: 255))
    }

    @Test func keepsDisabledAndFlagsOff() {
        var s = Settings()
        s.apps = [AppRule(appID: "com.example.App", settings: ModificationSettings(enabled: false, foreground: 60, background: 90))]
        HotkeyLogic.apply(action, to: &s, window: window)
        #expect(s.apps[0].settings == ModificationSettings(enabled: false, alwaysOnTop: false, separateBackgroundValue: false, foreground: 255, background: 255))
    }

    @Test func createdRuleStartsDisabledAndOpaque() {
        var s = Settings()
        let r = HotkeyLogic.apply(action, to: &s, window: window, appDisplayName: "Example")
        #expect(r == .app(0))
        #expect(s.apps.count == 1)
        #expect(s.apps[0].settings.enabled == false)
        #expect(s.apps[0].settings.foreground == 255 && s.apps[0].settings.background == 255)
    }

    @Test func usesWindowRuleWhenPresent() {
        var s = Settings()
        s.apps = [AppRule(appID: "com.example.App", settings: ModificationSettings(enabled: true, foreground: 100), windows: [
            WindowRule(kind: .windowType, pattern: "AXStandardWindow", settings: ModificationSettings(enabled: true, foreground: 40, background: 40))])]
        let r = HotkeyLogic.apply(action, to: &s, window: window)
        #expect(r == .window(app: 0, window: 0))
        #expect(s.apps[0].windows[0].settings.foreground == 255 && s.apps[0].windows[0].settings.background == 255)
        #expect(s.apps[0].settings.foreground == 100)
    }

    @Test func existingActionsUnchanged() {
        var s = Settings()
        s.apps = [AppRule(appID: "com.example.App", settings: ModificationSettings(enabled: true, foreground: 128))]
        HotkeyLogic.apply(.increaseForegroundTransparency, to: &s, window: window)
        #expect(s.apps[0].settings.foreground == 112)
    }
}
