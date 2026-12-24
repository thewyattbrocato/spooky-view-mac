// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Replaces the window enumeration of WindowsEnum.cpp (EnumDesktopWindows,
// GetForegroundWindow, GetClassName, process lookup) with CGWindowList,
// NSRunningApplication and the Accessibility API. Modified 2026-12-08.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ApplicationServices
import SpookyCore

/// One on-screen window as the window server reports it.
struct WindowEntry {
    let id: CGWindowID
    let pid: pid_t
    /// Global coordinates, origin at the top-left of the primary display.
    let frame: CGRect
    let title: String?
    let layer: Int
    let alpha: Double
}

enum WindowCatalog {
    /// All on-screen windows, front to back.
    static func onScreenWindows() -> [WindowEntry] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap(entry(from:))
    }

    /// All windows (including off-screen ones) of one process, front to back.
    static func windows(of pid: pid_t) -> [WindowEntry] {
        guard let list = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap(entry(from:)).filter { $0.pid == pid && $0.layer == 0 }
    }

    private static func entry(from info: [String: Any]) -> WindowEntry? {
        guard let number = info[kCGWindowNumber as String] as? NSNumber,
              let pid = info[kCGWindowOwnerPID as String] as? NSNumber,
              let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { return nil }
        let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
        let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
        let title = info[kCGWindowName as String] as? String
        return WindowEntry(id: CGWindowID(number.uint32Value), pid: pid_t(pid.int32Value), frame: frame,
                           title: title, layer: layer, alpha: alpha)
    }

    /// Whether a window is one rules can apply to: a normal-level window of
    /// another app that is visible and not tiny (helper or tooltip windows).
    static func isUsable(_ entry: WindowEntry, ownPID: pid_t) -> Bool {
        entry.layer == 0 && entry.pid != ownPID && entry.alpha > 0
            && entry.frame.width >= 40 && entry.frame.height >= 40
    }
}

/// App identity for a process: bundle identifier (or executable name) and name.
struct AppIdentity {
    let appID: String
    let name: String

    static func of(pid: pid_t) -> AppIdentity? {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return nil }
        return of(app)
    }

    static func of(_ app: NSRunningApplication) -> AppIdentity {
        let id = app.bundleIdentifier ?? app.executableURL?.lastPathComponent ?? "pid-\(app.processIdentifier)"
        let name = app.localizedName ?? app.executableURL?.deletingPathExtension().lastPathComponent ?? id
        return AppIdentity(appID: id, name: name)
    }

    /// Running processes that belong to an app ID (bundle id or executable name).
    static func runningApps(for appID: String) -> [NSRunningApplication] {
        let key = appID.lowercased()
        return NSWorkspace.shared.runningApplications.filter {
            ($0.bundleIdentifier?.lowercased() == key) || ($0.executableURL?.lastPathComponent.lowercased() == key)
        }
    }
}

/// Small cache so the 10 Hz tracking loop does not re-query process info.
@MainActor
final class AppIdentityCache {
    private var cache: [pid_t: AppIdentity] = [:]
    private let find: (pid_t) -> AppIdentity?

    init(find: @escaping (pid_t) -> AppIdentity? = AppIdentity.of(pid:)) { self.find = find }

    func identity(for pid: pid_t) -> AppIdentity? {
        if let hit = cache[pid] { return hit }
        guard let identity = find(pid) else { return nil }
        cache[pid] = identity
        return identity
    }

    func prune(keeping pids: Set<pid_t>) {
        cache = cache.filter { pids.contains($0.key) }
    }
}

// MARK: - Accessibility

/// Maps an AX window element to its window server id. Private but stable and
/// widely used (HIServices); there is no public equivalent.
@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

enum AXHelper {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// A timeout set on one element does not carry over to the elements read from it, and
    /// the default is several seconds. The system-wide element sets it for all of them.
    static func limitWaiting() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    }

    static func appElement(_ pid: pid_t) -> AXUIElement {
        let element = AXUIElementCreateApplication(pid)
        // Never let an unresponsive app stall the tracking loop.
        AXUIElementSetMessagingTimeout(element, 0.15)
        return element
    }

    static func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    static func windowID(_ element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard _AXUIElementGetWindow(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    static func windows(of pid: pid_t) -> [AXUIElement] {
        guard isTrusted else { return [] }
        let list: [AXUIElement]? = attribute(appElement(pid), kAXWindowsAttribute as String)
        return list ?? []
    }

    static func focusedWindow(of pid: pid_t) -> AXUIElement? {
        guard isTrusted else { return nil }
        let value: AnyObject? = attribute(appElement(pid), kAXFocusedWindowAttribute as String)
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func subrole(_ element: AXUIElement) -> String? {
        attribute(element, kAXSubroleAttribute as String)
    }

    static func title(_ element: AXUIElement) -> String? {
        attribute(element, kAXTitleAttribute as String)
    }

    /// AX element for a window id, if the owning app exposes it.
    static func element(for windowID: CGWindowID, pid: pid_t) -> AXUIElement? {
        windows(of: pid).first { self.windowID($0) == windowID }
    }

    /// Subroles of all AX windows of a process, keyed by window id; nil when it does not answer.
    static func subroles(of pid: pid_t) -> [CGWindowID: String]? {
        guard isTrusted else { return [:] }
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(appElement(pid), kAXWindowsAttribute as CFString, &value)
        if error == .cannotComplete { return nil }
        var result: [CGWindowID: String] = [:]
        for window in value as? [AXUIElement] ?? [] {
            if let id = windowID(window), let subrole = subrole(window) {
                result[id] = subrole
            }
        }
        return result
    }

    static func raise(windowID: CGWindowID, pid: pid_t) {
        if let element = element(for: windowID, pid: pid) {
            AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        }
        NSRunningApplication(processIdentifier: pid)?.activate()
    }
}

/// What the hotkeys act on: the focused window of the frontmost app.
struct FocusedWindow {
    let identity: WindowIdentity
    let appName: String
}

enum FocusedWindowLocator {
    @MainActor
    static func current() -> FocusedWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return nil }
        let appIdentity = AppIdentity.of(app)
        let pid = app.processIdentifier
        if let element = AXHelper.focusedWindow(of: pid) {
            let identity = WindowIdentity(appID: appIdentity.appID, subrole: AXHelper.subrole(element),
                                          title: AXHelper.title(element))
            return FocusedWindow(identity: identity, appName: appIdentity.name)
        }
        // Without Accessibility: the frontmost window of the frontmost app.
        let ownPID = getpid()
        guard let entry = WindowCatalog.onScreenWindows().first(where: {
            $0.pid == pid && WindowCatalog.isUsable($0, ownPID: ownPID)
        }) else { return nil }
        return FocusedWindow(identity: WindowIdentity(appID: appIdentity.appID, title: entry.title),
                             appName: appIdentity.name)
    }
}
