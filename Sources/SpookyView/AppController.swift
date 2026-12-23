// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: AppMain.cpp (startup and exit
// sequence, single instance), CMainWindow.cpp (menu commands, pause, hotkey
// dispatch) and CNotifyIcon.cpp (tray icon and tooltip). Modified 2026-12-08:
// an NSStatusItem in the menu bar replaces the notification-area icon.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ServiceManagement
import SpookyCore

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private let store: SettingsStore
    /// Live settings, including hotkey changes that are not auto-saved.
    private(set) var settings = Settings()
    /// What is on disk (upstream saves app flags separately from the rules).
    private var persisted = Settings()
    private(set) var isPaused = false

    /// Tests set these themselves, without a menu bar item, hotkeys or windows on the screen.
    var engine: TransparencyEngine! {
        didSet { engine.onStoppedByUser = { [weak self] in self?.pauseAfterUserStoppedRecording() } }
    }
    private var hotkeys: HotkeyManager!
    var updates: UpdateController!
    private var statusItem: NSStatusItem?
    private var pauseItem: NSMenuItem!
    private var permissionsItem: NSMenuItem!
    private var permissionsSeparator: NSMenuItem!
    private var updateItem: NSMenuItem!
    private var updateSeparator: NSMenuItem!

    private var setupController: SetupWindowController?
    private var settingsController: SettingsWindowController?
    private var welcomeController: WelcomeWindowController?

    private var showSetupNotification: Notification.Name {
        Notification.Name((Bundle.main.bundleIdentifier ?? "SpookyView") + ".show-setup")
    }

    init(store: KeyValueStore = UserDefaults.standard) { self.store = SettingsStore(store: store) }

    // MARK: Startup (upstream AppMain.cpp)

    func applicationDidFinishLaunching(_ notification: Notification) {
        let selfTestOutput = SelfTest.outputDirectory
        if selfTestOutput == nil, handOffToRunningInstance() { return }
        L10n.language = .preferred()
        AXHelper.limitWaiting()

        let (loaded, result) = store.load()
        settings = loaded
        persisted = loaded

        buildMainMenu()
        buildStatusItem()
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissionsItem() }
        }

        engine = TransparencyEngine { [weak self] in self?.settings ?? Settings() }
        hotkeys = HotkeyManager { [weak self] action in self?.handleHotkey(action) }
        updates = UpdateController(store: UserDefaults.standard,
                                   isDisabled: { [weak self] in self?.settings.disableUpdateCheck ?? true },
                                   onChange: { [weak self] in self?.refreshUpdateItem() })
        refreshUpdateItem()

        if let selfTestOutput {
            runSelfTest(output: selfTestOutput)
            return
        }

        if settings.enableHotkeys { hotkeys.register() }
        engine.start()

        DistributedNotificationCenter.default().addObserver(
            forName: showSetupNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.openSetup() }
            }

        if result == .corrupt { UI.showError(L10n.string(.errorCorruptSettings)) }
        // After a one-click update the new build may have lost its permissions (the app is only
        // ad-hoc signed), so show the welcome window with the Repair button when one is missing.
        let updatedFrom = PostUpdateLogic.updatedFrom(arguments: CommandLine.arguments)
        // Also without the argument: the new version may have been opened by hand.
        SelfUpdater.finishUpdate()
        let permissionGuidance = PostUpdateLogic.shouldShowPermissionGuidance(
            updatedFrom: updatedFrom, allPermissionsGranted: Permissions.allGranted)
        if !settings.skipWelcome || permissionGuidance { openWelcome() }
        updates.start()
    }

    /// Single instance: a second launch asks the first to open Setup, then quits.
    private func handOffToRunningInstance() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != getpid() }
        guard !others.isEmpty else { return false }
        DistributedNotificationCenter.default().postNotificationName(
            showSetupNotification, object: nil, userInfo: nil, deliverImmediately: true)
        NSApp.terminate(nil)
        return true
    }

    /// Opening the app again (Finder, Spotlight, Dock) opens Setup, like upstream.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSetup()
        return false
    }

    /// On exit: unregister hotkeys and restore every window (upstream AppMain.cpp).
    func applicationWillTerminate(_ notification: Notification) {
        hotkeys?.unregister()
        engine?.stop()
    }

    /// Opens every window, renders them, prints diagnostics and quits (no saving).
    private func runSelfTest(output: URL) {
        // Offscreen renders do not include the window background; use the light
        // appearance so text is readable on the white render background.
        NSApp.appearance = NSAppearance(named: .aqua)
        openSetup()
        setupController?.selectApp(row: 0)
        openSettings()
        openWelcome()
        let addApp = AddAppSheet { _, _ in }
        let addWindow = AddWindowSheet(appID: "com.apple.finder") { _, _ in }
        menuNeedsUpdate(statusItem!.menu!)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            MainActor.assumeIsolated {
                var windows: [(String, NSWindow)] = []
                if let w = self.setupController?.window { windows.append(("setup", w)) }
                if let w = self.settingsController?.window { windows.append(("settings", w)) }
                if let w = self.welcomeController?.window { windows.append(("welcome", w)) }
                windows.append(("add-app", addApp.window))
                windows.append(("add-window", addWindow.window))
                SelfTest.run(statusItem: self.statusItem!, windows: windows, output: output)
                exit(0)
            }
        }
    }

    // MARK: Menu bar item (upstream CNotifyIcon + context menu)

    private func buildStatusItem() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Icons.menuBarGhost
        statusItem.button?.toolTip = AppInfo.name
        statusItem.button?.setAccessibilityLabel(AppInfo.name)
        statusItem.menu = makeMenu()
        self.statusItem = statusItem
        refreshUpdateItem()
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        permissionsItem = NSMenuItem(title: L10n.string(.menuPermissions), action: #selector(openWelcome), keyEquivalent: "")
        permissionsSeparator = .separator()
        updateItem = NSMenuItem(title: "", action: #selector(installUpdate), keyEquivalent: "")
        updateSeparator = .separator()
        let open = NSMenuItem(title: L10n.string(.menuOpen), action: #selector(openSetup), keyEquivalent: "")
        open.attributedTitle = NSAttributedString(string: L10n.string(.menuOpen),
                                                  attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
        let settingsItem = NSMenuItem(title: L10n.string(.menuSettings), action: #selector(openSettings), keyEquivalent: ",")
        let intro = NSMenuItem(title: L10n.string(.menuIntroduction), action: #selector(openWelcome), keyEquivalent: "")
        let about = NSMenuItem(title: L10n.format(.menuAbout, AppInfo.name), action: #selector(showAbout), keyEquivalent: "")
        let checkUpdates = NSMenuItem(title: L10n.string(.menuCheckForUpdates), action: #selector(checkForUpdates), keyEquivalent: "")
        pauseItem = NSMenuItem(title: L10n.string(.menuPause), action: #selector(togglePause), keyEquivalent: "")
        let quit = NSMenuItem(title: L10n.format(.menuQuit, AppInfo.name), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in [updateItem!, updateSeparator!, permissionsItem!, permissionsSeparator!, open, settingsItem, intro, about, checkUpdates, .separator(), pauseItem!, .separator(), quit] {
            if item.action != nil && item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
            menu.addItem(item)
        }
        return menu
    }

    /// "Update to <version>…" sits at the top of the menu while a newer version is known.
    private func refreshUpdateItem() {
        guard let updateItem, let updates else { return }
        let version = updates.available?.version.description
        let show = version != nil
        updateItem.isHidden = !show
        updateSeparator.isHidden = !show
        updateItem.title = updates.isUpdating ? L10n.string(.menuUpdating)
            : L10n.format(.menuUpdateTo, version ?? "")
    }

    /// The menu enables its items itself, so a plain `isEnabled` would be overwritten.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem === updateItem ? !updates.isUpdating : true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshPermissionsItem()
        pauseItem.state = isPaused ? .on : .off
    }

    private func refreshPermissionsItem() {
        let show = PermissionLogic.showPermissionsMenuItem(screenRecordingGranted: Permissions.screenRecordingGranted,
                                                           accessibilityGranted: Permissions.accessibilityGranted)
        permissionsItem.isHidden = !show
        permissionsSeparator.isHidden = !show
    }

    /// Edit and Window menus so copy/paste and ⌘W work in the app's windows.
    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L10n.format(.menuQuit, AppInfo.name), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }

    // MARK: Commands (upstream CMainWindow::OnCommand)

    @objc func openSetup() {
        if let setupController { setupController.show(); return }
        let controller = SetupWindowController(
            settings: settings,
            onApply: { [weak self] newSettings in
                guard let self else { return }
                self.settings.global = newSettings.global
                self.settings.apps = newSettings.apps
                self.saveAll()
                self.engine.refresh()
            },
            onClose: { [weak self] in self?.setupController = nil })
        setupController = controller
        controller.show()
    }

    @objc func openSettings() {
        (settingsController ?? makeSettings()).show()
    }

    func makeSettings() -> SettingsWindowController {
        let preferences = AppPreferences(
            launchAtLogin: LoginItem.isEnabled, disableUpdateCheck: settings.disableUpdateCheck,
            skipWelcome: settings.skipWelcome, allowFullTransparency: settings.allowFullTransparency,
            enableHotkeys: settings.enableHotkeys, disableHotkeyAutosave: settings.disableHotkeyAutosave,
            restoreOnPause: settings.restoreOnPause)
        let controller = SettingsWindowController(
            preferences: preferences,
            onOK: { [weak self] p in self?.applyPreferences(p) },
            onClose: { [weak self] in self?.settingsController = nil })
        settingsController = controller
        return controller
    }

    private func applyPreferences(_ p: AppPreferences) {
        if p.launchAtLogin != LoginItem.isEnabled {
            do {
                if try LoginItem.set(p.launchAtLogin) == .needsApproval {
                    UI.showError(L10n.format(.errorLoginItemApproval, AppInfo.name))
                    SMAppService.openSystemSettingsLoginItems()
                }
            } catch {
                UI.showError(L10n.format(.errorLoginItem, error.localizedDescription))
            }
        }
        settings.disableUpdateCheck = p.disableUpdateCheck
        // Only a change: the box in the Welcome window is saved when that closes, and may have
        // been ticked since this window opened.
        if p.skipWelcome != settings.skipWelcome { welcomeController?.setSkipWelcome(p.skipWelcome) }
        settings.skipWelcome = p.skipWelcome
        settings.allowFullTransparency = p.allowFullTransparency
        settings.disableHotkeyAutosave = p.disableHotkeyAutosave
        settings.restoreOnPause = p.restoreOnPause
        if p.enableHotkeys != settings.enableHotkeys {
            settings.enableHotkeys = p.enableHotkeys
            if p.enableHotkeys { hotkeys.register() } else { hotkeys.unregister() }
        }
        setupController?.setAllowFullTransparency(p.allowFullTransparency)
        saveFlags()
    }

    @objc func openWelcome() {
        (welcomeController ?? makeWelcome()).show()
    }

    func makeWelcome() -> WelcomeWindowController {
        let controller = WelcomeWindowController(
            skipWelcome: settings.skipWelcome,
            onSetupApps: { [weak self] in self?.openSetup() },
            onOpenSettings: { [weak self] in self?.openSettings() },
            onClose: { [weak self] skip in
                guard let self else { return }
                self.welcomeController = nil
                if skip != self.settings.skipWelcome {
                    self.settings.skipWelcome = skip
                    self.settingsController?.setSkipWelcome(skip)
                    self.saveFlags()
                }
            })
        welcomeController = controller
        return controller
    }

    @objc func showAbout() { AboutPanel.show() }
    @objc func installUpdate() { updates.installAvailable() }
    @objc func checkForUpdates() { updates.checkNow() }

    @objc func togglePause() { setPaused(!isPaused, restoreWindows: settings.restoreOnPause) }

    /// "Stop" in the macOS recording menu means stop: do not start recording again until
    /// the person ends the pause. Overlays without a live picture are of no use, so all
    /// windows go back to normal.
    private func pauseAfterUserStoppedRecording() {
        if !isPaused { setPaused(true, restoreWindows: true) } else { engine.restoreAll() }
    }

    private func setPaused(_ paused: Bool, restoreWindows: Bool) {
        isPaused = paused
        engine.setPaused(paused, restoreWindows: restoreWindows)
        pauseItem?.state = isPaused ? .on : .off
        statusItem?.button?.appearsDisabled = isPaused
        statusItem?.button?.toolTip = isPaused ? L10n.format(.tooltipPaused, AppInfo.name) : AppInfo.name
    }

    // MARK: Hotkeys (upstream WindowsEnum::*ActiveWindow)

    private func handleHotkey(_ action: HotkeyAction) {
        guard let focused = FocusedWindowLocator.current() else {
            NSSound.beep()
            return
        }
        let reference = HotkeyLogic.apply(action, to: &settings, window: focused.identity, appDisplayName: focused.appName)
        if !settings.disableHotkeyAutosave { saveAll() }
        setupController?.mirrorHotkey(action, from: settings, reference, window: focused.identity, appName: focused.appName)
        // While paused the change is stored but not applied (the engine is frozen).
        engine.refresh()
    }

    // MARK: Saving

    private func saveAll() {
        persisted = settings
        write(persisted)
    }

    /// Saves only the app-wide flags, leaving unsaved hotkey rule changes out.
    private func saveFlags() {
        persisted.disableUpdateCheck = settings.disableUpdateCheck
        persisted.skipWelcome = settings.skipWelcome
        persisted.enableHotkeys = settings.enableHotkeys
        persisted.allowFullTransparency = settings.allowFullTransparency
        persisted.disableHotkeyAutosave = settings.disableHotkeyAutosave
        persisted.restoreOnPause = settings.restoreOnPause
        write(persisted)
    }

    private func write(_ value: Settings) {
        do { try store.save(value) } catch { UI.showError(L10n.string(.errorSaveSettings)) }
    }
}
