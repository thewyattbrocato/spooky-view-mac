// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import SpookyCore

@Suite struct OverlayPlannerTests {
    private let half = WindowEffect(alpha: 128, alwaysOnTop: false)
    private let onTop = WindowEffect(alpha: 128, alwaysOnTop: true)
    private let neutral = WindowEffect(alpha: 255, alwaysOnTop: false)

    private func action(paused: Bool = false, focused: Bool = false, current: WindowEffect? = nil,
                        wanted: WindowEffect?) -> OverlayAction {
        OverlayPlanner.action(isPaused: paused, isFocused: focused, current: current, wanted: wanted)
    }

    @Test func followsTheRule() {
        #expect(action(wanted: half) == .show(half, pinned: false))
        #expect(action(wanted: onTop) == .show(onTop, pinned: true))
        #expect(action(focused: true, wanted: onTop) == .show(onTop, pinned: false))
    }

    @Test func nothingToShow() {
        #expect(action(wanted: neutral) == .leave)
        #expect(action(current: half, wanted: neutral) == .remove)
        #expect(action(current: half, wanted: nil) == .leave)
    }

    @Test func pauseFreezesTheEffect() {
        #expect(action(paused: true, wanted: half) == .leave)
        #expect(action(paused: true, current: half, wanted: neutral) == .show(half, pinned: false))
        #expect(action(paused: true, current: onTop, wanted: half) == .show(onTop, pinned: true))
    }

    /// Otherwise the copy stays above the active window and takes all its clicks.
    @Test func pausedCopyStillGivesWayToItsActiveWindow() {
        #expect(action(paused: true, focused: true, current: onTop, wanted: onTop) == .show(onTop, pinned: false))
    }

    @Test func rulesAreNotEvaluatedWhilePaused() {
        var asked = false
        _ = OverlayPlanner.action(isPaused: true, isFocused: false, current: half, wanted: { asked = true; return half }())
        #expect(!asked)
    }
}

@Suite struct RetryBackoffTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test func waitsLongerAfterEachFailureUpToTheLimit() {
        var retry = RetryBackoff(first: 0.5, limit: 30)
        #expect(retry.isDue(at: start))
        for delay in [0.5, 1, 2, 4, 8, 16, 30, 30] {
            retry.failed(at: start)
            #expect(!retry.isDue(at: start.addingTimeInterval(delay - 0.01)))
            #expect(retry.isDue(at: start.addingTimeInterval(delay)))
        }
    }

    @Test func manyFailuresStayAtTheLimit() {
        var retry = RetryBackoff(first: 0.5, limit: 30)
        for _ in 0..<5_000 { retry.failed(at: start) }
        #expect(retry.isDue(at: start.addingTimeInterval(30)))
    }

    @Test func resetStartsOver() {
        var retry = RetryBackoff(first: 0.5, limit: 30)
        for _ in 0..<5 { retry.failed(at: start) }
        retry.reset()
        #expect(retry.isDue(at: start))
        retry.failed(at: start)
        #expect(retry.isDue(at: start.addingTimeInterval(0.5)))
    }
}

@Suite struct CaptureStopReasonTests {
    @Test func onlyTheStreamsOwnUserCodesCountAsTheUser() {
        #expect(CaptureStopReason(NSError(domain: CaptureStopReason.streamErrorDomain, code: -3817)) == .user)
        #expect(CaptureStopReason(NSError(domain: CaptureStopReason.streamErrorDomain, code: -3801)) == .failure)
        #expect(CaptureStopReason(NSError(domain: CaptureStopReason.streamErrorDomain, code: -3815)) == .failure)
        #expect(CaptureStopReason(NSError(domain: "other", code: -3817)) == .failure)
        #expect(CaptureStopReason(nil) == .failure)
    }
}

@Suite struct SubroleCacheTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test func knownWindowsAreNotAskedAgain() {
        var cache = SubroleCache()
        var fetches = 0
        for tick in 0..<10 {
            let found = cache.subrole(of: 1, pid: 9, now: start.addingTimeInterval(Double(tick) / 10)) {
                fetches += 1
                return [1: "AXStandardWindow", 2: "AXDialog"]
            }
            #expect(found == "AXStandardWindow")
        }
        #expect(cache.subrole(of: 2, pid: 9, now: start) { fetches += 1; return [:] } == "AXDialog")
        #expect(fetches == 1)
    }

    /// A hung app blocks the caller, so it must not be asked ten times a second.
    @Test func unansweredQuestionsAreAskedLessAndLessOften() {
        var cache = SubroleCache()
        var fetches = 0
        for tick in 0..<600 {
            _ = cache.subrole(of: 1, pid: 9, now: start.addingTimeInterval(Double(tick) / 10)) { fetches += 1; return nil }
        }
        #expect(fetches > 5)   // it does keep trying
        #expect(fetches < 40)  // but not 600 times in a minute
    }

    /// An app that answers may list a new window seconds after it opened.
    @Test func aWindowThatIsListedLateIsSeenSoon() {
        var cache = SubroleCache()
        var fetches = 0
        var seen: Double?
        for tick in 0..<100 where seen == nil {
            let time = Double(tick) / 10
            if cache.subrole(of: 1, pid: 9, now: start.addingTimeInterval(time), fetch: {
                fetches += 1
                return time < 6.3 ? [:] : [1: "AXDialog"]
            }) != nil { seen = time }
        }
        #expect(try! #require(seen) < 6.9)
        #expect(fetches < 20)
    }

    @Test(arguments: [true, false]) func anAppIsAskedOncePerTick(answers: Bool) {
        var cache = SubroleCache()
        var fetches = 0
        for window in UInt32(1)...6 {
            _ = cache.subrole(of: window, pid: 9, now: start) { fetches += 1; return answers ? [:] : nil }
        }
        #expect(fetches == 1)
    }

    @Test func anAppThatHungIsAskedNormallyAgain() {
        var cache = SubroleCache()
        func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
        for tick in 0..<200 { _ = cache.subrole(of: 1, pid: 9, now: at(Double(tick) / 10)) { nil } }
        #expect(cache.subrole(of: 1, pid: 9, now: at(21.9)) { [1: "AXDialog"] } == "AXDialog")
        // When it hangs again, that starts with short waits again.
        #expect(cache.subrole(of: 2, pid: 9, now: at(22)) { nil } == nil)
        #expect(cache.subrole(of: 2, pid: 9, now: at(22.3)) { [2: "AXDialog"] } == "AXDialog")
    }

    /// The waits are for the app that hung; an app that opens a window is working again.
    @Test func aNewWindowIsAskedForAtOnceAfterAHang() {
        var cache = SubroleCache()
        func at(_ tick: Int) -> Date { start.addingTimeInterval(Double(tick) / 10) }
        var lastAsked = 0
        for tick in 0..<170 { _ = cache.subrole(of: 1, pid: 9, now: at(tick)) { lastAsked = tick; return nil } }
        for tick in 170..<200 where lastAsked < 170 {
            _ = cache.subrole(of: 1, pid: 9, now: at(tick)) { lastAsked = tick; return nil }
        }
        // Right after a question without an answer, so the next one is two seconds away.
        #expect(cache.subrole(of: 1, pid: 9, now: at(lastAsked + 1)) { [1: "AXDialog"] } == nil)
        #expect(cache.subrole(of: 2, pid: 9, now: at(lastAsked + 1)) { [2: "AXDialog"] } == "AXDialog")
    }

    /// Several windows of an app that hangs from the start.
    @Test func manyWindowsDoNotMeanMoreQuestions() {
        var cache = SubroleCache()
        var fetches = 0
        for tick in 0..<600 {
            for window in UInt32(1)...6 {
                _ = cache.subrole(of: window, pid: 9, now: start.addingTimeInterval(Double(tick) / 10)) { fetches += 1; return nil }
            }
        }
        #expect(fetches < 40)
    }

    @Test func lateAnswerIsPickedUp() {
        var cache = SubroleCache()
        #expect(cache.subrole(of: 1, pid: 9, now: start) { [:] } == nil)
        #expect(cache.subrole(of: 1, pid: 9, now: start.addingTimeInterval(0.3)) { [1: "AXDialog"] } == "AXDialog")
    }

    @Test func closedWindowsAreForgotten() {
        var cache = SubroleCache()
        _ = cache.subrole(of: 1, pid: 9, now: start) { [1: "AXDialog"] }
        cache.prune(windows: [], pids: [])
        #expect(cache.subrole(of: 1, pid: 9, now: start) { [1: "AXStandardWindow"] } == "AXStandardWindow")
    }
}

@Suite struct CanChangeWindowsTests {
    private func can(_ change: (inout Settings) -> Void) -> Bool {
        var settings = Settings()
        change(&settings)
        return CompiledRules(settings).canChangeWindows
    }
    private func rule(enabled: Bool = true, foreground: UInt8 = 255, onTop: Bool = false) -> ModificationSettings {
        var rule = ModificationSettings(enabled: enabled, foreground: foreground)
        rule.alwaysOnTop = onTop
        return rule
    }

    @Test func rulesWithoutAnEffect() {
        #expect(!can { _ in })
        #expect(!can { $0.addApp(appID: "a"); $0.apps[0].settings = self.rule(enabled: false, foreground: 100) })
        #expect(!can { $0.addApp(appID: "a"); $0.apps[0].settings = self.rule(foreground: 255) })
    }

    @Test func rulesWithAnEffect() {
        #expect(can { $0.global = self.rule(foreground: 200) })
        #expect(can { $0.addApp(appID: "a"); $0.apps[0].settings = self.rule(foreground: 200) })
        #expect(can { $0.addApp(appID: "a"); $0.apps[0].settings = self.rule(enabled: false, onTop: true) })
        #expect(can {
            $0.addApp(appID: "a")
            $0.apps[0].settings = self.rule(enabled: false)
            $0.addWindow(appIndex: 0, kind: .titleContains, pattern: "x")
            $0.apps[0].windows[0].settings = self.rule(foreground: 200)
        })
    }

    /// The shortcut may never hide a window that a rule does change.
    @Test func neverContradictsTheRules() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<2_000 {
            var settings = Settings()
            func random() -> ModificationSettings {
                var r = ModificationSettings(enabled: Bool.random(using: &generator),
                                             foreground: [255, 254, 120].randomElement(using: &generator)!)
                r.background = [255, 254, 90].randomElement(using: &generator)!
                r.separateBackgroundValue = Bool.random(using: &generator)
                r.alwaysOnTop = Int.random(in: 0..<4, using: &generator) == 0
                return r
            }
            settings.global = random()
            settings.addApp(appID: "a")
            settings.apps[0].settings = random()
            settings.addWindow(appIndex: 0, kind: .titleContains, pattern: "x")
            settings.apps[0].windows[0].settings = random()
            let rules = CompiledRules(settings)
            let changesOne = ["a", "b"].contains { app in
                ["x", "y"].contains { title in
                    [true, false].contains {
                        !rules.effect(for: WindowIdentity(appID: app, subrole: nil, title: title), isFocused: $0).isNeutral
                    }
                }
            }
            if changesOne { #expect(rules.canChangeWindows, "\(settings)") }
        }
    }
}
