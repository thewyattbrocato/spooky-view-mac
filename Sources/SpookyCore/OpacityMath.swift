// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: the slider conversion in
// CSetupDialog.cpp (TRANSPARENCY_TRACKER_STEPS, SetTrackbars, SetAlpha,
// ApplyFullTransparencySettings), the hotkey steps in WindowsEnum.cpp and the
// alpha choice in WindowsEnum::SetWindowAlpha. Modified 2026-12-08: added the
// overlay strength used by the macOS see-through overlay.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum OpacityMath {
    /// Slider positions run 0...100 where 100 is opaque.
    public static let sliderMaximum = 100
    /// One hotkey press changes alpha by this much (~6%).
    public static let hotkeyStep = 16

    /// Lowest slider position: 10 normally, 0 with "Allow full transparency".
    public static func sliderMinimum(allowFullTransparency: Bool) -> Int {
        allowFullTransparency ? 0 : 10
    }

    /// Slider position (0...100) for an alpha value: round(alpha × 100 / 255).
    public static func sliderPosition(forAlpha alpha: UInt8) -> Int {
        Int((Double(alpha) * 100.0 / 255.0).rounded())
    }

    /// Alpha value for a slider position: round(position × 255 / 100), clamped.
    public static func alpha(forSliderPosition position: Int) -> UInt8 {
        let clamped = min(max(position, 0), sliderMaximum)
        return UInt8((Double(clamped) * 255.0 / 100.0).rounded())
    }

    /// The alpha a window gets from its rule. Disabled or missing rules mean opaque.
    /// Inactive windows use the background value only when "separate value" is on.
    public static func effectiveAlpha(_ rule: ModificationSettings?, isFocused: Bool) -> UInt8 {
        guard let rule, rule.enabled else { return 255 }
        if isFocused { return rule.foreground }
        return rule.separateBackgroundValue ? rule.background : rule.foreground
    }

    /// Opacity of the see-through overlay that fakes a window alpha.
    ///
    /// The overlay shows what is behind the window, drawn over the window at
    /// strength `1 − alpha/255`, so the screen shows
    /// `alpha·window + (1 − alpha)·background`, the same blend real alpha gives.
    public static func overlayOpacity(forAlpha alpha: UInt8) -> Double {
        1.0 - Double(alpha) / 255.0
    }

    /// One "increase transparency" hotkey step (upstream Page Up / Home).
    /// The floor is 16, or 0 with full transparency allowed.
    public static func increasedTransparency(_ alpha: UInt8, allowFullTransparency: Bool) -> UInt8 {
        if allowFullTransparency {
            return alpha > 16 ? alpha - 16 : 0
        }
        return alpha > 32 ? alpha - 16 : 16
    }

    /// One "reduce transparency" hotkey step (upstream Page Down / End). Ceiling 255.
    public static func reducedTransparency(_ alpha: UInt8) -> UInt8 {
        alpha < 239 ? alpha + 16 : 255
    }

    /// Percentage shown next to sliders and in menus (0...100, 100 = opaque).
    public static func percent(forAlpha alpha: UInt8) -> Int {
        sliderPosition(forAlpha: alpha)
    }
}
