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

    /// Privacy services the repair button may reset. Fixed list: the service name is
    /// passed to `tccutil`, so nothing else is ever accepted.
    public enum RepairService: String, Sendable {
        case accessibility = "Accessibility"
    }

    /// Arguments for `/usr/bin/tccutil` that clear this app's entry for one service.
    /// Returns nil when the bundle identifier is empty or has characters a bundle id cannot have.
    public static func tccutilResetArguments(service: RepairService, bundleID: String) -> [String]? {
        guard isValidBundleID(bundleID) else { return nil }
        return ["reset", service.rawValue, bundleID]
    }

    static func isValidBundleID(_ id: String) -> Bool {
        // A leading "-" would be read by tccutil as an option, and a bundle id has no reason to start with one.
        guard !id.isEmpty, id.count <= 255, !id.hasPrefix("-"), !id.hasPrefix(".") else { return false }
        return id.unicodeScalars.allSatisfy { scalar in
            (scalar.value < 128) && (CharacterSet.alphanumerics.contains(scalar) || scalar == "." || scalar == "-")
        }
    }
}
