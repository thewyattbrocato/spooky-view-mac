// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent).
// This program is free software under the GNU GPL v3.0 or later, WITHOUT ANY
// WARRANTY; see the LICENSE file. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ApplicationServices
import CoreGraphics
import SpookyCore

/// The two macOS privacy permissions the app needs.
enum Permissions {
    /// Screen & System Audio Recording: needed to capture what is behind a window.
    static var screenRecordingGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Accessibility: needed to read the focused window, subroles and titles.
    /// `AXIsProcessTrusted()` alone can disagree with reality for an ad-hoc signed app
    /// (a switch that is on for an older build), so it is checked against a real call.
    static var accessibilityGranted: Bool {
        PermissionLogic.accessibilityGranted(trustedFlag: AXIsProcessTrusted(), probe: accessibilityProbe())
    }

    /// Reads one attribute from the Dock, which is always running. macOS answers
    /// `.apiDisabled` for a process that is not trusted.
    static func accessibilityProbe() -> AccessibilityProbeResult {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else {
            return .inconclusive
        }
        let element = AXUIElementCreateApplication(dock.processIdentifier)
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) {
        case .success: return .works
        case .apiDisabled: return .denied
        default: return .inconclusive
        }
    }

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

    /// Removes this app's Accessibility entry with `tccutil reset` (this bundle id only),
    /// then asks macOS again. Returns an error text on failure.
    @discardableResult
    static func repairAccessibility() -> String? {
        let bundleID = Bundle.main.bundleIdentifier ?? "org.spookyviewformac.SpookyView"
        guard let arguments = PermissionLogic.tccutilResetArguments(service: .accessibility, bundleID: bundleID) else {
            return bundleID
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = arguments
        let errorPipe = Pipe()
        process.standardError = errorPipe
        process.standardOutput = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return error.localizedDescription
        }
        guard process.terminationStatus == 0 else {
            let text = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        requestAccessibility()
        return nil
    }

    private static func open(_ link: String) {
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }
}
