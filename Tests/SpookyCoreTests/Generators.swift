// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
@testable import SpookyCore

/// Deterministic generator so every failure reproduces from its seed.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Runs `body` for `count` seeds. A failing run reports its seed.
func forAll(count: Int = 300, _ body: (inout SplitMix64, UInt64) -> Void) {
    for seed in 0..<UInt64(count) {
        var rng = SplitMix64(seed: seed &* 7919 &+ 1)
        body(&rng, seed)
    }
}

enum Gen {
    /// Small alphabet on purpose so that rules and windows collide often.
    /// Includes case pairs, empty, non-ASCII, a combining mark and CRLF.
    static let fragments = ["a", "B", "c", "Doc", "doc", "Ab", "AB", "é", "e\u{301}", "İ", "ß", "ǅ",
                            " ", "-", "\r\n", "\r", "\n", "日本", "😀", "x"]

    static func string(_ rng: inout SplitMix64, maxParts: Int = 4) -> String {
        (0..<Int.random(in: 0...maxParts, using: &rng)).map { _ in fragments.randomElement(using: &rng)! }.joined()
    }

    static func modification(_ rng: inout SplitMix64) -> ModificationSettings {
        ModificationSettings(enabled: Bool.random(using: &rng), alwaysOnTop: Bool.random(using: &rng),
                             separateBackgroundValue: Bool.random(using: &rng),
                             foreground: UInt8.random(in: 0...255, using: &rng),
                             background: UInt8.random(in: 0...255, using: &rng))
    }

    static let subroles = ["AXStandardWindow", "AXDialog", "AXFloatingWindow", "axdialog"]

    static func settings(_ rng: inout SplitMix64) -> Settings {
        var s = Settings(global: modification(&rng))
        for _ in 0..<Int.random(in: 0...6, using: &rng) {
            var app = AppRule(appID: "com." + string(&rng, maxParts: 2), displayName: string(&rng, maxParts: 2),
                              settings: modification(&rng))
            for _ in 0..<Int.random(in: 0...4, using: &rng) {
                let kind: WindowMatchKind = Bool.random(using: &rng) ? .titleContains : .windowType
                let pattern = kind == .windowType ? subroles.randomElement(using: &rng)! : string(&rng, maxParts: 2)
                app.windows.append(WindowRule(kind: kind, pattern: pattern, settings: modification(&rng)))
            }
            s.apps.append(app) // duplicates (also differing in case) are allowed on purpose
        }
        s.allowFullTransparency = Bool.random(using: &rng)
        s.skippedVersion = Bool.random(using: &rng) ? string(&rng, maxParts: 2) : nil
        return s
    }

    /// A window that often belongs to an app of `s`, with a title built from its patterns.
    static func window(_ rng: inout SplitMix64, in s: Settings) -> WindowIdentity {
        var appID = "com." + string(&rng, maxParts: 2)
        var title = string(&rng, maxParts: 3)
        if let app = s.apps.randomElement(using: &rng), Int.random(in: 0...3, using: &rng) > 0 {
            appID = Bool.random(using: &rng) ? app.appID : app.appID.uppercased()
            if let rule = app.windows.randomElement(using: &rng), rule.kind == .titleContains {
                title = string(&rng, maxParts: 1) + (Bool.random(using: &rng) ? rule.pattern.uppercased() : rule.pattern) + string(&rng, maxParts: 1)
            }
        }
        let subrole = Bool.random(using: &rng) ? subroles.randomElement(using: &rng)! : nil
        return WindowIdentity(appID: appID, subrole: subrole, title: Bool.random(using: &rng) ? title : nil)
    }
}
