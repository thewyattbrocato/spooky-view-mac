// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ScreenCaptureKit
import SpookyCore
import Testing
@testable import SpookyView

@MainActor @Suite struct EngineTests {
    private let mac = PretendMac()

    // MARK: Overlays come and go with the rules

    @Test func aRuleCapturesAndItsEndStopsTheCapture() {
        mac.add(1)
        mac.run(1)
        #expect(mac.sessions.count == 1)
        #expect(mac.running == 1)
        #expect(mac.sessions[0].panel.isVisible)
        mac.settings.apps[0].settings.enabled = false
        mac.run(0.1)
        #expect(mac.running == 0)
        #expect(!mac.sessions[0].panel.isVisible)
    }

    @Test func aClosedWindowStopsItsCapture() {
        mac.add(1)
        mac.add(2)
        mac.run(1)
        #expect(mac.running == 2)
        mac.windows.removeAll { $0.id == 2 }
        mac.run(0.1)
        #expect(mac.running == 1)
    }

    @Test func nothingIsReadWithoutARuleThatHasAnEffect() {
        mac.add(1, alpha: 255)
        mac.run(5)
        #expect(mac.windowReads == 0)
        #expect(mac.loads.isEmpty)
    }

    @Test func losingThePermissionRemovesEverything() {
        mac.add(1)
        mac.run(1)
        mac.granted = false
        mac.run(0.1)
        #expect(mac.running == 0)
        mac.granted = true
        mac.run(1)
        #expect(mac.running == 1)
    }

    @Test func aWorkingCaptureIsLeftAlone() {
        mac.add(1)
        mac.add(2)
        mac.run(1)
        let loads = mac.loads.count
        mac.run(60) { mac.captures.forEach { $0.sendFrame() } }
        #expect(mac.captures.count == 2)
        #expect(mac.loads.count == loads)
    }

    // MARK: What is left out of a capture

    /// An overlay that captures itself, or its window, leaves trails and turns opaque.
    @Test func overlaysAndTheirOwnWindowsAreNeverCaptured() {
        func check() {
            let panels = Set(mac.panels.map(\.windowID))
            let backgrounds = mac.captures.filter { $0.isRunning && $0.excluded != nil }
            #expect(panels.count == mac.windows.count)
            #expect(backgrounds.count == mac.windows.count)
            for capture in backgrounds { #expect(capture.excluded == panels.union([capture.target])) }
        }
        mac.add(1)
        mac.add(2, alwaysOnTop: true)
        mac.front = 1
        mac.run(1)
        check()
        // The captures that run already must leave out a new overlay as well.
        mac.add(3)
        mac.run(1)
        check()
    }

    @Test func aWindowThatIsListedLateIsLeftOutAsSoonAsItIs() {
        mac.unlisted = [1]
        mac.add(1)
        mac.run(1)
        #expect(mac.captures[0].excluded?.contains(1) == false)
        mac.unlisted = []
        mac.run(2)
        #expect(mac.captures[0].excluded?.contains(1) == true)
    }

    /// The capture of the old display goes on, so nothing looks broken from the outside.
    @Test(arguments: [true, false]) func aMoveToAnotherDisplayIsMadeUpForLater(isLocked: Bool) {
        mac.arrangement.append((id: 2, bounds: CGRect(x: 1500, y: 0, width: 1500, height: 1000), scale: 1))
        mac.displays = [1, 2]
        mac.add(1)
        mac.run(1)
        #expect(mac.captures[0].display == 1)
        if isLocked { mac.canCapture = false } else { mac.displays = [1] }
        mac.place(CGRect(x: 1700, y: 100, width: 300, height: 200))
        mac.run(120)
        #expect(mac.captures[0].display == 1)
        #expect(mac.loads.count < 25)
        // Not only after the longest wait, but at once after unlocking.
        #expect(mac.runUntilAsked(within: 31))
        mac.canCapture = true
        mac.displays = [1, 2]
        mac.engine.retryCaptureNow()
        mac.run(0.6)
        #expect(mac.captures[0].display == 2)
        #expect(mac.running == 1)
    }

    /// Something may never be listed; that must not become a question twice a second.
    @Test func aWindowThatIsNeverListedIsAskedForLessAndLessOften() {
        mac.add(1)
        mac.run(1)
        mac.hidesPanels = true
        mac.add(2)
        let loads = mac.loads.count
        mac.run(600)
        #expect(mac.loads.count - loads > 10)
        #expect(mac.loads.count - loads < 40)
        // A new overlay does not have to wait for that.
        mac.hidesPanels = false
        mac.add(3)
        mac.run(1.2)
        #expect(mac.captures.first { $0.target == 1 }?.excluded?.count == 4)
    }

    @Test func anOverlayIsKeptDirectlyAboveItsWindow() {
        mac.add(1)
        mac.run(1)
        let panel = mac.sessions[0].panel as! HiddenPanel
        let entry = WindowEntry(id: mac.sessions[0].windowNumber, pid: getpid(), frame: mac.windows[0].frame,
                                title: nil, layer: 0, alpha: 1)
        mac.windows.insert(entry, at: 0)
        mac.run(0.1)
        let before = panel.ordersAbove
        mac.run(5)
        #expect(panel.ordersAbove == before)    // it is in its place
        mac.windows.swapAt(0, 1)                // the window came forward
        mac.run(0.1)
        #expect(panel.ordersAbove == before + 1)
    }

    // MARK: Captures that fail

    @Test func aFailedCaptureStartsAgain() {
        mac.add(1)
        mac.run(1)
        mac.captures[0].sendFrame()
        mac.captures[0].fail()
        #expect(mac.running == 0)
        mac.run(1)
        #expect(mac.running == 1)
    }

    @Test func aCaptureThatKeepsFailingIsTriedLessAndLessOften() {
        mac.add(1)
        mac.run(600) { mac.captures.last?.isRunning == true ? mac.captures.last!.fail() : () }
        #expect(mac.captures.count > 15)
        #expect(mac.captures.count < 80)   // not 1200, twice a second
    }

    /// The background keeps sending frames while the copy of the window itself fails.
    @Test func aFailingCopyIsNotHurriedByTheBackground() {
        mac.add(1, alwaysOnTop: true)
        mac.front = 99
        mac.run(1)
        #expect(mac.running == 2)
        let background = mac.captures[0]
        mac.run(600) {
            background.sendFrame()
            for copy in mac.captures.dropFirst() where copy.isRunning { copy.fail() }
        }
        #expect(background.isRunning)
        #expect(mac.captures.count < 80)
    }

    @Test func aLockedScreenRecovers() {
        mac.add(1)
        mac.canCapture = false
        mac.run(120)
        #expect(mac.running == 0)
        #expect(mac.loads.count < 25)
        mac.canCapture = true
        mac.run(10.6)
        #expect(mac.running == 1)
    }

    /// The real notifications, up to the overlay that works again.
    @Test(arguments: ["unlock", "wake", "screens", "session"])
    func theNextTryDoesNotHaveToWaitAfter(_ event: String) {
        mac.add(1)
        mac.canCapture = false
        mac.engine.start()
        defer { mac.engine.stop() }
        mac.run(120)
        // Just after a failed try the next one is ten seconds away.
        #expect(mac.runUntilAsked(within: 31))
        mac.canCapture = true
        mac.run(0.6)
        #expect(mac.running == 0)
        switch event {
        case "unlock": mac.unlock()
        case "wake": mac.workspaceNotifications.post(name: NSWorkspace.didWakeNotification, object: nil)
        case "screens": mac.workspaceNotifications.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        default: mac.workspaceNotifications.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        }
        mac.run(0.6)
        #expect(mac.running == 1)
    }

    @Test func aChangeOfTheDisplaysIsNoticed() {
        mac.add(1)
        mac.engine.start()
        defer { mac.engine.stop() }
        mac.run(1)
        #expect(mac.sessions[0].panel.frame.minY == 700)
        mac.arrangement[0].bounds.size.height = 800
        mac.appNotifications.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        #expect(mac.sessions[0].panel.frame.minY == 500)
    }

    @Test func aDisplayThatComesBackIsCapturedAgain() {
        mac.add(1)
        mac.displays = []
        mac.run(20)
        #expect(mac.running == 0)
        mac.displays = [1]
        mac.run(10.6)
        #expect(mac.running == 1)
    }

    @Test func settingTheClockBackDoesNotStopTheRetries() {
        mac.add(1)
        mac.run(1)
        mac.captures[0].fail()
        mac.now.addTimeInterval(-7200)
        mac.run(1)
        #expect(mac.running == 1)
    }

    // MARK: Stopped by the person

    @Test func stoppingTheRecordingStaysStoppedUntilThePauseEnds() {
        let app = AppController(store: MemoryStore())
        app.engine = mac.engine
        mac.add(1)
        mac.add(2)
        mac.run(1)
        let started = mac.captures.count
        mac.captures[0].fail(SCStreamError.Code.userStopped.rawValue)
        #expect(app.isPaused)
        mac.run(60)
        #expect(mac.running == 0)
        #expect(mac.captures.count == started)
        #expect(mac.sessions.allSatisfy { !$0.panel.isVisible })
        app.togglePause()
        mac.run(1)
        #expect(mac.running == 2)
    }

    /// macOS can ask again whether the app may record; the answer may still be yes.
    @Test func aDeclinedPermissionIsNotAStop() {
        let app = AppController(store: MemoryStore())
        app.engine = mac.engine
        mac.add(1)
        mac.run(1)
        mac.captures[0].fail(SCStreamError.Code.userDeclined.rawValue)
        #expect(!app.isPaused)
        mac.run(1)
        #expect(mac.running == 1)
    }

    // MARK: Pausing and always on top

    @Test func aPausedCopyGivesWayToItsWindow() {
        mac.add(1, alwaysOnTop: true)
        mac.front = 99
        mac.run(1)
        let panel = mac.sessions[0].panel
        mac.captures.forEach { $0.sendFrame() }
        #expect(panel.level == .floating && !panel.ignoresMouseEvents)
        mac.engine.setPaused(true, restoreWindows: false)
        mac.front = 1
        mac.run(0.1)
        #expect(panel.level == .normal && panel.ignoresMouseEvents)
        mac.front = 99
        mac.run(0.6)
        mac.captures.last!.sendFrame()
        #expect(panel.level == .floating && !panel.ignoresMouseEvents)
        #expect(mac.running == 2)
    }

    @Test func aPauseStartsNothingNew() {
        mac.engine.setPaused(true, restoreWindows: false)
        mac.add(1)
        mac.run(5)
        #expect(mac.sessions.isEmpty)
    }

    /// Without a picture it would hide the real window and still take its clicks.
    @Test func aCopyWithoutAPictureIsNotShown() {
        mac.add(1, alwaysOnTop: true)
        mac.front = 99
        mac.run(1)
        let panel = mac.sessions[0].panel
        let background = mac.captures.first { $0.excluded != nil }!
        let copy = mac.captures.first { $0.excluded == nil }!
        background.sendFrame()
        mac.run(0.1)
        #expect(panel.alphaValue == 0 && panel.ignoresMouseEvents)
        copy.sendFrame()
        #expect(panel.alphaValue == 1 && !panel.ignoresMouseEvents)
        mac.run(0.1)
        #expect(panel.alphaValue == 1 && !panel.ignoresMouseEvents)
        copy.fail()
        #expect(panel.alphaValue == 0 && panel.ignoresMouseEvents)
    }

    // MARK: Following

    @Test func theOverlayFollowsAndIsDroppedDuringADrag() {
        mac.add(1)
        mac.run(1)
        let panel = mac.sessions[0].panel
        let entry = mac.windows[0]
        func move(to x: CGFloat) {
            mac.windows[0] = WindowEntry(id: entry.id, pid: entry.pid, frame: entry.frame.offsetBy(dx: x - 100, dy: 0),
                                         title: nil, layer: 0, alpha: 1)
        }
        mac.mouseDown = true
        move(to: 160)
        mac.run(0.1)
        #expect(panel.alphaValue == 0)
        move(to: 200)
        mac.mouseDown = false
        mac.run(0.1)
        #expect(panel.alphaValue > 0.4)
        #expect(panel.frame.minX == 200)
    }

    // MARK: Asking the system for the windows

    @Test func theSystemIsAskedOneAtATimeAndAtMostTwiceASecond() {
        mac.holdsAnswers = true
        mac.add(1)
        mac.run(1)
        mac.add(2)
        mac.run(5)
        #expect(mac.loads.count == 1)      // no answer yet, so no second question
        mac.holdsAnswers = false
        mac.heldAnswers.removeFirst()()
        mac.run(1)
        #expect(mac.running == 2)
        for (a, b) in zip(mac.loads, mac.loads.dropFirst()) { #expect(b.timeIntervalSince(a) > 0.49) }
    }

    /// The window opened after the question was asked, so the answer may not know it.
    @Test func aWindowThatOpensWhileWaitingIsAskedForAgain() {
        mac.holdsAnswers = true
        mac.add(1)
        mac.run(0.1)
        mac.add(2)
        mac.run(0.6)
        mac.holdsAnswers = false
        mac.heldAnswers.removeFirst()()
        mac.run(0.6)
        #expect(mac.loads.count == 2)
    }
}
