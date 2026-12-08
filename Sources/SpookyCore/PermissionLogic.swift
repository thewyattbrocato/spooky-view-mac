// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent).
// This program is free software under the GNU GPL v3.0 or later, WITHOUT ANY
// WARRANTY; see the LICENSE file. SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// What a real Accessibility API call to another app told us.
public enum AccessibilityProbeResult: Equatable, Sendable {
    /// The call returned data: this process may use Accessibility.
    case works
    /// macOS answered "API disabled": this process is not trusted.
    case denied
    /// The call failed for an unrelated reason (the target app did not answer).
    case inconclusive
}

/// Pure decisions about the two privacy permissions, kept free of AppKit so they can be tested.
public enum PermissionLogic {
    /// Combines `AXIsProcessTrusted()` with a real API probe. The probe wins when it
    /// is conclusive: a toggle that is on for an older build of this ad-hoc signed app
    /// can make the flag and the real behavior disagree.
    public static func accessibilityGranted(trustedFlag: Bool, probe: AccessibilityProbeResult) -> Bool {
        switch probe {
        case .works: return true
        case .denied: return false
        case .inconclusive: return trustedFlag
        }
    }

    /// The menu item that opens the welcome window is shown only while something is missing.
    public static func showPermissionsMenuItem(screenRecordingGranted: Bool, accessibilityGranted: Bool) -> Bool {
        !(screenRecordingGranted && accessibilityGranted)
    }

    /// Arguments for `/usr/bin/tccutil` that clear this app's Accessibility entry.
    public static func accessibilityResetArguments(bundleID: String) -> [String] {
        ["reset", "Accessibility", bundleID]
    }
}
