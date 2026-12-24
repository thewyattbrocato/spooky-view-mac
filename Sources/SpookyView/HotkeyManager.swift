// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CMainWindow.cpp (RegisterHotKeys,
// UnregisterHotKeys, the WM_HOTKEY dispatch). Modified 2026-12-08: uses Carbon
// RegisterEventHotKey, which needs no permission, with Mac default keys.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Carbon.HIToolbox
import SpookyCore

@MainActor
final class HotkeyManager {
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandler: EventHandlerRef?
    private let onAction: (HotkeyAction) -> Void
    /// The same as `HotkeyLogic.modifierSymbols` shows.
    static let modifiers = UInt32(controlKey | optionKey | cmdKey)
    private static let signature: OSType = 0x53_50_4B_56 // 'SPKV'

    init(onAction: @escaping (HotkeyAction) -> Void) {
        self.onAction = onAction
    }

    /// Registers all seven hotkeys. Returns the actions whose keys were taken by
    /// another app (registration failed).
    @discardableResult
    func register() -> [HotkeyAction] {
        unregister()
        installHandlerIfNeeded()
        var failed: [HotkeyAction] = []
        for action in HotkeyAction.allCases {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(action.rawValue))
            let status = RegisterEventHotKey(action.defaultKey.keyCode, Self.modifiers, id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                hotKeyRefs.append(ref)
            } else {
                failed.append(action)
            }
        }
        return failed
    }

    func unregister() {
        for ref in hotKeyRefs { UnregisterEventHotKey(ref) }
        hotKeyRefs.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard status == noErr, hotKeyID.signature == HotkeyManager.signature,
                  let action = HotkeyAction(rawValue: Int(hotKeyID.id)) else { return OSStatus(eventNotHandledErr) }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { MainActor.assumeIsolated { manager.onAction(action) } }
            return noErr
        }, 1, &spec, context, &eventHandler)
    }
}
