// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CIntroDialog.cpp and the IDD_INTRO
// dialog in SpookyView.rc. Modified 2026-12-08: shows the menu bar item instead
// of the Windows notification-area screenshot, and adds the macOS permissions.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore

@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let skipBox: NSButton
    private let onSetupApps: () -> Void
    private let onOpenSettings: () -> Void
    private let onClose: (_ skipWelcome: Bool) -> Void
    private var statusLabels: [NSTextField] = []
    private var grantButtons: [NSButton] = []
    private var staleHint: NSTextField!
    private var repairButton: NSButton!
    private var activationObserver: NSObjectProtocol?
    private var timer: Timer?

    init(skipWelcome: Bool, onSetupApps: @escaping () -> Void, onOpenSettings: @escaping () -> Void,
         onClose: @escaping (Bool) -> Void) {
        self.onSetupApps = onSetupApps
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose
        window = UI.makeWindow(title: AppInfo.name, size: NSSize(width: 500, height: 616))
        skipBox = UI.checkbox(L10n.string(.doNotShowAgain), frame: NSRect(x: 20, y: 20, width: 300, height: 22),
                              target: nil, action: nil)
        skipBox.state = skipWelcome ? .on : .off
        super.init()
        window.delegate = self
        build()
        refreshPermissions()
    }

    private func build() {
        let view = window.contentView!
        let ghost = NSImageView(frame: NSRect(x: 20, y: 476, width: 120, height: 120))
        ghost.image = Icons.ghost
        ghost.imageScaling = .scaleProportionallyUpOrDown
        view.addSubview(ghost)
        view.addSubview(UI.label(L10n.format(.welcomeTitle, AppInfo.name), frame: NSRect(x: 156, y: 496, width: 330, height: 80),
                                 bold: true, size: 22, wraps: true))
        view.addSubview(UI.label(L10n.string(.welcomeText), frame: NSRect(x: 20, y: 422, width: 460, height: 40), wraps: true))
        view.addSubview(MenuBarPreview(frame: NSRect(x: 125, y: 374, width: 250, height: 40)))

        // Permissions
        view.addSubview(UI.label(L10n.string(.permissionsHeading), frame: NSRect(x: 20, y: 340, width: 460, height: 20), bold: true))
        let rows: [(L10nKey, Selector)] = [(.permissionScreenRecording, #selector(grantScreenRecording)),
                                           (.permissionAccessibility, #selector(grantAccessibility))]
        var y: CGFloat = 308
        for (key, action) in rows {
            view.addSubview(UI.label(L10n.string(key), frame: NSRect(x: 20, y: y + 4, width: 244, height: 18)))
            let status = UI.label("", frame: NSRect(x: 266, y: y + 4, width: 112, height: 18), secondary: true)
            view.addSubview(status)
            statusLabels.append(status)
            let button = UI.button(L10n.string(.permissionGrant), frame: NSRect(x: 380, y: y - 2, width: 104, height: 30),
                                   target: self, action: action)
            UI.name(button, .permissionGrant, key)
            view.addSubview(button)
            grantButtons.append(button)
            y -= 32
        }
        staleHint = UI.label(L10n.string(.permissionStaleHint), frame: NSRect(x: 20, y: 202, width: 340, height: 54),
                             size: NSFont.smallSystemFontSize, wraps: true, secondary: true)
        view.addSubview(staleHint)
        repairButton = UI.button(L10n.string(.permissionRepair), frame: NSRect(x: 380, y: 214, width: 104, height: 30),
                                 target: self, action: #selector(repairAccessibility))
        UI.name(repairButton, .permissionRepair, .permissionAccessibility)
        view.addSubview(repairButton)
        view.addSubview(UI.label(L10n.string(.permissionsExplanation), frame: NSRect(x: 20, y: 96, width: 460, height: 92),
                                 size: NSFont.smallSystemFontSize, wraps: true, secondary: true))

        view.addSubview(UI.button(L10n.string(.setupAppsButton), frame: NSRect(x: 16, y: 54, width: 160, height: 32),
                                  target: self, action: #selector(setupApps)))
        view.addSubview(UI.button(L10n.string(.openSettingsButton), frame: NSRect(x: 180, y: 54, width: 160, height: 32),
                                  target: self, action: #selector(openSettings)))
        view.addSubview(skipBox)
        view.addSubview(UI.button(L10n.string(.close), frame: NSRect(x: 374, y: 14, width: 110, height: 32),
                                  target: self, action: #selector(closeWindow), isDefault: true))
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        timer?.invalidate()
        refreshPermissions()
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The same setting was changed in the Settings window; closing this window must not undo that.
    func setSkipWelcome(_ skip: Bool) { skipBox.state = skip ? .on : .off }

    private func refreshPermissions() {
        let granted = [Permissions.screenRecordingGranted, Permissions.accessibilityGranted]
        for (i, ok) in granted.enumerated() {
            statusLabels[i].stringValue = L10n.string(ok ? .permissionGranted : .permissionNotGranted)
            statusLabels[i].textColor = ok ? .systemGreen : .systemOrange
            grantButtons[i].isEnabled = !ok
        }
        // Offer the repair only while Accessibility is missing.
        staleHint.isHidden = granted[1]
        repairButton.isHidden = granted[1]
    }

    @objc private func grantScreenRecording() { Permissions.requestScreenRecording() }
    @objc private func grantAccessibility() { Permissions.requestAccessibility() }
    @objc private func repairAccessibility() {
        let alert = NSAlert()
        alert.messageText = L10n.string(.permissionRepairTitle)
        alert.informativeText = L10n.format(.permissionRepairText, AppInfo.name)
        alert.addButton(withTitle: L10n.string(.permissionRepair))
        alert.addButton(withTitle: L10n.string(.cancel))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        if let error = Permissions.repairAccessibility() {
            UI.showError(L10n.format(.permissionRepairFailed, error))
        } else {
            let done = NSAlert()
            done.messageText = L10n.format(.permissionRepairDone, AppInfo.name)
            done.addButton(withTitle: L10n.string(.ok))
            done.runModal()
        }
        refreshPermissions()
    }
    @objc private func setupApps() { onSetupApps() }
    @objc private func openSettings() { onOpenSettings() }
    @objc private func closeWindow() { window.close() }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        activationObserver = nil
        onClose(skipBox.state == .on)
    }
}

/// A small drawing of a Mac menu bar with the ghost item, replacing upstream's
/// screenshot of the Windows notification area.
final class MenuBarPreview: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let bar = bounds.insetBy(dx: 1, dy: 6)
        let path = NSBezierPath(roundedRect: bar, xRadius: 7, yRadius: 7)
        NSColor.windowBackgroundColor.blended(withFraction: 0.08, of: .labelColor)?.setFill()
        path.fill()
        NSColor.separatorColor.setStroke()
        path.stroke()

        let ghost = Icons.menuBarGhostTinted(NSColor.labelColor)
        let ghostRect = NSRect(x: bar.midX - 40, y: bar.midY - 9, width: 18, height: 18)
        // Highlight behind the item, like an open menu bar item.
        NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
        NSBezierPath(roundedRect: ghostRect.insetBy(dx: -5, dy: -2), xRadius: 4, yRadius: 4).fill()
        ghost.draw(in: ghostRect)

        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.menuBarFont(ofSize: 0),
                                                         .foregroundColor: NSColor.labelColor]
        let symbols = ["wifi", "battery.75percent"]
        var x = bar.midX - 8
        for name in symbols {
            if let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) {
                let tinted = image.withSymbolConfiguration(.init(pointSize: 13, weight: .regular)) ?? image
                tinted.isTemplate = true
                let size = tinted.size
                let rect = NSRect(x: x, y: bar.midY - size.height / 2, width: size.width, height: size.height)
                NSGraphicsContext.current?.saveGraphicsState()
                NSColor.labelColor.set()
                tinted.draw(in: rect)
                rect.fill(using: .sourceAtop)
                NSGraphicsContext.current?.restoreGraphicsState()
                x += size.width + 12
            }
        }
        ("12:00" as NSString).draw(at: NSPoint(x: x + 4, y: bar.midY - 8), withAttributes: attributes)
    }
}

extension Icons {
    /// The template ghost filled with a colour, for drawing outside the menu bar.
    static func menuBarGhostTinted(_ color: NSColor) -> NSImage {
        let source = menuBarGhost
        return NSImage(size: source.size, flipped: false) { rect in
            source.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
