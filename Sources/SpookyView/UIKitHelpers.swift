// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent).
// This program is free software under the GNU GPL v3.0 or later, WITHOUT ANY
// WARRANTY; see the LICENSE file. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore

/// Small builders for the hand-laid-out windows (no Interface Builder here).
@MainActor
enum UI {
    static func label(_ text: String, frame: NSRect, bold: Bool = false, size: CGFloat = NSFont.systemFontSize,
                      wraps: Bool = false, secondary: Bool = false) -> NSTextField {
        let field = wraps ? NSTextField(wrappingLabelWithString: text) : NSTextField(labelWithString: text)
        field.frame = frame
        field.font = bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
        if secondary { field.textColor = .secondaryLabelColor }
        return field
    }

    static func checkbox(_ title: String, frame: NSRect, target: AnyObject?, action: Selector?) -> NSButton {
        let box = NSButton(checkboxWithTitle: title, target: target, action: action)
        box.frame = frame
        return box
    }

    static func button(_ title: String, frame: NSRect, target: AnyObject?, action: Selector?, isDefault: Bool = false,
                       isCancel: Bool = false) -> NSButton {
        let button = NSButton(title: title, target: target, action: action)
        button.frame = frame
        button.bezelStyle = .rounded
        if isDefault { button.keyEquivalent = "\r" }
        if isCancel { button.keyEquivalent = "\u{1b}" }
        return button
    }

    /// Tells VoiceOver what a control is for, when only its place next to a text shows that.
    static func name(_ view: NSView, _ parts: L10nKey...) {
        let text = parts.map { L10n.string($0).trimmingCharacters(in: CharacterSet(charactersIn: ":…")) }
        view.setAccessibilityLabel(text.joined(separator: ", "))
    }

    /// A single-selection table inside a scroll view.
    static func table(columns: [(id: String, title: String, width: CGFloat)], frame: NSRect, showHeader: Bool,
                      owner: NSTableViewDataSource & NSTableViewDelegate) -> (NSScrollView, NSTableView) {
        let table = NSTableView()
        for column in columns {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.id))
            col.title = column.title
            col.width = column.width
            col.resizingMask = .autoresizingMask
            table.addTableColumn(col)
        }
        if !showHeader { table.headerView = nil }
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.usesAlternatingRowBackgroundColors = false
        table.rowHeight = 22
        table.style = .fullWidth
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = owner
        table.delegate = owner
        let scroll = NSScrollView(frame: frame)
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        return (scroll, table)
    }

    /// A table cell with an optional icon and a text label.
    static func cell(in table: NSTableView, text: String, icon: NSImage?) -> NSTableCellView {
        let id = NSUserInterfaceItemIdentifier(icon == nil ? "text" : "icon-text")
        let cell = (table.makeView(withIdentifier: id, owner: nil) as? NSTableCellView) ?? {
            let cell = NSTableCellView()
            cell.identifier = id
            let field = NSTextField(labelWithString: "")
            field.lineBreakMode = .byTruncatingTail
            field.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(field)
            cell.textField = field
            var constraints = [field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                               field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4)]
            if icon != nil {
                let imageView = NSImageView()
                imageView.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(imageView)
                cell.imageView = imageView
                constraints += [imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                                imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                                imageView.widthAnchor.constraint(equalToConstant: 16),
                                imageView.heightAnchor.constraint(equalToConstant: 16),
                                field.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 6)]
            } else {
                constraints.append(field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4))
            }
            NSLayoutConstraint.activate(constraints)
            return cell
        }()
        cell.textField?.stringValue = text
        cell.imageView?.image = icon
        return cell
    }

    static func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.string(.errorTitle)
        alert.informativeText = message
        alert.addButton(withTitle: L10n.string(.ok))
        NSApp.activate()
        alert.runModal()
    }

    /// A window that is closed by hiding it, so its controller can reopen it.
    static func makeWindow(title: String, size: NSSize, closable: Bool = true) -> NSWindow {
        var style: NSWindow.StyleMask = [.titled]
        if closable { style.insert(.closable) }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: style,
                              backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}

/// Icons for running apps and the app's own art.
@MainActor
enum Icons {
    static func appIcon(for appID: String) -> NSImage {
        if let running = AppIdentity.runningApps(for: appID).first, let icon = running.icon {
            return icon
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: appID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }

    /// The ghost app icon (AppIcon.icns in the bundle).
    static var ghost: NSImage {
        NSApp.applicationIconImage ?? NSImage(size: NSSize(width: 128, height: 128))
    }

    /// Monochrome template ghost for the menu bar.
    static var menuBarGhost: NSImage {
        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            return image
        }
        // Running outside the app bundle (swift run): a plain template circle.
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 3, dy: 2)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
