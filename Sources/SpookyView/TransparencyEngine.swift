// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: WindowsEnum.cpp (SetWindowsModifications,
// the win-event hooks, TogglePause, RestoreWindows). Modified 2026-12-08: a
// 10 Hz tracking loop over CGWindowList replaces SetWinEventHook, and overlays
// (OverlaySession) replace layered-window alpha.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ScreenCaptureKit
import SpookyCore

/// Applies the rules to every on-screen window, like upstream's
/// SetWindowsModifications, and keeps the overlays in step with their windows.
@MainActor
final class TransparencyEngine {
    private let settingsProvider: () -> Settings
    private var sessions: [CGWindowID: OverlaySession] = [:]
    private var timer: Timer?
    private let identities = AppIdentityCache()
    /// Rules compiled from the last settings seen; rebuilt only when they change.
    private var compiled: (settings: Settings, rules: CompiledRules)?
    private var subroles: [CGWindowID: String] = [:]
    private var content: SCShareableContent?
    private var contentRequestInFlight = false
    private var contentRequestPending = false
    private var lastContentRequest = Date.distantPast
    private var observers: [NSObjectProtocol] = []

    /// While paused no new windows are changed and opacity is frozen; existing
    /// overlays keep following their windows unless they were restored.
    private(set) var isPaused = false

    init(settingsProvider: @escaping () -> Settings) {
        self.settingsProvider = settingsProvider
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.didHideApplicationNotification, NSWorkspace.didUnhideApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.requestContent() }
            })
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for observer in observers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        restoreAll()
    }

    /// Upstream TogglePause: pausing stops applying rules; with "Restore windows
    /// on pause" every window is returned to normal.
    func setPaused(_ paused: Bool, restoreWindows: Bool) {
        isPaused = paused
        if paused && restoreWindows { restoreAll() }
        tick()
    }

    /// Re-applies the rules now (after settings change).
    func refresh() { tick() }

    /// Removes every overlay (upstream RestoreWindows).
    func restoreAll() {
        for session in sessions.values { session.close() }
        sessions.removeAll()
    }

    // MARK: Tracking loop

    private func tick() {
        guard Permissions.screenRecordingGranted else {
            if !sessions.isEmpty { restoreAll() }
            return
        }
        let ownPID = getpid()
        let entries = WindowCatalog.onScreenWindows()
        let targets = entries.filter { WindowCatalog.isUsable($0, ownPID: ownPID) }
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let focusedID = targets.first(where: { $0.pid == frontPID })?.id
        let mouseDown = (NSEvent.pressedMouseButtons & 1) != 0
        let settings = settingsProvider()
        let rules: CompiledRules
        if let cached = compiled, cached.settings == settings {
            rules = cached.rules
        } else {
            rules = CompiledRules(settings)
            compiled = (settings, rules)
        }
        var seen = Set<CGWindowID>()
        var created = false

        for target in targets {
            seen.insert(target.id)
            let existing = sessions[target.id]

            // Drop the effect while the window is dragged or resized; restore on mouse-up.
            if let existing {
                if mouseDown && existing.frame != target.frame {
                    existing.setDragSuspended(true)
                } else if !mouseDown && existing.dragSuspended {
                    existing.setDragSuspended(false)
                }
            }

            if isPaused {
                // Frozen: keep existing overlays aligned, change nothing else.
                if let existing { existing.apply(frame: target.frame, alpha: existing.alpha, pinned: existing.pinned) }
                continue
            }

            guard let identity = identities.identity(for: target.pid) else { continue }
            var subrole: String?
            if rules.needsSubrole(appID: identity.appID) {
                subrole = self.subrole(for: target)
            }
            let window = WindowIdentity(appID: identity.appID, subrole: subrole, title: target.title)
            let isFocused = target.id == focusedID
            let effect = rules.effect(for: window, isFocused: isFocused)

            if effect.isNeutral {
                if let existing {
                    existing.close()
                    sessions[target.id] = nil
                }
                continue
            }

            let session: OverlaySession
            if let existing {
                session = existing
            } else {
                session = OverlaySession(targetID: target.id, pid: target.pid)
                session.needsContent = { [weak self] in self?.requestContent() }
                sessions[target.id] = session
                created = true
            }
            session.apply(frame: target.frame, alpha: effect.alpha, pinned: effect.alwaysOnTop && !isFocused)
        }

        // Windows that closed, minimized, hid or left this Space.
        for (id, session) in sessions where !seen.contains(id) {
            session.close()
            sessions[id] = nil
        }
        subroles = subroles.filter { seen.contains($0.key) }
        identities.prune(keeping: Set(targets.map(\.pid)))

        keepOverlaysDirectlyAboveTargets(entries)
        if created { requestContent() }
    }

    /// Each see-through overlay must sit directly above its window; activating
    /// an app reorders its windows, so re-order the overlay when that changes.
    private func keepOverlaysDirectlyAboveTargets(_ entries: [WindowEntry]) {
        guard !sessions.isEmpty else { return }
        var index: [CGWindowID: Int] = [:]
        for (i, entry) in entries.enumerated() { index[entry.id] = i }
        for session in sessions.values where !session.pinned {
            guard let targetIndex = index[session.targetID] else { continue }
            if index[session.windowNumber] != targetIndex - 1 {
                session.orderAboveTarget()
            }
        }
    }

    private func subrole(for target: WindowEntry) -> String? {
        if let cached = subroles[target.id] { return cached }
        let found = AXHelper.subroles(of: target.pid)
        for (id, value) in found { subroles[id] = value }
        return found[target.id]
    }

    // MARK: Shareable content

    /// Fetches the current displays and windows for ScreenCaptureKit filters.
    /// Coalesced and throttled to at most one request per half second.
    private func requestContent() {
        if contentRequestInFlight {
            contentRequestPending = true
            return
        }
        let wait = 0.5 - Date().timeIntervalSince(lastContentRequest)
        if wait > 0 {
            contentRequestInFlight = true
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                MainActor.assumeIsolated {
                    self?.contentRequestInFlight = false
                    self?.requestContent()
                }
            }
            return
        }
        contentRequestInFlight = true
        lastContentRequest = Date()
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [weak self] content, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.contentRequestInFlight = false
                    if let content {
                        self.content = content
                        let own = Set(self.sessions.values.map(\.windowNumber))
                        for session in self.sessions.values {
                            session.configureCapture(content: content, ownWindowIDs: own)
                        }
                    }
                    if self.contentRequestPending {
                        self.contentRequestPending = false
                        self.requestContent()
                    }
                }
            }
        }
    }
}
