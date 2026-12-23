// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CSettingsDialog.cpp and the
// IDD_SETTINGS dialog in SpookyView.rc. Modified 2026-12-08: launch at login
// uses SMAppService and the hotkey help lists the Mac keys.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ServiceManagement
import SpookyCore

/// The values the Settings window edits.
struct AppPreferences {
    var launchAtLogin: Bool
    var disableUpdateCheck: Bool
    var skipWelcome: Bool
    var allowFullTransparency: Bool
    var enableHotkeys: Bool
    var disableHotkeyAutosave: Bool
    var restoreOnPause: Bool
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let onOK: (AppPreferences) -> Void
    private let onClose: () -> Void
    private var boxes: [NSButton] = []

    init(preferences: AppPreferences, onOK: @escaping (AppPreferences) -> Void, onClose: @escaping () -> Void) {
        self.onOK = onOK
        self.onClose = onClose
        window = UI.makeWindow(title: L10n.string(.settingsTitle), size: NSSize(width: 500, height: 520))
        super.init()
        window.delegate = self
        build(preferences)
    }

    private func build(_ p: AppPreferences) {
        let view = window.contentView!
        let items: [(L10nKey, Bool)] = [
            (.settingLaunchAtLogin, p.launchAtLogin),
            (.settingDisableUpdateCheck, p.disableUpdateCheck),
            (.settingSkipWelcome, p.skipWelcome),
            (.settingAllowFullTransparency, p.allowFullTransparency),
            (.settingEnableHotkeys, p.enableHotkeys),
            (.settingDisableHotkeyAutosave, p.disableHotkeyAutosave),
            (.settingRestoreOnPause, p.restoreOnPause),
        ]
        var y: CGFloat = 482
        for (key, value) in items {
            let box = UI.checkbox(L10n.string(key), frame: NSRect(x: 20, y: y, width: 460, height: 22), target: nil, action: nil)
            box.state = value ? .on : .off
            view.addSubview(box)
            boxes.append(box)
            y -= 26
        }
        let help = UI.label(Self.hotkeyHelp(), frame: NSRect(x: 20, y: 60, width: 460, height: y - 66),
                            size: NSFont.smallSystemFontSize, wraps: true)
        help.isSelectable = true
        view.addSubview(help)
        view.addSubview(UI.button(L10n.string(.ok), frame: NSRect(x: 262, y: 14, width: 110, height: 32),
                                  target: self, action: #selector(ok), isDefault: true))
        view.addSubview(UI.button(L10n.string(.cancel), frame: NSRect(x: 374, y: 14, width: 110, height: 32),
                                  target: self, action: #selector(cancel), isCancel: true))
    }

    /// The same setting was changed in the Welcome window; OK must not undo that.
    func setSkipWelcome(_ skip: Bool) { boxes[2].state = skip ? .on : .off }

    /// Same structure as the upstream help text, with the Mac keys.
    static func hotkeyHelp() -> String {
        func line(_ key: L10nKey, _ action: HotkeyAction) -> String {
            L10n.format(key, HotkeyLogic.shortcutText(action))
        }
        return [
            L10n.string(.hotkeysHeading), "",
            L10n.string(.hotkeysActiveWindowIntro), "",
            line(.hotkeysAlwaysOnTop, .toggleAlwaysOnTop), "",
            L10n.string(.hotkeysForegroundHeading),
            line(.hotkeysToggle, .toggleTransparency),
            line(.hotkeysIncrease, .increaseForegroundTransparency),
            line(.hotkeysReduce, .reduceForegroundTransparency), "",
            L10n.string(.hotkeysBackgroundHeading),
            line(.hotkeysToggle, .toggleSeparateBackground),
            line(.hotkeysIncrease, .increaseBackgroundTransparency),
            line(.hotkeysReduce, .reduceBackgroundTransparency),
        ].joined(separator: "\n")
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func ok() {
        let v = boxes.map { $0.state == .on }
        onOK(AppPreferences(launchAtLogin: v[0], disableUpdateCheck: v[1], skipWelcome: v[2],
                            allowFullTransparency: v[3], enableHotkeys: v[4], disableHotkeyAutosave: v[5],
                            restoreOnPause: v[6]))
        window.close()
    }

    @objc private func cancel() { window.close() }

    func windowWillClose(_ notification: Notification) { onClose() }
}

/// The part of SMAppService that is used here; replaced in tests.
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

/// "Start program when this user logs in" (upstream used the Run registry key).
enum LoginItem {
    enum Outcome { case done, needsApproval }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// macOS refuses an item that the person switched off in System Settings, with an error
    /// that does not say so; only they can switch it on again, there.
    static func set(_ enabled: Bool, service: LoginItemService = SMAppService.mainApp) throws -> Outcome {
        if enabled {
            guard service.status != .enabled else { return .done }
            do { try service.register() } catch {
                guard service.status == .requiresApproval else { throw error }
            }
            return service.status == .requiresApproval ? .needsApproval : .done
        }
        if service.status == .enabled || service.status == .requiresApproval { try service.unregister() }
        return .done
    }
}
