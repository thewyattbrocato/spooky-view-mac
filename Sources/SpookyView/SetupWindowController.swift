// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CSetupDialog.cpp and the IDD_SETUP
// dialog in SpookyView.rc (Apps list, Windows list, Enable transparency,
// Always on top, the two transparency sliders, OK / Cancel / Apply).
// Modified 2026-12-08: AppKit window; apps are bundle identifiers and windows
// are window-type or title rules.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore

@MainActor
final class SetupWindowController: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    let window: NSWindow
    /// Edits go into this working copy; Apply/OK hand it back (upstream GetNewSettings).
    private(set) var working: Settings
    private let onApply: (Settings) -> Void
    private let onClose: () -> Void
    private var allowFullTransparency: Bool

    private var appsTable: NSTableView!
    private var windowsTable: NSTableView!
    private var appRemoveButton: NSButton!
    private var windowAddButton: NSButton!
    private var windowRemoveButton: NSButton!
    private var detailViews: [NSView] = []
    private var enabledBox: NSButton!
    private var alwaysOnTopBox: NSButton!
    private var alwaysOnTopHelp: NSTextField!
    private var separateBox: NSButton!
    private var foregroundSlider: NSSlider!
    private var backgroundSlider: NSSlider!
    private var foregroundValue: NSTextField!
    private var backgroundValue: NSTextField!
    private var sliderCaptions: [NSTextField] = []
    private var backgroundCaptions: [NSTextField] = []
    private var currentSheet: AnyObject?

    init(settings: Settings, onApply: @escaping (Settings) -> Void, onClose: @escaping () -> Void) {
        working = settings
        allowFullTransparency = settings.allowFullTransparency
        self.onApply = onApply
        self.onClose = onClose
        window = UI.makeWindow(title: AppInfo.name, size: NSSize(width: 790, height: 480))
        super.init()
        window.delegate = self
        build()
        refreshDetail()
    }

    // MARK: Layout

    private func build() {
        let view = window.contentView!
        // Apps column
        view.addSubview(UI.label(L10n.string(.setupApps), frame: NSRect(x: 20, y: 448, width: 200, height: 18)))
        let (appsScroll, apps) = UI.table(columns: [("app", "", 206)], frame: NSRect(x: 20, y: 96, width: 220, height: 346),
                                          showHeader: false, owner: self)
        appsTable = apps
        view.addSubview(appsScroll)
        let appAddButton = UI.button(L10n.string(.add), frame: NSRect(x: 16, y: 60, width: 115, height: 32),
                                     target: self, action: #selector(addApp))
        view.addSubview(appAddButton)
        appRemoveButton = UI.button(L10n.string(.remove), frame: NSRect(x: 129, y: 60, width: 115, height: 32),
                                    target: self, action: #selector(removeApp))
        view.addSubview(appRemoveButton)

        // Windows column
        view.addSubview(UI.label(L10n.string(.setupWindows), frame: NSRect(x: 260, y: 448, width: 200, height: 18)))
        let (windowsScroll, windows) = UI.table(columns: [("window", "", 206)], frame: NSRect(x: 260, y: 96, width: 220, height: 346),
                                                showHeader: false, owner: self)
        windowsTable = windows
        view.addSubview(windowsScroll)
        windowAddButton = UI.button(L10n.string(.add), frame: NSRect(x: 256, y: 60, width: 115, height: 32),
                                    target: self, action: #selector(addWindow))
        windowRemoveButton = UI.button(L10n.string(.remove), frame: NSRect(x: 369, y: 60, width: 115, height: 32),
                                       target: self, action: #selector(removeWindow))
        view.addSubview(windowAddButton)
        view.addSubview(windowRemoveButton)

        UI.name(appsTable, .setupApps)
        UI.name(appAddButton, .add, .setupApps)
        UI.name(appRemoveButton, .remove, .setupApps)
        UI.name(windowsTable, .setupWindows)
        UI.name(windowAddButton, .add, .setupWindows)
        UI.name(windowRemoveButton, .remove, .setupWindows)

        // Detail panel
        enabledBox = UI.checkbox(L10n.string(.enableTransparency), frame: NSRect(x: 506, y: 444, width: 270, height: 22),
                                 target: self, action: #selector(detailChanged))
        alwaysOnTopBox = UI.checkbox(L10n.string(.alwaysOnTop), frame: NSRect(x: 506, y: 418, width: 270, height: 22),
                                     target: self, action: #selector(detailChanged))
        alwaysOnTopHelp = UI.label(L10n.string(.alwaysOnTopHelp), frame: NSRect(x: 524, y: 362, width: 252, height: 54),
                                   size: NSFont.smallSystemFontSize, wraps: true, secondary: true)

        let box = NSBox(frame: NSRect(x: 500, y: 96, width: 280, height: 262))
        box.title = L10n.string(.transparencyGroup)
        let inner = box.contentView!
        let width: CGFloat = 244
        let fgTitle = UI.label(L10n.string(.activeWindow), frame: NSRect(x: 8, y: 196, width: 150, height: 18))
        foregroundValue = UI.label("", frame: NSRect(x: 184, y: 196, width: 68, height: 18), secondary: true)
        foregroundValue.alignment = .right
        foregroundSlider = NSSlider(value: 100, minValue: 10, maxValue: 100, target: self, action: #selector(sliderMoved(_:)))
        foregroundSlider.frame = NSRect(x: 8, y: 170, width: width, height: 24)
        let fgLeft = UI.label(L10n.string(.transparent), frame: NSRect(x: 8, y: 152, width: 110, height: 16), size: NSFont.smallSystemFontSize, secondary: true)
        let fgRight = UI.label(L10n.string(.opaque), frame: NSRect(x: 142, y: 152, width: 110, height: 16), size: NSFont.smallSystemFontSize, secondary: true)
        fgRight.alignment = .right
        separateBox = UI.checkbox(L10n.string(.separateInactiveValue), frame: NSRect(x: 6, y: 112, width: 252, height: 22),
                                  target: self, action: #selector(detailChanged))
        let bgTitle = UI.label(L10n.string(.inactiveWindows), frame: NSRect(x: 8, y: 80, width: 150, height: 18))
        backgroundValue = UI.label("", frame: NSRect(x: 184, y: 80, width: 68, height: 18), secondary: true)
        backgroundValue.alignment = .right
        backgroundSlider = NSSlider(value: 100, minValue: 10, maxValue: 100, target: self, action: #selector(sliderMoved(_:)))
        backgroundSlider.frame = NSRect(x: 8, y: 54, width: width, height: 24)
        let bgLeft = UI.label(L10n.string(.transparent), frame: NSRect(x: 8, y: 36, width: 110, height: 16), size: NSFont.smallSystemFontSize, secondary: true)
        let bgRight = UI.label(L10n.string(.opaque), frame: NSRect(x: 142, y: 36, width: 110, height: 16), size: NSFont.smallSystemFontSize, secondary: true)
        bgRight.alignment = .right
        UI.name(foregroundSlider, .activeWindow)
        UI.name(backgroundSlider, .inactiveWindows)
        for v in [fgTitle, foregroundValue!, foregroundSlider!, fgLeft, fgRight, separateBox!, bgTitle, backgroundValue!,
                  backgroundSlider!, bgLeft, bgRight] as [NSView] {
            inner.addSubview(v)
        }
        sliderCaptions = [fgTitle, fgLeft, fgRight, foregroundValue]
        backgroundCaptions = [bgTitle, bgLeft, bgRight, backgroundValue]
        for v in [enabledBox!, alwaysOnTopBox!, alwaysOnTopHelp!, box] as [NSView] { view.addSubview(v) }
        detailViews = [enabledBox, alwaysOnTopBox, alwaysOnTopHelp, box]

        // OK / Cancel / Apply
        view.addSubview(UI.button(L10n.string(.ok), frame: NSRect(x: 436, y: 14, width: 110, height: 32),
                                  target: self, action: #selector(ok), isDefault: true))
        view.addSubview(UI.button(L10n.string(.cancel), frame: NSRect(x: 552, y: 14, width: 110, height: 32),
                                  target: self, action: #selector(cancel), isCancel: true))
        view.addSubview(UI.button(L10n.string(.apply), frame: NSRect(x: 668, y: 14, width: 110, height: 32),
                                  target: self, action: #selector(apply)))
    }

    // MARK: Public

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func selectApp(row: Int) {
        appsTable.selectRowIndexes([row], byExtendingSelection: false)
    }

    /// Settings window changed "Allow full transparency" (upstream re-applies slider ranges).
    func setAllowFullTransparency(_ allow: Bool) {
        allowFullTransparency = allow
        working.allowFullTransparency = allow
        refreshDetail()
    }

    /// Mirrors a hotkey change into the working copy (upstream CSetupDialog mirroring).
    func mirrorHotkey(_ action: HotkeyAction, from live: Settings, _ reference: RuleReference,
                      window identity: WindowIdentity, appName: String) {
        let selectedApp = appsTable.selectedRow
        let selectedWindow = windowsTable.selectedRow
        HotkeyLogic.mirror(action, from: live, reference, to: &working, window: identity, appDisplayName: appName)
        appsTable.reloadData()
        if selectedApp >= 0 { appsTable.selectRowIndexes([selectedApp], byExtendingSelection: false) }
        windowsTable.reloadData()
        if selectedWindow >= 0 { windowsTable.selectRowIndexes([selectedWindow], byExtendingSelection: false) }
        refreshDetail()
    }

    // MARK: Selection model

    /// App index in `working.apps` for the selected row; row 0 is "[All other apps]".
    private var selectedAppIndex: Int? {
        let row = appsTable?.selectedRow ?? -1
        return row >= 1 ? row - 1 : nil
    }

    /// Tables are told apart by their column, since they ask for data while
    /// they are still being built.
    private func isAppsTable(_ tableView: NSTableView) -> Bool {
        tableView.tableColumns.first?.identifier.rawValue == "app"
    }

    private var currentReference: RuleReference? {
        let appRow = appsTable?.selectedRow ?? -1
        guard appRow >= 0 else { return nil }
        guard let appIndex = selectedAppIndex else { return .global }
        let windowRow = windowsTable?.selectedRow ?? -1
        if windowRow >= 1 { return .window(app: appIndex, window: windowRow - 1) }
        return .app(appIndex)
    }

    // MARK: Table data

    func numberOfRows(in tableView: NSTableView) -> Int {
        if isAppsTable(tableView) { return working.apps.count + 1 }
        guard let appIndex = selectedAppIndex else { return 0 }
        return working.apps[appIndex].windows.count + 1
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if isAppsTable(tableView) {
            if row == 0 { return UI.cell(in: tableView, text: L10n.string(.allOtherApps), icon: nil) }
            let app = working.apps[row - 1]
            return UI.cell(in: tableView, text: app.displayName, icon: Icons.appIcon(for: app.appID))
        }
        if row == 0 { return UI.cell(in: tableView, text: L10n.string(.allOtherWindows), icon: nil) }
        guard let appIndex = selectedAppIndex else { return nil }
        return UI.cell(in: tableView, text: Self.describe(working.apps[appIndex].windows[row - 1]), icon: nil)
    }

    static func describe(_ rule: WindowRule) -> String {
        switch rule.kind {
        case .windowType: return L10n.format(.windowRuleType, rule.pattern)
        case .titleContains: return L10n.format(.windowRuleTitle, rule.pattern)
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        if let table = notification.object as? NSTableView, isAppsTable(table) {
            windowsTable.reloadData()
            if appsTable.selectedRow >= 1 { windowsTable.selectRowIndexes([0], byExtendingSelection: false) }
        }
        refreshDetail()
    }

    func tableView(_ tableView: NSTableView, toolTipFor cell: NSCell, rect: NSRectPointer, tableColumn: NSTableColumn?,
                   row: Int, mouseLocation: NSPoint) -> String {
        if isAppsTable(tableView), row >= 1 { return working.apps[row - 1].appID }
        return ""
    }

    // MARK: Detail panel (upstream SetFormVisibility / SetFormElementsEnableState)

    private func refreshDetail() {
        appRemoveButton.isEnabled = selectedAppIndex != nil
        windowAddButton.isEnabled = selectedAppIndex != nil
        windowRemoveButton.isEnabled = selectedAppIndex != nil && windowsTable.selectedRow >= 1

        guard let reference = currentReference else {
            detailViews.forEach { $0.isHidden = true }
            return
        }
        detailViews.forEach { $0.isHidden = false }
        let rule = working[reference]
        let isGlobal = reference == .global
        alwaysOnTopBox.isHidden = isGlobal
        alwaysOnTopHelp.isHidden = isGlobal

        enabledBox.state = rule.enabled ? .on : .off
        alwaysOnTopBox.state = rule.alwaysOnTop ? .on : .off
        separateBox.state = rule.separateBackgroundValue ? .on : .off

        let minimum = Double(OpacityMath.sliderMinimum(allowFullTransparency: allowFullTransparency))
        for slider in [foregroundSlider!, backgroundSlider!] { slider.minValue = minimum }
        foregroundSlider.integerValue = OpacityMath.sliderPosition(forAlpha: rule.foreground)
        backgroundSlider.integerValue = OpacityMath.sliderPosition(forAlpha: rule.background)
        foregroundValue.stringValue = "\(OpacityMath.percent(forAlpha: rule.foreground))%"
        backgroundValue.stringValue = "\(OpacityMath.percent(forAlpha: rule.background))%"

        foregroundSlider.isEnabled = rule.enabled
        separateBox.isEnabled = rule.enabled
        backgroundSlider.isEnabled = rule.enabled && rule.separateBackgroundValue
        for caption in sliderCaptions { caption.textColor = rule.enabled ? .labelColor : .disabledControlTextColor }
        for caption in backgroundCaptions {
            caption.textColor = backgroundSlider.isEnabled ? .labelColor : .disabledControlTextColor
        }
    }

    @objc private func detailChanged() {
        guard let reference = currentReference else { return }
        var rule = working[reference]
        rule.enabled = enabledBox.state == .on
        rule.alwaysOnTop = alwaysOnTopBox.state == .on
        rule.separateBackgroundValue = separateBox.state == .on
        working[reference] = rule
        refreshDetail()
    }

    @objc private func sliderMoved(_ sender: NSSlider) {
        guard let reference = currentReference else { return }
        var rule = working[reference]
        let alpha = OpacityMath.alpha(forSliderPosition: sender.integerValue)
        if sender === foregroundSlider { rule.foreground = alpha } else { rule.background = alpha }
        working[reference] = rule
        refreshDetail()
    }

    // MARK: Add / remove

    @objc private func addApp() {
        let sheet = AddAppSheet { [weak self] appID, name in
            guard let self else { return }
            let index = self.working.addApp(appID: appID, displayName: name)
            self.appsTable.reloadData()
            self.appsTable.selectRowIndexes([index + 1], byExtendingSelection: false)
            self.appsTable.scrollRowToVisible(index + 1)
        }
        currentSheet = sheet
        sheet.begin(on: window)
    }

    @objc private func removeApp() {
        guard let index = selectedAppIndex else { return }
        working.removeApp(at: index)
        appsTable.reloadData()
        // Reloading drops the selection. The next app takes over the row, or the one before it
        // when the last was removed; row 0 is always there.
        appsTable.selectRowIndexes([min(index + 1, working.apps.count)], byExtendingSelection: false)
        windowsTable.reloadData()
        if selectedAppIndex != nil { windowsTable.selectRowIndexes([0], byExtendingSelection: false) }
        refreshDetail()
    }

    @objc private func addWindow() {
        guard let appIndex = selectedAppIndex else { return }
        let app = working.apps[appIndex]
        let sheet = AddWindowSheet(appID: app.appID) { [weak self] kind, pattern in
            guard let self, let windowIndex = self.working.addWindow(appIndex: appIndex, kind: kind, pattern: pattern) else { return }
            self.windowsTable.reloadData()
            self.windowsTable.selectRowIndexes([windowIndex + 1], byExtendingSelection: false)
        }
        currentSheet = sheet
        sheet.begin(on: window)
    }

    @objc private func removeWindow() {
        guard let appIndex = selectedAppIndex, windowsTable.selectedRow >= 1 else { return }
        working.removeWindow(appIndex: appIndex, windowIndex: windowsTable.selectedRow - 1)
        windowsTable.reloadData()
        windowsTable.selectRowIndexes([0], byExtendingSelection: false)
        refreshDetail()
    }

    // MARK: OK / Cancel / Apply

    @objc private func apply() { onApply(working) }

    @objc private func ok() {
        onApply(working)
        window.close()
    }

    @objc private func cancel() { window.close() }

    func windowWillClose(_ notification: Notification) { onClose() }
}
