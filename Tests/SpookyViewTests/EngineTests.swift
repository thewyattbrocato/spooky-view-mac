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
        #expect(mac.captures.count < 40)   // not 1200, twice a second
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
        #expect(mac.captures.count < 40)
    }

    @Test func aLockedScreenRecovers() {
        mac.add(1)
        mac.canCapture = false
        mac.run(120)
        #expect(mac.running == 0)
        #expect(mac.loads.count < 15)
        mac.canCapture = true
        mac.run(31)
        #expect(mac.running == 1)
    }

    @Test func wakingUpDoesNotWaitForTheNextTry() {
        mac.add(1)
        mac.canCapture = false
        mac.run(120)
        mac.canCapture = true
        mac.engine.retryCaptureNow()
        mac.run(0.6)
        #expect(mac.running == 1)
    }

    @Test func aDisplayThatComesBackIsCapturedAgain() {
        mac.add(1)
        mac.displays = []
        mac.run(20)
        #expect(mac.running == 0)
        mac.displays = [1]
        mac.run(31)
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
        mac.add(1)
        mac.add(2)
        mac.engine.onStoppedByUser = { [mac] in mac.engine.setPaused(true, restoreWindows: true) }
        mac.run(1)
        let started = mac.captures.count
        mac.captures[0].fail(SCStreamError.Code.userStopped.rawValue)
        mac.run(60)
        #expect(mac.running == 0)
        #expect(mac.captures.count == started)
        #expect(mac.sessions.allSatisfy { !$0.panel.isVisible })
        mac.engine.setPaused(false, restoreWindows: true)
        mac.run(1)
        #expect(mac.running == 2)
    }

    // MARK: Pausing and always on top

    @Test func aPausedCopyGivesWayToItsWindow() {
        mac.add(1, alwaysOnTop: true)
        mac.front = 99
        mac.run(1)
        let panel = mac.sessions[0].panel
        #expect(panel.level == .floating && !panel.ignoresMouseEvents)
        mac.engine.setPaused(true, restoreWindows: false)
        mac.front = 1
        mac.run(0.1)
        #expect(panel.level == .normal && panel.ignoresMouseEvents)
        mac.front = 99
        mac.run(0.6)
        #expect(panel.level == .floating && !panel.ignoresMouseEvents)
        #expect(mac.running == 2)
    }

    @Test func aPauseStartsNothingNew() {
        mac.engine.setPaused(true, restoreWindows: false)
        mac.add(1)
        mac.run(5)
        #expect(mac.sessions.isEmpty)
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
