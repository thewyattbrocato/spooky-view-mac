// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ScreenCaptureKit
import SpookyCore
import Testing
@testable import SpookyView

/// All controls of a window, depth first.
@MainActor private func controls<T: NSView>(_ type: T.Type, in window: NSWindow) -> [T] {
    func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
    return all(window.contentView!).compactMap { $0 as? T }
}

@MainActor private func button(_ key: L10nKey, in window: NSWindow) -> NSButton {
    controls(NSButton.self, in: window).first { $0.title == L10n.string(key) }!
}

@MainActor @Suite struct SetupWindowTests {
    private func rule(_ foreground: UInt8, enabled: Bool = true) -> ModificationSettings {
        ModificationSettings(enabled: enabled, foreground: foreground)
    }

    private func controller(_ settings: Settings) -> (SetupWindowController, apps: NSTableView, windows: NSTableView) {
        let controller = SetupWindowController(settings: settings, onApply: { _ in }, onClose: {})
        let tables = controls(NSTableView.self, in: controller.window)
        return (controller, tables[0], tables[1])
    }

    /// The next app takes over the removed app's row but may have fewer window rules.
    @Test func removingAnAppWithASelectedWindowRuleKeepsAValidSelection() {
        var settings = Settings()
        settings.addApp(appID: "com.example.many")
        for pattern in ["a", "b", "c"] { settings.addWindow(appIndex: 0, kind: .titleContains, pattern: pattern) }
        settings.addApp(appID: "com.example.none")
        let (c, apps, windows) = controller(settings)
        c.selectApp(row: 1)
        windows.selectRowIndexes([3], byExtendingSelection: false)

        controls(NSButton.self, in: c.window).filter { $0.title == L10n.string(.remove) }[0].performClick(nil)
        #expect(c.working.apps.map(\.appID) == ["com.example.none"])
        #expect(apps.selectedRow == 1)
        #expect(windows.selectedRow == 0)

        // Editing now changes the app that is shown, and nothing is out of range.
        button(.enableTransparency, in: c.window).performClick(nil)
        #expect(c.working.apps[0].settings.enabled)
    }

    @Test func removingAnAppShowsTheNextAppNotOneOfItsWindowRules() {
        var settings = Settings()
        for app in ["com.example.first", "com.example.second"] {
            let index = settings.addApp(appID: app)
            for pattern in ["a", "b", "c"] { settings.addWindow(appIndex: index, kind: .titleContains, pattern: pattern) }
        }
        let (c, _, windows) = controller(settings)
        c.selectApp(row: 1)
        windows.selectRowIndexes([2], byExtendingSelection: false)
        controls(NSButton.self, in: c.window).filter { $0.title == L10n.string(.remove) }[0].performClick(nil)
        #expect(windows.selectedRow == 0)
        button(.enableTransparency, in: c.window).performClick(nil)
        #expect(c.working.apps[0].settings.enabled)
        #expect(!c.working.apps[0].windows[1].settings.enabled)
    }

    @Test func removingTheLastAppShowsWhatIsLeft() {
        var settings = Settings()
        for app in ["com.example.first", "com.example.second"] { settings.addApp(appID: app) }
        settings.addWindow(appIndex: 1, kind: .titleContains, pattern: "a")
        let (c, apps, windows) = controller(settings)
        let remove = controls(NSButton.self, in: c.window).filter { $0.title == L10n.string(.remove) }[0]
        c.selectApp(row: 2)
        windows.selectRowIndexes([1], byExtendingSelection: false)
        remove.performClick(nil)
        #expect(apps.selectedRow == 1)
        #expect(windows.numberOfRows == 1)
        remove.performClick(nil)
        #expect(c.working.apps.isEmpty)
        #expect(apps.selectedRow == 0)          // [All other apps]
        #expect(windows.numberOfRows == 0)
        #expect(!remove.isEnabled)
    }

    @Test func hotkeyIsShownWithoutUndoingAnUnappliedEdit() {
        var settings = Settings()
        settings.addApp(appID: "com.example.editor")
        settings.apps[0].settings = rule(128, enabled: false)
        let (c, _, _) = controller(settings)
        c.selectApp(row: 1)
        button(.enableTransparency, in: c.window).performClick(nil)   // ticked, not applied yet
        // The hotkey then turns the live rule on as well.
        settings.apps[0].settings.enabled = true
        c.mirrorHotkey(.toggleTransparency, from: settings, .app(0),
                       window: WindowIdentity(appID: "com.example.editor"), appName: "Editor")
        #expect(c.working.apps[0].settings.enabled)
        #expect(button(.enableTransparency, in: c.window).state == .on)
    }
}

@MainActor @Suite struct SkipWelcomeTests {
    private func welcome(skip: Bool, onClose: @escaping (Bool) -> Void) -> WelcomeWindowController {
        WelcomeWindowController(skipWelcome: skip, onSetupApps: {}, onOpenSettings: {}, onClose: onClose)
    }

    @Test func welcomeWindowTakesOverAChangeMadeInSettings() {
        var closedWith: Bool?
        let c = welcome(skip: false) { closedWith = $0 }
        c.setSkipWelcome(true)
        c.window.close()
        #expect(closedWith == true)
    }

    @Test func settingsWindowTakesOverAChangeMadeInWelcome() {
        var result: AppPreferences?
        let c = SettingsWindowController(
            preferences: AppPreferences(launchAtLogin: false, disableUpdateCheck: true, skipWelcome: false,
                                        allowFullTransparency: false, enableHotkeys: true, disableHotkeyAutosave: false,
                                        restoreOnPause: true),
            onOK: { result = $0 }, onClose: {})
        c.setSkipWelcome(true)
        button(.ok, in: c.window).performClick(nil)
        #expect(result?.skipWelcome == true)
        // The neighbours are untouched.
        #expect(result?.disableUpdateCheck == true)
        #expect(result?.allowFullTransparency == false)
        #expect(result?.enableHotkeys == true)
        #expect(result?.restoreOnPause == true)
    }
}

@MainActor @Suite struct AddSheetTests {
    @Test func typedIdentifierDoesNotGetThePickedAppsName() {
        let sheet = AddAppSheet { _, _ in }
        sheet.choose(id: "com.example.picked", name: "Picked")
        #expect(sheet.displayName(for: "com.example.PICKED") == "Picked")
        #expect(sheet.displayName(for: "com.example.typed") == "com.example.typed")
    }

    private func windowSheet() -> AddWindowSheet {
        AddWindowSheet(rows: [.init(type: "AXStandardWindow", title: "Inbox"), .init(type: nil, title: "Untyped")]) { _, _ in }
    }

    @Test func switchingTheMatchOffersTheMatchingValue() {
        let sheet = windowSheet()
        sheet.selectWindow(row: 0)
        #expect(sheet.field.stringValue == "AXStandardWindow")
        sheet.kindPopup.selectItem(at: 1)
        sheet.kindChanged()
        #expect(sheet.field.stringValue == "Inbox")
        sheet.kindPopup.selectItem(at: 0)
        sheet.kindChanged()
        #expect(sheet.field.stringValue == "AXStandardWindow")
        // Without a known type the title is offered.
        sheet.selectWindow(row: 1)
        #expect(sheet.kindPopup.indexOfSelectedItem == 1)
        #expect(sheet.field.stringValue == "Untyped")
    }

    /// A typed title can never match as a window type.
    @Test func pickingAWindowSetsBothTheMatchAndItsValue() {
        let sheet = windowSheet()
        sheet.kindPopup.selectItem(at: 1)
        sheet.kindChanged()
        sheet.field.stringValue = "Drafts"
        sheet.selectWindow(row: 0)
        #expect(sheet.kindPopup.indexOfSelectedItem == 0)
        #expect(sheet.field.stringValue == "AXStandardWindow")
    }

    @Test func typedValueIsKept() {
        let sheet = windowSheet()
        sheet.selectWindow(row: 0)
        sheet.field.stringValue = "Drafts"
        sheet.kindPopup.selectItem(at: 1)
        sheet.kindChanged()
        #expect(sheet.field.stringValue == "Drafts")
    }
}

@MainActor @Suite struct OverlaySessionTests {
    fileprivate func session(height: CGFloat = 1000) -> OverlaySession {
        let session = OverlaySession(targetID: 1, pid: 1, panel: HiddenPanel())
        session.primaryHeight = { height }
        session.findDisplay = { _ in (id: 1, bounds: CGRect(x: 0, y: 0, width: 2000, height: height), scale: 2) }
        return session
    }

    /// Window-server frames are measured from the top, panels from the bottom of the main display.
    @Test func panelMovesWhenOnlyTheDisplayChanges() {
        let s = session(height: 1000)
        defer { s.close() }
        let frame = CGRect(x: 100, y: 50, width: 300, height: 200)
        s.apply(frame: frame, effect: WindowEffect(alpha: 128, alwaysOnTop: false), pinned: false)
        #expect(s.panel.frame == NSRect(x: 100, y: 750, width: 300, height: 200))
        s.primaryHeight = { 800 }
        s.screensChanged()
        #expect(s.panel.frame == NSRect(x: 100, y: 550, width: 300, height: 200))
    }

    @Test func overlayStaysOnAWindowUnderTheMenuBar() {
        let height = NSScreen.screens.first?.frame.height ?? 1000   // a build machine may have no screen
        let s = session(height: height)
        defer { s.close() }
        for y in [CGFloat(0), -40] {
            s.apply(frame: CGRect(x: 100, y: y, width: 300, height: 200),
                    effect: WindowEffect(alpha: 128, alwaysOnTop: false), pinned: false)
            #expect(s.panel.frame.maxY == height - y)
        }
    }

    @Test func overlayLetsClicksThroughAndTheCopyTakesThem() {
        let s = session()
        defer { s.close() }
        let frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        let effect = WindowEffect(alpha: 128, alwaysOnTop: true)
        s.apply(frame: frame, effect: effect, pinned: false)
        #expect(s.panel.ignoresMouseEvents)
        #expect(s.panel.level == .normal)
        s.apply(frame: frame, effect: effect, pinned: true)
        #expect(s.panel.level == .floating)
        s.received(IOSurface(properties: [.width: 2, .height: 2, .bytesPerElement: 4])!, background: false)
        #expect(!s.panel.ignoresMouseEvents)
        s.apply(frame: frame, effect: effect, pinned: false)
        #expect(s.panel.ignoresMouseEvents)
        #expect(s.panel.level == .normal)
    }

    @Test func dragHidesTheOverlayUntilItEnds() {
        let s = session()
        defer { s.close() }
        s.apply(frame: CGRect(x: 0, y: 0, width: 200, height: 200), effect: WindowEffect(alpha: 51, alwaysOnTop: false), pinned: false)
        #expect(abs(s.panel.alphaValue - 0.8) < 0.01)
        s.setDragSuspended(true)
        #expect(s.panel.alphaValue == 0)
        s.setDragSuspended(false)
        #expect(abs(s.panel.alphaValue - 0.8) < 0.01)
    }

    @Test func failedCaptureIsRetriedLater() {
        let s = session()
        defer { s.close() }
        let now = Date()
        #expect(s.wantsCapture(at: now))
        s.captureFailed(at: now)
        #expect(!s.wantsCapture(at: now))
        #expect(s.wantsCapture(at: now.addingTimeInterval(1)))
        s.captureFailed(at: now)
        s.retryCaptureNow()
        #expect(s.wantsCapture(at: now))
    }
}

extension OverlaySessionTests {
    /// The background keeps delivering frames while the capture of the window itself fails.
    @Test func backgroundFramesDoNotSpeedUpRetriesOfTheWindow() throws {
        let s = session()
        defer { s.close() }
        s.apply(frame: CGRect(x: 0, y: 0, width: 200, height: 200),
                effect: WindowEffect(alpha: 128, alwaysOnTop: true), pinned: true)
        let surface = try #require(IOSurface(properties: [.width: 2, .height: 2, .bytesPerElement: 4]))
        let now = Date()
        for _ in 0..<8 { s.captureFailed(at: now) }
        #expect(!s.wantsCapture(at: now.addingTimeInterval(9)))
        // Give the background a stream, so that only the copy is waiting.
        s.makeCapture = { FakeCapture(target: 1, onFrame: $0, onStop: $1) }
        s.configureCapture(content: FakeContent(windows: []), ownWindowIDs: [])
        s.received(surface, background: true)
        #expect(!s.wantsCapture(at: now.addingTimeInterval(9)))
        s.received(surface, background: false)
        #expect(s.wantsCapture(at: now))          // the window's own frame does reset it
        for _ in 0..<8 { s.captureFailed(at: now) }
        s.retryCaptureNow()
        #expect(s.wantsCapture(at: now))
    }
}

/// SpookyCore spells these out because it does not import ScreenCaptureKit.
@Suite struct ScreenCaptureKitFactsTests {
    @Test func userStopIsRecognised() {
        func reason(_ code: SCStreamError.Code) -> CaptureStopReason {
            CaptureStopReason(NSError(domain: SCStreamErrorDomain, code: code.rawValue))
        }
        #expect(reason(.userStopped) == .user)
        #expect(reason(.userDeclined) == .failure)
        for code in [SCStreamError.Code.failedToStart, .noCaptureSource, .internalError] {
            #expect(CaptureStopReason(NSError(domain: SCStreamErrorDomain, code: code.rawValue)) == .failure)
        }
    }
}
