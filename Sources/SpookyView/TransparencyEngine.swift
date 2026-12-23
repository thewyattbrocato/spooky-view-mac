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
    private var subroles = SubroleCache()
    private var contentRequestInFlight = false
    private var contentRequestPending = false
    private var lastContentRequest = Date.distantPast
    private var observers: [NSObjectProtocol] = []

    /// While paused no new windows are changed and opacity is frozen; existing
    /// overlays keep following their windows unless they were restored.
    private(set) var isPaused = false

    /// The person stopped the recording from the macOS menu bar.
    var onStoppedByUser: (() -> Void)?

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
                MainActor.assumeIsolated {
                    guard let self, !self.sessions.isEmpty else { return }
                    for session in self.sessions.values { session.screensChanged() }
                    self.requestContent()
                }
            })
        // Sleep stops the capture; do not sit out the retry delay after waking up.
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.sessions.values.forEach { $0.retryCaptureNow() } }
            })
        }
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
        let rules = currentRules()
        // Nothing to show and nothing to remove: leave the window server alone.
        guard !sessions.isEmpty || (rules.canChangeWindows && !isPaused) else {
            identities.prune(keeping: [])  // process ids are reused
            return
        }
        guard Permissions.screenRecordingGranted else {
            if !sessions.isEmpty { restoreAll() }
            return
        }
        let now = Date()
        let ownPID = getpid()
        let entries = WindowCatalog.onScreenWindows()
        let targets = entries.filter { WindowCatalog.isUsable($0, ownPID: ownPID) }
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let focusedID = targets.first(where: { $0.pid == frontPID })?.id
        let mouseDown = (NSEvent.pressedMouseButtons & 1) != 0
        var seen = Set<CGWindowID>()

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

            let isFocused = target.id == focusedID
            switch OverlayPlanner.action(isPaused: isPaused, isFocused: isFocused, current: existing?.effect,
                                         wanted: effect(for: target, isFocused: isFocused, rules: rules, now: now)) {
            case .leave: break
            case .remove:
                existing?.close()
                sessions[target.id] = nil
            case .show(let effect, let pinned):
                let session = existing ?? makeSession(for: target)
                session.apply(frame: target.frame, effect: effect, pinned: pinned)
            }
        }

        // Windows that closed, minimized, hid or left this Space.
        for (id, session) in sessions where !seen.contains(id) {
            session.close()
            sessions[id] = nil
        }
        let pids = Set(targets.map(\.pid))
        subroles.prune(windows: seen, pids: pids)
        identities.prune(keeping: pids)

        keepOverlaysDirectlyAboveTargets(entries)
        // New overlays, and overlays whose capture stopped or could not start.
        if !contentRequestInFlight, sessions.values.contains(where: { $0.wantsCapture(at: now) }) { requestContent() }
    }

    private func currentRules() -> CompiledRules {
        let settings = settingsProvider()
        if let compiled, compiled.settings == settings { return compiled.rules }
        let rules = CompiledRules(settings)
        compiled = (settings, rules)
        return rules
    }

    /// The effect the rules ask for, or nil when the owning app is unknown.
    private func effect(for target: WindowEntry, isFocused: Bool, rules: CompiledRules, now: Date) -> WindowEffect? {
        guard let identity = identities.identity(for: target.pid) else { return nil }
        var subrole: String?
        if rules.needsSubrole(appID: identity.appID) {
            subrole = subroles.subrole(of: target.id, pid: target.pid, now: now) { AXHelper.subroles(of: target.pid) }
        }
        return rules.effect(for: WindowIdentity(appID: identity.appID, subrole: subrole, title: target.title),
                            isFocused: isFocused)
    }

    private func makeSession(for target: WindowEntry) -> OverlaySession {
        let session = OverlaySession(targetID: target.id, pid: target.pid)
        session.needsContent = { [weak self] in self?.requestContent() }
        session.onStoppedByUser = { [weak self] in self?.onStoppedByUser?() }
        sessions[target.id] = session
        return session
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
                        let own = Set(self.sessions.values.map(\.windowNumber))
                        for session in self.sessions.values {
                            session.configureCapture(content: content, ownWindowIDs: own)
                        }
                    } else {
                        // For example while the screen is locked; the tracking loop asks again.
                        let now = Date()
                        for session in self.sessions.values where session.wantsCapture(at: now) {
                            session.captureFailed(at: now)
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
