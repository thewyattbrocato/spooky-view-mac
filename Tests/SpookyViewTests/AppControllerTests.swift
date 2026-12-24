// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore
import Testing
@testable import SpookyView

/// How the parts are connected. The windows are built but not shown, and nothing is
/// registered with the system.
@MainActor @Suite struct AppControllerTests {
    private let store = MemoryStore()

    /// AppKit only enables menu items once the application object exists.
    init() { _ = NSApplication.shared }

    private func saved() -> Settings { SettingsStore(store: store).load().0 }

    private func button(_ key: L10nKey, in window: NSWindow) -> NSButton {
        window.contentView!.subviews.compactMap { $0 as? NSButton }.first { $0.title == L10n.string(key) }!
    }

    // MARK: "Do not show again" is in two windows

    /// Welcome saves its box when it closes, so Settings does not know about it yet.
    @Test func okInSettingsKeepsTheBoxTickedInWelcome() {
        let app = AppController(store: store)
        let welcome = app.makeWelcome()
        button(.doNotShowAgain, in: welcome.window).performClick(nil)
        button(.ok, in: app.makeSettings().window).performClick(nil)
        welcome.window.close()
        #expect(app.settings.skipWelcome)
        #expect(saved().skipWelcome)
    }

    @Test func aChangeInSettingsIsNotUndoneByWelcome() {
        let app = AppController(store: store)
        let welcome = app.makeWelcome()
        let settings = app.makeSettings()
        button(.settingSkipWelcome, in: settings.window).performClick(nil)
        button(.ok, in: settings.window).performClick(nil)
        #expect(button(.doNotShowAgain, in: welcome.window).state == .on)
        welcome.window.close()
        #expect(saved().skipWelcome)
    }

    @Test func aChangeInWelcomeIsNotUndoneBySettings() {
        let app = AppController(store: store)
        let settings = app.makeSettings()
        let welcome = app.makeWelcome()
        button(.doNotShowAgain, in: welcome.window).performClick(nil)
        welcome.window.close()
        button(.ok, in: settings.window).performClick(nil)
        #expect(saved().skipWelcome)
    }

    // MARK: Menu

    @Test func theUpdateItemCannotBeChosenDuringAnUpdate() throws {
        let app = AppController(store: store)
        app.updates = UpdateController(store: store, isDisabled: { true }, onChange: {})
        let menu = app.makeMenu()
        let item = try #require(menu.items.first { $0.action == #selector(AppController.installUpdate) })
        menu.update()
        #expect(item.isEnabled)
        app.updates.isUpdating = true
        menu.update()
        #expect(!item.isEnabled)
        let others = menu.items.filter { $0.target === app && $0 !== item }
        #expect(others.count > 5)
        for other in others { #expect(other.isEnabled, "\(other.title)") }
    }

    @Test func theMenuShowsThePause() throws {
        let mac = PretendMac()
        let app = AppController(store: store)
        app.engine = mac.engine
        let menu = app.makeMenu()
        app.updates = UpdateController(store: store, isDisabled: { true }, onChange: {})
        let item = try #require(menu.items.first { $0.action == #selector(AppController.togglePause) })
        app.togglePause()
        #expect(item.state == .on && mac.engine.isPaused)
        app.togglePause()
        #expect(item.state == .off && !mac.engine.isPaused)
    }
}

@MainActor @Suite struct UnlockObserverTests {
    /// A real distributed notification, under a name of our own. macOS holds these back while
    /// an app is not active (`suspended`), and a menu bar app hardly ever is.
    @Test func isToldAtOnceWhileTheAppIsNotActive() async throws {
        let center = DistributedNotificationCenter.default()
        let before = center.suspended
        center.suspended = true
        defer { center.suspended = before }
        let name = "SpookyViewTests.\(UUID())"
        var count = 0
        let observer = UnlockObserver(name: name) { count += 1 }
        center.postNotificationName(Notification.Name(name), object: nil, userInfo: nil, deliverImmediately: false)
        for _ in 0..<100 where count == 0 { try await Task.sleep(for: .milliseconds(50)) }
        #expect(count == 1)
        observer.stop()
        center.postNotificationName(Notification.Name(name), object: nil, userInfo: nil, deliverImmediately: true)
        try await Task.sleep(for: .milliseconds(200))
        #expect(count == 1)
    }
}
