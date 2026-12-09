// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later
//
// Generative and exhaustive property tests. Each test names the invariant it
// checks; docs of the invariants live in data/ report, not in this file.

import Foundation
import Testing
@testable import SpookyCore

// MARK: - CompiledRules must equal RuleMatcher

@Suite struct CompiledRulesEquivalenceTests {
    @Test func effectMatchesRuleMatcherOnGeneratedSettings() {
        forAll(count: 2000) { rng, seed in
            let s = Gen.settings(&rng)
            let compiled = CompiledRules(s)
            for _ in 0..<10 {
                let w = Gen.window(&rng, in: s)
                for focused in [true, false] {
                    #expect(compiled.effect(for: w, isFocused: focused) == RuleMatcher.effect(in: s, for: w, isFocused: focused),
                            "seed \(seed) window \(w)")
                }
                #expect(compiled.needsSubrole(appID: w.appID) == RuleMatcher.needsSubrole(in: s, appID: w.appID), "seed \(seed)")
            }
        }
    }

    /// The ASCII fast path against the exact path, over every short ASCII string pair.
    @Test func titleMatchingAgreesOnAllShortASCIIStrings() {
        let alphabet = ["a", "A", "b", "B", " ", "\r", "\n"]
        func strings(upTo n: Int) -> [String] {
            var out = [""]
            var layer = [""]
            for _ in 0..<n {
                layer = layer.flatMap { p in alphabet.map { p + $0 } }
                out += layer
            }
            return out
        }
        let hay = strings(upTo: 4), needles = strings(upTo: 2).filter { !$0.isEmpty }
        for needle in needles {
            var s = Settings()
            s.apps = [AppRule(appID: "app", settings: ModificationSettings(enabled: true, foreground: 10),
                              windows: [WindowRule(kind: .titleContains, pattern: needle,
                                                   settings: ModificationSettings(enabled: true, foreground: 99))])]
            let compiled = CompiledRules(s)
            for h in hay {
                let w = WindowIdentity(appID: "app", subrole: nil, title: h)
                #expect(compiled.effect(for: w, isFocused: true) == RuleMatcher.effect(in: s, for: w, isFocused: true),
                        "needle \(needle.debugDescription) title \(h.debugDescription)")
            }
        }
    }
}

// MARK: - OpacityMath (exhaustive over the whole domain)

@Suite struct OpacityInvariantTests {
    @Test func sliderRoundTripAndMonotonicity() {
        var previous = -1
        for a in 0...255 {
            let p = OpacityMath.sliderPosition(forAlpha: UInt8(a))
            #expect((0...100).contains(p))
            #expect(p >= previous)
            previous = p
        }
        for p in 0...100 {
            #expect(OpacityMath.sliderPosition(forAlpha: OpacityMath.alpha(forSliderPosition: p)) == p)
        }
        #expect(OpacityMath.alpha(forSliderPosition: -5) == 0)
        #expect(OpacityMath.alpha(forSliderPosition: 1000) == 255)
        #expect(OpacityMath.sliderPosition(forAlpha: 255) == 100 && OpacityMath.alpha(forSliderPosition: 100) == 255)
    }

    @Test func overlayOpacityIsAUnitIntervalComplement() {
        for a in 0...255 {
            let o = OpacityMath.overlayOpacity(forAlpha: UInt8(a))
            #expect(o >= 0 && o <= 1)
            #expect(abs(o + Double(a) / 255.0 - 1) < 1e-12)
        }
    }

    @Test func hotkeyStepsStayInRangeAndMoveTheRightWay() {
        for a in 0...255 {
            let alpha = UInt8(a)
            for full in [false, true] {
                let up = OpacityMath.increasedTransparency(alpha, allowFullTransparency: full)
                let floor: UInt8 = full ? 0 : 16
                #expect(up >= floor)
                if alpha >= floor { #expect(up <= alpha, "increase never raises alpha at or above the floor") }
                else { #expect(up == floor, "below the floor the value is clamped up to it") }
                #expect(Int(alpha) - Int(up) <= 16)
                // Repeating reaches the floor and stays there.
                var x = alpha
                for _ in 0..<20 { x = OpacityMath.increasedTransparency(x, allowFullTransparency: full) }
                #expect(x == floor)
            }
            let down = OpacityMath.reducedTransparency(alpha)
            #expect(down >= alpha)
            #expect(Int(down) - Int(alpha) <= 16)
            var x = alpha
            for _ in 0..<20 { x = OpacityMath.reducedTransparency(x) }
            #expect(x == 255)
        }
    }

    @Test func effectiveAlphaRules() {
        forAll(count: 500) { rng, seed in
            let m = Gen.modification(&rng)
            for focused in [true, false] {
                let a = OpacityMath.effectiveAlpha(m, isFocused: focused)
                if !m.enabled { #expect(a == 255) }
                else if focused { #expect(a == m.foreground) }
                else { #expect(a == (m.separateBackgroundValue ? m.background : m.foreground), "seed \(seed)") }
            }
            #expect(OpacityMath.effectiveAlpha(nil, isFocused: true) == 255)
        }
    }
}

// MARK: - Rule resolution

@Suite struct RuleResolutionInvariantTests {
    @Test func referencesAreAlwaysValidAndSpecificOverGeneral() {
        forAll(count: 1500) { rng, seed in
            let s = Gen.settings(&rng)
            for _ in 0..<8 {
                let w = Gen.window(&rng, in: s)
                let hasApp = s.appIndex(for: w.appID) != nil
                let ref = RuleMatcher.reference(in: s, for: w)
                let noGlobal = RuleMatcher.reference(in: s, for: w, includeGlobal: false)
                if hasApp {
                    #expect(ref != .global && ref == noGlobal, "an app rule always shadows the global rule (seed \(seed))")
                } else {
                    #expect(ref == .global && noGlobal == nil)
                }
                switch ref {
                case nil, .global?: break
                case .app(let a)?: #expect(s.apps.indices.contains(a))
                case .window(let a, let wi)?: #expect(s.apps.indices.contains(a) && s.apps[a].windows.indices.contains(wi))
                }
            }
        }
    }

    @Test func windowRuleSelectionIsFirstMatchTitlesBeforeTypes() {
        forAll(count: 1000) { rng, seed in
            let s = Gen.settings(&rng)
            let w = Gen.window(&rng, in: s)
            guard let ai = s.appIndex(for: w.appID) else { return }
            let rules = s.apps[ai].windows
            let titleHits = rules.indices.filter { i in
                guard rules[i].kind == .titleContains, let t = w.title?.lowercased(), !t.isEmpty, !rules[i].pattern.isEmpty else { return false }
                return t.contains(rules[i].pattern.lowercased())
            }
            let typeHits = rules.indices.filter { rules[$0].kind == .windowType && rules[$0].pattern == w.subrole }
            let expected: RuleReference = (titleHits.first ?? typeHits.first).map { .window(app: ai, window: $0) } ?? .app(ai)
            #expect(RuleMatcher.reference(in: s, for: w) == expected, "seed \(seed)")
        }
    }

    @Test func effectNeverPinsFromGlobalAndNeutralMeansNothingToDo() {
        forAll(count: 1500) { rng, seed in
            let s = Gen.settings(&rng)
            let w = Gen.window(&rng, in: s)
            let e = RuleMatcher.effect(in: s, for: w, isFocused: Bool.random(using: &rng))
            if RuleMatcher.reference(in: s, for: w) == .global { #expect(!e.alwaysOnTop, "seed \(seed)") }
            #expect(e.isNeutral == (e.alpha == 255 && !e.alwaysOnTop))
        }
    }
}

// MARK: - Settings editing helpers

@Suite struct SettingsEditingInvariantTests {
    @Test func addAppIsIdempotentAndCaseInsensitive() {
        forAll { rng, seed in
            var s = Gen.settings(&rng)
            let id = "com." + Gen.string(&rng)
            let i = s.addApp(appID: id)
            let count = s.apps.count
            #expect(s.addApp(appID: id.lowercased()) == s.appIndex(for: id))
            #expect(s.addApp(appID: id) == i && s.apps.count == count, "seed \(seed)")
        }
    }

    @Test func addWindowIsIdempotentPerMatcherAndRejectsBadIndex() {
        forAll { rng, seed in
            var s = Gen.settings(&rng)
            guard !s.apps.isEmpty else { return }
            let a = Int.random(in: 0..<s.apps.count, using: &rng)
            let kind: WindowMatchKind = Bool.random(using: &rng) ? .titleContains : .windowType
            let pattern = Gen.string(&rng)
            let i = s.addWindow(appIndex: a, kind: kind, pattern: pattern)
            let count = s.apps[a].windows.count
            let again = s.addWindow(appIndex: a, kind: kind, pattern: kind == .titleContains ? pattern.lowercased() : pattern)
            #expect(again != nil && s.apps[a].windows.count == count, "seed \(seed)")
            if kind == .windowType { #expect(again == i) }
            #expect(s.addWindow(appIndex: -1, kind: kind, pattern: "x") == nil)
            #expect(s.addWindow(appIndex: s.apps.count, kind: kind, pattern: "x") == nil)
        }
    }

    @Test func removeOutOfRangeIsANoOp() {
        forAll { rng, _ in
            var s = Gen.settings(&rng)
            let before = s
            s.removeApp(at: -1); s.removeApp(at: s.apps.count)
            s.removeWindow(appIndex: -1, windowIndex: 0); s.removeWindow(appIndex: s.apps.count, windowIndex: 0)
            if !s.apps.isEmpty { s.removeWindow(appIndex: 0, windowIndex: s.apps[0].windows.count) }
            #expect(s == before)
        }
    }

    @Test func subscriptSetThenGetAndGlobalNeverPins() {
        forAll { rng, seed in
            var s = Gen.settings(&rng)
            var m = Gen.modification(&rng)
            s[.global] = m
            #expect(!s.global.alwaysOnTop, "global is never pinned (seed \(seed))")
            m.alwaysOnTop = false
            #expect(s[.global] == m)
            if !s.apps.isEmpty {
                let a = Int.random(in: 0..<s.apps.count, using: &rng)
                let n = Gen.modification(&rng)
                s[.app(a)] = n
                #expect(s[.app(a)] == n)
            }
        }
    }
}

// MARK: - Hotkeys

@Suite struct HotkeyInvariantTests {
    @Test func randomHotkeySequencesKeepSettingsWellFormed() {
        forAll(count: 600) { rng, seed in
            var s = Gen.settings(&rng)
            for _ in 0..<12 {
                let w = Gen.window(&rng, in: s)
                let action = HotkeyAction.allCases.randomElement(using: &rng)!
                let globalBefore = s.global
                let appsBefore = s.apps.count
                let ref = HotkeyLogic.apply(action, to: &s, window: w, appDisplayName: "N")
                #expect(ref != .global && s.global == globalBefore, "hotkeys never touch the global rule (seed \(seed))")
                #expect(s.apps.count - appsBefore == 0 || s.apps.count - appsBefore == 1)
                switch ref {
                case .global: break
                case .app(let a): #expect(s.apps.indices.contains(a))
                case .window(let a, let wi): #expect(s.apps[a].windows.indices.contains(wi))
                }
                // The rule that changed is the one now found for that window.
                #expect(RuleMatcher.reference(in: s, for: w, includeGlobal: false) == ref)
            }
        }
    }

    @Test func togglesAreInvolutions() {
        for action in [HotkeyAction.toggleAlwaysOnTop, .toggleTransparency, .toggleSeparateBackground] {
            forAll(count: 200) { rng, seed in
                var s = Gen.settings(&rng)
                let w = Gen.window(&rng, in: s)
                HotkeyLogic.apply(action, to: &s, window: w)
                let once = s
                HotkeyLogic.apply(action, to: &s, window: w)
                HotkeyLogic.apply(action, to: &s, window: w)
                #expect(s == once, "\(action) twice more is the identity (seed \(seed))")
            }
        }
    }

    /// Every (alpha, flags) state of one app rule, for every action.
    @Test func exhaustiveSingleRuleTransitions() {
        let w = WindowIdentity(appID: "app")
        for full in [false, true] {
            for fg in 0...255 {
                for bits in 0..<8 {
                    var s = Settings()
                    s.allowFullTransparency = full
                    s.apps = [AppRule(appID: "app", settings: ModificationSettings(
                        enabled: bits & 1 != 0, alwaysOnTop: bits & 2 != 0, separateBackgroundValue: bits & 4 != 0,
                        foreground: UInt8(fg), background: UInt8(255 - fg)))]
                    let before = s.apps[0].settings
                    for action in HotkeyAction.allCases {
                        var t = s
                        HotkeyLogic.apply(action, to: &t, window: w)
                        let after = t.apps[0].settings
                        #expect(t.apps.count == 1)
                        switch action {
                        case .increaseForegroundTransparency, .reduceForegroundTransparency:
                            #expect(after.enabled && after.background == before.background)
                        case .increaseBackgroundTransparency, .reduceBackgroundTransparency:
                            #expect(after.enabled && after.separateBackgroundValue && after.foreground == before.foreground)
                        case .toggleTransparency:
                            #expect(after.enabled != before.enabled && after.foreground == before.foreground)
                        case .toggleSeparateBackground:
                            #expect(after.separateBackgroundValue != before.separateBackgroundValue)
                        case .toggleAlwaysOnTop:
                            #expect(after.alwaysOnTop != before.alwaysOnTop && after.enabled == before.enabled)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Persistence

@Suite struct PersistenceInvariantTests {
    @Test func saveThenLoadIsIdentityForAnyGeneratedSettings() throws {
        try forAllThrowing(count: 500) { rng, seed in
            var s = Gen.settings(&rng)
            s.disableUpdateCheck = Bool.random(using: &rng); s.skipWelcome = Bool.random(using: &rng)
            s.enableHotkeys = Bool.random(using: &rng); s.restoreOnPause = Bool.random(using: &rng)
            s.disableHotkeyAutosave = Bool.random(using: &rng)
            let kv = MemoryKeyValueStore()
            try SettingsStore(store: kv).save(s)
            let (loaded, result) = SettingsStore(store: kv).load()
            #expect(result == .loaded && loaded == s, "seed \(seed)")
            // Encoding is deterministic.
            let kv2 = MemoryKeyValueStore()
            try SettingsStore(store: kv2).save(s)
            #expect(kv.data(forKey: SettingsStore.settingsKey) == kv2.data(forKey: SettingsStore.settingsKey))
        }
    }

    @Test func anyUndecodableBlobIsKeptAndDefaultsAreUsed() {
        forAll(count: 300) { rng, seed in
            let junk = Data((0..<Int.random(in: 0...40, using: &rng)).map { _ in UInt8.random(in: 0...255, using: &rng) })
            let kv = MemoryKeyValueStore()
            kv.set(junk, forKey: SettingsStore.settingsKey)
            let (s, result) = SettingsStore(store: kv).load()
            if result == .corrupt {
                #expect(s == Settings() && kv.data(forKey: SettingsStore.corruptBackupKey) == junk, "seed \(seed)")
            } else {
                #expect(result == .loaded)
            }
        }
    }
}

func forAllThrowing(count: Int = 300, _ body: (inout SplitMix64, UInt64) throws -> Void) throws {
    for seed in 0..<UInt64(count) {
        var rng = SplitMix64(seed: seed &* 7919 &+ 1)
        try body(&rng, seed)
    }
}

// MARK: - Update check

@Suite struct UpdateCheckInvariantTests {
    @Test func requestURLCarriesEveryValueExactly() throws {
        try forAllThrowing(count: 400) { rng, seed in
            let junk = ["&", "=", "+", " ", "%", "#", "?", "é", "a", "1", ".", "/", ";", "日"]
            func value() -> String { (0..<Int.random(in: 1...5, using: &rng)).map { _ in junk.randomElement(using: &rng)! }.joined() }
            let v = value(), l = value(), a = value()
            let url = try #require(UpdateCheck.requestURL(base: URL(string: "https://example.com/status"), version: v, language: l, arch: a))
            // Decode the way a server decodes a query string: '+' is a space only
            // if the client wrote it as one, so a literal '+' must be percent-encoded.
            let query = try #require(url.query(percentEncoded: true))
            var decoded: [String: String] = [:]
            for pair in query.split(separator: "&", omittingEmptySubsequences: false) {
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                #expect(kv.count == 2, "seed \(seed): \(query)")
                guard kv.count == 2 else { continue }
                decoded[String(kv[0])] = String(kv[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding
            }
            #expect(decoded["version"] == v && decoded["language"] == l && decoded["arch"] == a && decoded["packaging"] == "dmg",
                    "seed \(seed): \(query)")
        }
    }

    @Test func downloadURLIsOnlyEverAWebURLWithAHost() {
        let samples = ["https://example.com/d.dmg", "http://example.com", "HTTPS://EXAMPLE.COM", "https:", "http:", "https://", "https:///x",
                       "https:foo", "http:/x", "file:///etc/passwd", "javascript:alert(1)", "ftp://x/y", "", " https://example.com", "//example.com",
                       "data:text/html,hi", "https://exa mple.com"]
        for text in samples {
            let r = UpdateResponse(version: "1", downloadURL: text, message: nil, updateAvailable: true)
            if let url = UpdateCheck.safeDownloadURL(r) {
                #expect(["http", "https"].contains(url.scheme?.lowercased() ?? ""), "\(text.debugDescription)")
                #expect(!(url.host(percentEncoded: false) ?? "").isEmpty, "a download link without a host is not openable: \(text.debugDescription)")
            }
        }
    }

    @Test func shouldNotifyOnlyWhenAvailableAndNotSkipped() {
        for available in [true, false] {
            for skipped in [nil, "1", "2"] as [String?] {
                let r = UpdateResponse(version: "1", downloadURL: nil, message: nil, updateAvailable: available)
                #expect(UpdateCheck.shouldNotify(r, skippedVersion: skipped) == (available && skipped != "1"))
            }
        }
    }
}

// MARK: - Regression examples for bugs found by the properties above

@Suite struct FoundBugRegressionTests {
    /// Found by requestURLCarriesEveryValueExactly: URLComponents left "+" literal,
    /// which a server decodes as a space ("1.0+beta" arrived as "1.0 beta").
    @Test func plusAndReservedCharactersSurviveInTheUpdateQuery() throws {
        let url = try #require(UpdateCheck.requestURL(base: URL(string: "https://example.com/s"),
                                                      version: "1.0+beta&x=1", language: "en-US", arch: "arm64"))
        #expect(url.absoluteString == "https://example.com/s?version=1.0%2Bbeta%26x%3D1&language=en-US&arch=arm64&packaging=dmg")
    }

    /// Found by downloadURLIsOnlyEverAWebURLWithAHost: "https:" and "http:foo" parse
    /// with scheme https/http but no host, and were accepted as download links.
    @Test func downloadLinksWithoutAHostAreRejected() {
        for text in ["https:", "http:foo", "https://", "https:///x"] {
            let r = UpdateResponse(version: "1", downloadURL: text, message: nil, updateAvailable: true)
            #expect(UpdateCheck.safeDownloadURL(r) == nil, "\(text)")
        }
    }

    /// Found by the differential test while optimising: Swift treats CR LF as one
    /// Character, so a rule "\r" does not match a title "\r\n". The fast path must agree.
    @Test func crlfIsOneCharacterForTitleRules() {
        var s = Settings()
        s.apps = [AppRule(appID: "app", settings: ModificationSettings(enabled: true, foreground: 10),
                          windows: [WindowRule(kind: .titleContains, pattern: "\r",
                                               settings: ModificationSettings(enabled: true, foreground: 99))])]
        let w = WindowIdentity(appID: "app", subrole: nil, title: "a\r\nb")
        #expect(CompiledRules(s).effect(for: w, isFocused: true) == RuleMatcher.effect(in: s, for: w, isFocused: true))
        #expect(CompiledRules(s).effect(for: w, isFocused: true).alpha == 10)
    }
}
