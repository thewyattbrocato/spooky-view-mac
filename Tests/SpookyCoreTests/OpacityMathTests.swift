// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import SpookyCore

@Suite struct OpacityMathTests {
    @Test func sliderAndAlphaConvertLikeUpstream() {
        #expect(OpacityMath.alpha(forSliderPosition: 100) == 255)
        #expect(OpacityMath.alpha(forSliderPosition: 10) == 26)
        #expect(OpacityMath.alpha(forSliderPosition: 50) == 128) // 127.5 rounds up
        #expect(OpacityMath.alpha(forSliderPosition: 0) == 0)
        #expect(OpacityMath.alpha(forSliderPosition: 250) == 255)
        #expect(OpacityMath.alpha(forSliderPosition: -4) == 0)
        #expect(OpacityMath.sliderPosition(forAlpha: 255) == 100)
        #expect(OpacityMath.sliderPosition(forAlpha: 128) == 50)
        #expect(OpacityMath.sliderPosition(forAlpha: 0) == 0)
    }

    @Test func roundTripIsStableForEverySliderPosition() {
        for p in 0...100 {
            #expect(OpacityMath.sliderPosition(forAlpha: OpacityMath.alpha(forSliderPosition: p)) == p)
        }
    }

    @Test func sliderMinimumDependsOnFullTransparency() {
        #expect(OpacityMath.sliderMinimum(allowFullTransparency: false) == 10)
        #expect(OpacityMath.sliderMinimum(allowFullTransparency: true) == 0)
    }

    @Test func effectiveAlpha() {
        #expect(OpacityMath.effectiveAlpha(nil, isFocused: true) == 255)
        let disabled = ModificationSettings(enabled: false, foreground: 10)
        #expect(OpacityMath.effectiveAlpha(disabled, isFocused: true) == 255)
        var rule = ModificationSettings(enabled: true, separateBackgroundValue: false, foreground: 100, background: 40)
        #expect(OpacityMath.effectiveAlpha(rule, isFocused: true) == 100)
        #expect(OpacityMath.effectiveAlpha(rule, isFocused: false) == 100)
        rule.separateBackgroundValue = true
        #expect(OpacityMath.effectiveAlpha(rule, isFocused: false) == 40)
    }

    @Test func overlayOpacityGivesTheSameBlendAsRealAlpha() {
        #expect(OpacityMath.overlayOpacity(forAlpha: 255) == 0)
        #expect(OpacityMath.overlayOpacity(forAlpha: 0) == 1)
        // Overlay over an opaque window: o·bg + (1-o)·win == a·win + (1-a)·bg
        for a in stride(from: 0, through: 255, by: 17) {
            let alpha = UInt8(a)
            let o = OpacityMath.overlayOpacity(forAlpha: alpha)
            let win = 0.8, bg = 0.1
            let seen = o * bg + (1 - o) * win
            let real = Double(alpha) / 255 * win + (1 - Double(alpha) / 255) * bg
            #expect(abs(seen - real) < 1e-9)
        }
    }

    @Test func hotkeyStepsMatchUpstreamFloorsAndCeiling() {
        #expect(OpacityMath.increasedTransparency(255, allowFullTransparency: false) == 239)
        #expect(OpacityMath.increasedTransparency(33, allowFullTransparency: false) == 17)
        #expect(OpacityMath.increasedTransparency(32, allowFullTransparency: false) == 16)
        #expect(OpacityMath.increasedTransparency(16, allowFullTransparency: false) == 16)
        #expect(OpacityMath.increasedTransparency(0, allowFullTransparency: false) == 16)
        #expect(OpacityMath.increasedTransparency(17, allowFullTransparency: true) == 1)
        #expect(OpacityMath.increasedTransparency(16, allowFullTransparency: true) == 0)
        #expect(OpacityMath.reducedTransparency(238) == 254)
        #expect(OpacityMath.reducedTransparency(239) == 255)
        #expect(OpacityMath.reducedTransparency(255) == 255)
        #expect(OpacityMath.reducedTransparency(0) == 16)
    }
}
