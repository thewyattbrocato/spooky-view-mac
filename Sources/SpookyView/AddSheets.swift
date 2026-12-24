// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CAddAppDialog.cpp, CAddWindowDialog.cpp
// and the IDD_ADD_APP / IDD_ADD_WINDOW dialogs in SpookyView.rc. Modified
// 2026-12-08: running apps come from NSWorkspace, Browse picks an .app bundle,
// and windows are listed with their Accessibility subrole and title.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore
import UniformTypeIdentifiers

/// "Add app": running apps list, an identifier field and Browse….
@MainActor
final class AddAppSheet: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private struct Row { let id: String; let name: String; let icon: NSImage? }
    private let sheet: NSWindow
    private var rows: [Row] = []
    private var table: NSTableView!
    private let field = NSTextField()
    /// The app picked in the list or with Browse…, whose name goes with its identifier only.
    private var chosen: (id: String, name: String)?
    private let completion: (String, String) -> Void

    init(completion: @escaping (_ appID: String, _ displayName: String) -> Void) {
        self.completion = completion
        sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 440), styleMask: [.titled],
                         backing: .buffered, defer: false)
        sheet.title = L10n.string(.addAppTitle)
        super.init()
        let own = getpid()
        var seen = Set<String>()
        rows = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
            .map { AppIdentity.of($0) }
            .filter { seen.insert($0.appID.lowercased()).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .map { Row(id: $0.appID, name: $0.name, icon: Icons.appIcon(for: $0.appID)) }
        build()
    }

    private func build() {
        let view = sheet.contentView!
        view.addSubview(UI.label(L10n.string(.runningApps), frame: NSRect(x: 20, y: 408, width: 440, height: 18)))
        let (scroll, table) = UI.table(columns: [("name", L10n.string(.columnName), 190),
                                                 ("id", L10n.string(.columnBundleID), 230)],
                                       frame: NSRect(x: 20, y: 110, width: 440, height: 292), showHeader: true, owner: self)
        self.table = table
        view.addSubview(scroll)
        view.addSubview(UI.label(L10n.string(.appIdentifierLabel), frame: NSRect(x: 20, y: 78, width: 130, height: 18)))
        field.frame = NSRect(x: 150, y: 76, width: 310, height: 22)
        field.placeholderString = "com.example.App"
        UI.name(table, .runningApps)
        UI.name(field, .appIdentifierLabel)
        view.addSubview(field)
        view.addSubview(UI.button(L10n.string(.browse), frame: NSRect(x: 16, y: 16, width: 110, height: 32),
                                  target: self, action: #selector(browse)))
        view.addSubview(UI.button(L10n.string(.addConfirm), frame: NSRect(x: 240, y: 16, width: 110, height: 32),
                                  target: self, action: #selector(add), isDefault: true))
        view.addSubview(UI.button(L10n.string(.cancel), frame: NSRect(x: 352, y: 16, width: 110, height: 32),
                                  target: self, action: #selector(cancel), isCancel: true))
    }

    var window: NSWindow { sheet }

    func begin(on parent: NSWindow) {
        parent.beginSheet(sheet)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = rows[row]
        if tableColumn?.identifier.rawValue == "name" {
            return UI.cell(in: tableView, text: item.name, icon: item.icon)
        }
        return UI.cell(in: tableView, text: item.id, icon: nil)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard table.selectedRow >= 0 else { return }
        choose(id: rows[table.selectedRow].id, name: rows[table.selectedRow].name)
    }

    func choose(id: String, name: String) {
        field.stringValue = id
        chosen = (id, name)
    }

    /// The name shown for an identifier: a known app's name, else the identifier itself.
    func displayName(for id: String) -> String {
        let known = rows.map { (id: $0.id, name: $0.name) } + [chosen].compactMap { $0 }
        return known.first { $0.id.lowercased() == id.lowercased() }?.name ?? id
    }

    @objc private func browse() {
        let panel = NSOpenPanel()
        panel.title = L10n.string(.selectProgram)
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: sheet) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            let bundle = Bundle(url: url)
            let id = bundle?.bundleIdentifier ?? bundle?.executableURL?.lastPathComponent ?? url.deletingPathExtension().lastPathComponent
            let name = FileManager.default.displayName(atPath: url.path)
            self.choose(id: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
        }
    }

    @objc private func add() {
        let id = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { NSSound.beep(); return }
        end()
        completion(id, displayName(for: id))
    }

    @objc private func cancel() { end() }

    private func end() {
        sheet.sheetParent?.endSheet(sheet)
    }
}

/// "Add window": the app's visible windows (type and title), a match kind and a value.
@MainActor
final class AddWindowSheet: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    struct Row { let type: String?; let title: String }
    private let sheet: NSWindow
    private var rows: [Row] = []
    private var table: NSTableView!
    let kindPopup = NSPopUpButton()
    let field = NSTextField()
    private let completion: (WindowMatchKind, String) -> Void

    convenience init(appID: String, completion: @escaping (WindowMatchKind, String) -> Void) {
        self.init(rows: Self.windows(of: appID), completion: completion)
    }

    init(rows: [Row], completion: @escaping (WindowMatchKind, String) -> Void) {
        self.completion = completion
        sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 440), styleMask: [.titled],
                         backing: .buffered, defer: false)
        sheet.title = L10n.string(.addWindowTitle)
        super.init()
        self.rows = rows
        build()
    }

    /// Visible windows of every running process of the app.
    private static func windows(of appID: String) -> [Row] {
        var result: [Row] = []
        for app in AppIdentity.runningApps(for: appID) {
            let pid = app.processIdentifier
            let axWindows = AXHelper.windows(of: pid)
            if !axWindows.isEmpty {
                for window in axWindows {
                    result.append(Row(type: AXHelper.subrole(window), title: AXHelper.title(window) ?? ""))
                }
            } else {
                for entry in WindowCatalog.windows(of: pid) where entry.frame.width >= 40 && entry.frame.height >= 40 {
                    result.append(Row(type: nil, title: entry.title ?? ""))
                }
            }
        }
        return result
    }

    private func build() {
        let view = sheet.contentView!
        view.addSubview(UI.label(L10n.string(.visibleWindows), frame: NSRect(x: 20, y: 408, width: 440, height: 18)))
        let (scroll, table) = UI.table(columns: [("type", L10n.string(.columnType), 160),
                                                 ("title", L10n.string(.columnTitle), 260)],
                                       frame: NSRect(x: 20, y: 140, width: 440, height: 262), showHeader: true, owner: self)
        self.table = table
        view.addSubview(scroll)
        view.addSubview(UI.label(L10n.string(.matchLabel), frame: NSRect(x: 20, y: 106, width: 120, height: 18)))
        kindPopup.frame = NSRect(x: 146, y: 100, width: 316, height: 28)
        kindPopup.addItems(withTitles: [L10n.string(.matchWindowType), L10n.string(.matchTitleContains)])
        kindPopup.target = self
        kindPopup.action = #selector(kindChanged)
        view.addSubview(kindPopup)
        view.addSubview(UI.label(L10n.string(.valueLabel), frame: NSRect(x: 20, y: 74, width: 120, height: 18)))
        field.frame = NSRect(x: 150, y: 72, width: 310, height: 22)
        field.placeholderString = "AXStandardWindow"
        UI.name(table, .visibleWindows)
        UI.name(kindPopup, .matchLabel)
        UI.name(field, .valueLabel)
        view.addSubview(field)
        view.addSubview(UI.button(L10n.string(.addConfirm), frame: NSRect(x: 240, y: 16, width: 110, height: 32),
                                  target: self, action: #selector(add), isDefault: true))
        view.addSubview(UI.button(L10n.string(.cancel), frame: NSRect(x: 352, y: 16, width: 110, height: 32),
                                  target: self, action: #selector(cancel), isCancel: true))
    }

    var window: NSWindow { sheet }

    func begin(on parent: NSWindow) { parent.beginSheet(sheet) }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = rows[row]
        let text = tableColumn?.identifier.rawValue == "type" ? (item.type ?? "—") : item.title
        return UI.cell(in: tableView, text: text, icon: nil)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard table.selectedRow >= 0 else { return }
        let row = rows[table.selectedRow]
        kindPopup.selectItem(at: row.type == nil ? 1 : 0)
        // Picking a window sets both; a typed title would never match as a window type.
        field.stringValue = ""
        kindChanged()
    }

    func selectWindow(row: Int) { table.selectRowIndexes([row], byExtendingSelection: false) }

    private var kind: WindowMatchKind { kindPopup.indexOfSelectedItem == 1 ? .titleContains : .windowType }

    /// Offers the picked window's type or title, whichever the rule will match on.
    /// Text typed by hand is left alone.
    @objc func kindChanged() {
        field.placeholderString = kind == .windowType ? "AXStandardWindow" : ""
        let offered = rows.flatMap { [$0.type ?? "", $0.title] }
        guard table.selectedRow >= 0, field.stringValue.isEmpty || offered.contains(field.stringValue) else { return }
        let row = rows[table.selectedRow]
        field.stringValue = kind == .windowType ? row.type ?? "" : row.title
    }

    @objc private func add() {
        let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { NSSound.beep(); return }
        let kind = kind
        sheet.sheetParent?.endSheet(sheet)
        completion(kind, value)
    }

    @objc private func cancel() { sheet.sheetParent?.endSheet(sheet) }
}
