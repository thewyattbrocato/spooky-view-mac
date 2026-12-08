// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent).
// This program is free software under the GNU GPL v3.0 or later, WITHOUT ANY
// WARRANTY; see the LICENSE file. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ApplicationServices
import CoreGraphics

/// The two macOS privacy permissions the app needs.
enum Permissions {
    /// Screen & System Audio Recording: needed to capture what is behind a window.
    static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Accessibility: needed to read the focused window, subroles and titles.
    static var accessibilityGranted: Bool { AXIsProcessTrusted() }

    static var allGranted: Bool { screenRecordingGranted && accessibilityGranted }

    /// Shows the system prompt (first time only) and opens the settings pane.
    static func requestScreenRecording() {
        if !CGRequestScreenCaptureAccess() {
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        }
    }

    static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        }
    }

    private static func open(_ link: String) {
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }
}
