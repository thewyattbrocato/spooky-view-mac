// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore
import Testing
@testable import SpookyView

/// What every window must get right in every language, whatever is in it.
@MainActor @Suite struct LayoutTests {
    private func windows() -> [(String, NSWindow, AnyObject)] {
        var settings = Settings()
        settings.addApp(appID: "com.example.app", displayName: "App")
        settings.apps[0].settings.enabled = true
        let setup = SetupWindowController(settings: settings, onApply: { _ in }, onClose: {})
        setup.selectApp(row: 1)
        let welcome = WelcomeWindowController(skipWelcome: false, onSetupApps: {}, onOpenSettings: {}, onClose: { _ in })
        let preferences = SettingsWindowController(
            preferences: AppPreferences(launchAtLogin: false, disableUpdateCheck: false, skipWelcome: false,
                                        allowFullTransparency: false, enableHotkeys: false, disableHotkeyAutosave: false,
                                        restoreOnPause: false), onOK: { _ in }, onClose: {})
        let addApp = AddAppSheet { _, _ in }
        let addWindow = AddWindowSheet(rows: []) { _, _ in }
        return [("setup", setup.window, setup), ("welcome", welcome.window, welcome),
                ("settings", preferences.window, preferences), ("add app", addApp.window, addApp),
                ("add window", addWindow.window, addWindow)]
    }

    private func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }

    private func inEveryLanguage(_ check: (Language, String, [NSView]) -> Void) {
        let before = L10n.language
        defer { L10n.language = before }
        for language in Language.allCases {
            L10n.language = language
            for (name, window, owner) in windows() {
                withExtendedLifetime(owner) { check(language, name, all(window.contentView!)) }
            }
        }
    }

    /// What the text needs beyond its frame; nil when it fits.
    private func overflow(_ view: NSView) -> String? {
        if let button = view as? NSButton, !(view is NSPopUpButton) {
            let needed = button.cell!.cellSize.width
            return needed > button.frame.width + 1 ? "\"\(button.title)\" needs \(Int(needed)), has \(Int(button.frame.width))" : nil
        }
        guard let label = view as? NSTextField, !label.isEditable, !label.stringValue.isEmpty, let cell = label.cell else { return nil }
        if cell.wraps {
            let needed = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: label.frame.width, height: 10_000)).height
            return needed > label.frame.height + 1 ? "\"\(label.stringValue.prefix(50))…\" needs height \(Int(needed)), has \(Int(label.frame.height))" : nil
        }
        let needed = cell.cellSize.width
        return needed > label.frame.width + 1 ? "\"\(label.stringValue)\" needs \(Int(needed)), has \(Int(label.frame.width))" : nil
    }

    /// The windows have fixed sizes.
    @Test func everyTextFits() {
        inEveryLanguage { language, name, views in
            for view in views where !(view.superview is NSBox) {  // a box lays out its own title
                if let problem = overflow(view) { Issue.record("\(language.rawValue) \(name): \(problem)") }
            }
        }
    }

    @Test func aTextThatIsCutOffIsFound() {
        let text = "A text that is much too long"
        #expect(overflow(UI.label(text, frame: NSRect(x: 0, y: 0, width: 60, height: 18))) != nil)
        #expect(overflow(UI.label(text, frame: NSRect(x: 0, y: 0, width: 60, height: 18), wraps: true)) != nil)
        #expect(overflow(UI.button(text, frame: NSRect(x: 0, y: 0, width: 60, height: 32), target: nil, action: nil)) != nil)
    }

    /// Both states of a permission, whichever this Mac is in.
    @Test func bothPermissionStatesFit() {
        inEveryLanguage { language, name, _ in
            for key in [L10nKey.permissionGranted, .permissionNotGranted] where name == "welcome" {
                let label = UI.label(L10n.string(key), frame: NSRect(x: 0, y: 0, width: 112, height: 18), secondary: true)
                #expect(overflow(label) == nil, "\(language)")
            }
        }
    }

    /// VoiceOver reads these names; without one it only says "slider" or "table".
    @Test func everyControlHasItsOwnName() {
        inEveryLanguage { language, name, views in
            let controls = views.filter {
                $0 is NSButton || $0 is NSSlider || $0 is NSTableView || ($0 as? NSTextField)?.isEditable == true
            }
            let names = controls.map { $0.accessibilityLabel() ?? "" }
            #expect(!names.contains(""), "\(language) \(name): \(names)")
            #expect(Set(names).count == names.count, "\(language) \(name): \(names)")
        }
    }
}
