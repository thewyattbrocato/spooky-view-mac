// Spooky View for Mac - reproducible benchmark of the per-tick hot paths.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Run:  swift run -c release SpookyBench            (prints a table)
//       swift run -c release SpookyBench --json     (machine-readable)
//
// The tracking loop runs 10 times a second. Each tick resolves the effect of
// every on-screen window (RuleMatcher.effect) and asks the window server for
// the window list. This measures both so the share of each is visible.
// Inputs are generated from a fixed seed, so runs are comparable.

import CoreGraphics
import Foundation
import SpookyCore

struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

func makeSettings(apps: Int, windowRulesPerApp: Int) -> Settings {
    var s = Settings(global: ModificationSettings(enabled: true, foreground: 200))
    for a in 0..<apps {
        let i = s.addApp(appID: "com.Example.App\(a)", displayName: "App \(a)")
        s.apps[i].settings = ModificationSettings(enabled: a % 3 != 0, foreground: UInt8(truncatingIfNeeded: 40 + a))
        for w in 0..<windowRulesPerApp {
            s.addWindow(appIndex: i, kind: w % 2 == 0 ? .titleContains : .windowType,
                        pattern: w % 2 == 0 ? "Document Title \(w)" : "AXSubrole\(w)")
        }
    }
    return s
}

func makeWindows(count: Int, apps: Int, seed: UInt64) -> [WindowIdentity] {
    var rng = SplitMix64(state: seed)
    return (0..<count).map { n in
        let a = Int(rng.next() % UInt64(apps + apps / 4)) // some windows belong to apps with no rule
        return WindowIdentity(appID: "com.example.app\(a)", // different case on purpose
                              subrole: n % 5 == 0 ? "AXStandardWindow" : "AXSubrole1",
                              title: "My Document Title \(n % 7) - \(n)")
    }
}

/// The per-window logic the app ran before CompiledRules (commit 7f77c6e):
/// two RuleMatcher lookups per window.
func legacyEffect(_ s: Settings, _ w: WindowIdentity, isFocused: Bool) -> WindowEffect {
    let rule = RuleMatcher.reference(in: s, for: w).map { s[$0] }
    let alpha = OpacityMath.effectiveAlpha(rule, isFocused: isFocused)
    let pinned = RuleMatcher.reference(in: s, for: w, includeGlobal: false).map { s[$0].alwaysOnTop } ?? false
    return WindowEffect(alpha: alpha, alwaysOnTop: pinned)
}

func median(_ xs: [Double]) -> Double { xs.sorted()[xs.count / 2] }

func measure(_ runs: Int = 21, _ body: () -> Void) -> Double {
    body() // warm up
    var times: [Double] = []
    for _ in 0..<runs {
        let t0 = ContinuousClock.now
        body()
        let d = ContinuousClock.now - t0
        times.append(Double(d.components.seconds) * 1e9 + Double(d.components.attoseconds) / 1e9)
    }
    return median(times)
}

var results: [(name: String, nsPerOp: Double, unit: String)] = []
nonisolated(unsafe) var sink = 0

for (apps, rules, windows) in [(10, 2, 40), (50, 3, 100), (500, 4, 200)] {
    let settings = makeSettings(apps: apps, windowRulesPerApp: rules)
    let wins = makeWindows(count: windows, apps: apps, seed: 42)
    let t = measure {
        var acc = 0
        for (i, w) in wins.enumerated() {
            let e = legacyEffect(settings, w, isFocused: i == 0)
            acc &+= Int(e.alpha) &+ (e.alwaysOnTop ? 1 : 0)
        }
        sink &+= acc
    }
    results.append(("tick, before (RuleMatcher, per-lookup lowercasing + linear scan):\(windows) windows, \(apps) app rules x \(rules) window rules", t, "us"))
    let compiled = CompiledRules(settings)
    let tc = measure {
        var acc = 0
        for (i, w) in wins.enumerated() {
            let e = compiled.effect(for: w, isFocused: i == 0)
            acc &+= Int(e.alpha) &+ (e.alwaysOnTop ? 1 : 0)
        }
        sink &+= acc
    }
    results.append(("tick, after  (CompiledRules):\(windows) windows, \(apps) app rules x \(rules) window rules", tc, "us"))
    let tb = measure { sink &+= CompiledRules(settings).needsSubrole(appID: "x") ? 1 : 0 }
    results.append(("  one-off CompiledRules build (only when settings change)", tb, "us"))
}

do {
    let settings = makeSettings(apps: 50, windowRulesPerApp: 3)
    let store = SettingsStore(store: MemoryKeyValueStore())
    try store.save(settings)
    let t = measure { _ = try? store.save(settings) }
    results.append(("settings save (50 apps)", t, "us"))
    let t2 = measure { sink &+= store.load().0.apps.count }
    results.append(("settings load (50 apps)", t2, "us"))
}

do {
    let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    let t = measure(11) {
        let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] ?? []
        sink &+= list.count
    }
    let n = (CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] ?? []).count
    results.append(("system floor: CGWindowListCopyWindowInfo (\(n) windows on this machine)", t, "us"))
}

if CommandLine.arguments.contains("--json") {
    let rows = results.map { "{\"name\":\"\($0.name)\",\"ns\":\(Int($0.nsPerOp)),\"unit\":\"\($0.unit)\"}" }
    print("[" + rows.joined(separator: ",") + "]")
} else {
    for r in results {
        let us = r.nsPerOp / 1000
        print(String(format: "%10.1f us  %@", us, r.name))
    }
}
if sink == .min { print(sink) }
