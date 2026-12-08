// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent).
// This program is free software under the GNU GPL v3.0 or later, WITHOUT ANY
// WARRANTY; see the LICENSE file. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore

/// `SpookyView --self-test <dir>`: builds every window and the menu, renders each
/// window's content to <dir>/<name>.png (offscreen; needs no Screen Recording
/// permission), prints the menu, permissions and status item state, then quits.
/// Settings are read but never written. Used by the build checks.
@MainActor
enum SelfTest {
    static var outputDirectory: URL? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--self-test") else { return nil }
        let path = i + 1 < args.count ? args[i + 1] : NSTemporaryDirectory()
        return URL(fileURLWithPath: path)
    }

    static func run(statusItem: NSStatusItem, windows: [(String, NSWindow)], output: URL) {
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var lines: [String] = []
        lines.append("name=\(AppInfo.name) version=\(AppInfo.version) language=\(L10n.language.rawValue)")
        lines.append("bundle=\(Bundle.main.bundleIdentifier ?? "-") icon=\(Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil) menuBarIcon=\(Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png") != nil) license=\(Bundle.main.url(forResource: "LICENSE", withExtension: nil) != nil)")
        lines.append("statusItem visible=\(statusItem.isVisible) hasImage=\(statusItem.button?.image != nil) template=\(statusItem.button?.image?.isTemplate ?? false) tooltip=\(statusItem.button?.toolTip ?? "-")")
        for item in statusItem.menu?.items ?? [] where !item.isSeparatorItem {
            lines.append("menu: \(item.title)\(item.keyEquivalent.isEmpty ? "" : " [⌘\(item.keyEquivalent)]")")
        }
        lines.append("permissions screenRecording=\(Permissions.screenRecordingGranted) accessibility=\(Permissions.accessibilityGranted)")
        for (name, window) in windows {
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                lines.append("window \(name): no content")
                continue
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            // The window background is not part of the content view; paint it first.
            let composite = NSImage(size: view.bounds.size, flipped: false) { rect in
                NSColor(white: 0.93, alpha: 1).setFill()
                rect.fill()
                rep.draw(in: rect)
                return true
            }
            let url = output.appendingPathComponent("\(name).png")
            if let tiff = composite.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) {
                try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
            }
            lines.append("window \(name): title=\"\(window.title)\" size=\(Int(view.bounds.width))x\(Int(view.bounds.height)) visible=\(window.isVisible) -> \(url.lastPathComponent)")
        }
        let credits = AboutPanel.credits().string.replacingOccurrences(of: "\n", with: " | ")
        lines.append("about credits: \(credits)")
        print(lines.joined(separator: "\n"))
        fflush(stdout)
    }
}
