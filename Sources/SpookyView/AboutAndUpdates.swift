// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CAbout.cpp / IDD_ABOUTBOX and
// UpdateChecker.cpp / CUpdateAvailableDialog.cpp. Modified 2026-12-08: the
// standard macOS About panel carries the GPL notices, the original copyright,
// the modification notice and where to get the source; updates come from the
// public GitHub releases and can be installed with one click.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore

@MainActor
enum AboutPanel {
    static func show() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: AppInfo.name,
            .applicationVersion: AppInfo.version,
            .version: "",
            .applicationIcon: Icons.ghost,
            .credits: credits(),
        ])
    }

    /// The "Appropriate Legal Notices" required by GPL-3.0 section 5(d).
    static func credits() -> NSAttributedString {
        let body: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                                                   .foregroundColor: NSColor.labelColor]
        let text = NSMutableAttributedString()
        func add(_ string: String, link: URL? = nil) {
            var attributes = body
            if let link { attributes[.link] = link }
            text.append(NSAttributedString(string: string, attributes: attributes))
        }
        add(L10n.format(.aboutBasedOn, AppInfo.upstreamVersion) + "\n")
        add(L10n.string(.aboutOriginalCopyright) + "\n")
        add(AppInfo.originalProjectURL.absoluteString + "\n", link: AppInfo.originalProjectURL)
        add(L10n.string(.aboutIdea) + "\n\n")
        add(L10n.format(.aboutModified, AppInfo.modificationDate) + "\n")
        add(AppInfo.portCopyright + "\n\n")
        add(L10n.string(.aboutLicense) + " ")
        add(L10n.string(.aboutNoWarranty) + "\n")
        if let license = Bundle.main.url(forResource: "LICENSE", withExtension: nil) {
            add(L10n.string(.aboutViewLicense) + "\n", link: license)
        }
        add("\n" + L10n.string(.aboutSource) + "\n")
        if let source = AppInfo.sourceCodeURL {
            add(L10n.format(.aboutSourceURL, source.absoluteString) + "\n", link: source)
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        text.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: text.length))
        return text
    }
}

/// Background checks, the "Update to…" menu state and the one-click update.
@MainActor
final class UpdateController {
    private let coordinator: UpdateCoordinator
    private let isDisabled: () -> Bool
    private let onChange: () -> Void
    private var timer: Timer?

    private(set) var available: AvailableUpdate? { didSet { onChange() } }
    private(set) var isUpdating = false { didSet { onChange() } }

    init(store: KeyValueStore, isDisabled: @escaping () -> Bool, onChange: @escaping () -> Void) {
        let current = SemanticVersion(AppInfo.version)!
        coordinator = UpdateCoordinator(checker: UpdateChecker(client: URLSessionClient(), currentVersion: current),
                                        state: UpdateStateStore(store: store))
        self.isDisabled = isDisabled
        self.onChange = onChange
    }

    /// Checks at launch when one is due, then looks again every hour (a check only
    /// happens when a day has passed since the last one, and never while the setting is off).
    func start() {
        available = coordinator.knownUpdate()
        tick()
        let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        Task { @MainActor in
            guard let result = await coordinator.runScheduledCheck(disabled: isDisabled()) else { return }
            switch result.outcome {
            case .available(let update):
                available = update
                if result.announce { announce(update) }
            case .upToDate: available = nil
            case .failed: break  // silent in the background
            }
        }
    }

    /// "Check for Updates…"
    func checkNow() {
        Task { @MainActor in
            switch await coordinator.runManualCheck() {
            case .available(let update):
                available = update
                announce(update)
            case .upToDate:
                available = nil
                let alert = NSAlert()
                alert.messageText = L10n.string(.updateUpToDateTitle)
                alert.informativeText = L10n.format(.updateUpToDateText, AppInfo.version)
                alert.icon = Icons.ghost
                alert.addButton(withTitle: L10n.string(.ok))
                NSApp.activate()
                alert.runModal()
            case .failed:
                UI.showError(L10n.string(.updateCheckFailed))
            }
        }
    }

    /// The menu item "Update to <version>…".
    func installAvailable() {
        if let available { announce(available) }
    }

    /// Shown once per version when found in the background, and whenever the user asks.
    private func announce(_ update: AvailableUpdate) {
        guard !isUpdating else { return }
        let alert = NSAlert()
        alert.messageText = L10n.format(.updateAvailableTitle, update.version.description)
        var text = L10n.format(.updateAvailableText, AppInfo.version)
        if InstallSource.isHomebrew(exists: { FileManager.default.fileExists(atPath: $0) }) {
            text += "\n\n" + L10n.string(.updateHomebrewNote)
        }
        alert.informativeText = text
        alert.icon = Icons.ghost
        alert.addButton(withTitle: L10n.string(.updateNow))
        alert.addButton(withTitle: L10n.string(.updateLater))
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { startUpdate(update) }
    }

    private func startUpdate(_ update: AvailableUpdate) {
        guard !isUpdating else { return }  // two alerts can be open at the same time
        isUpdating = true
        Task { @MainActor in
            let updater = SelfUpdater()
            do {
                try await updater.fetchVerifiedDMG(update)
                try await Task.detached { try updater.install(update) }.value
                updater.cleanUp()
                do {
                    try updater.relaunch()
                } catch {
                    SelfUpdater.finishUpdate()
                    let alert = NSAlert()
                    alert.messageText = L10n.format(.updateRelaunchFailedTitle, update.version.description)
                    alert.informativeText = L10n.string(.updateRelaunchFailedText)
                    alert.icon = Icons.ghost
                    alert.addButton(withTitle: L10n.string(.ok))
                    NSApp.activate()
                    alert.runModal()
                    isUpdating = false
                    return
                }
                NSApp.terminate(nil)
            } catch SelfUpdater.Failure.checksum {
                updater.cleanUp()
                UI.showError(L10n.string(.updateChecksumFailed))
            } catch {
                fallback(update, updater: updater, reason: describe(error))
            }
            isUpdating = false
        }
    }

    private func describe(_ error: Error) -> String {
        if case SelfUpdater.Failure.download(let text) = error { return text }
        if case SelfUpdater.Failure.install(let text) = error { return text }
        return error.localizedDescription
    }

    /// Nothing was replaced: offer the release page and the downloaded disk image.
    private func fallback(_ update: AvailableUpdate, updater: SelfUpdater, reason: String) {
        let hasDownload = FileManager.default.fileExists(atPath: updater.downloadedDMG.path)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.string(.updateFailedTitle)
        alert.informativeText = L10n.format(.updateFailedText, reason)
        alert.icon = Icons.ghost
        alert.addButton(withTitle: L10n.string(.updateOpenReleasePage))
        if hasDownload { alert.addButton(withTitle: L10n.string(.updateShowDownload)) }
        alert.addButton(withTitle: L10n.string(.close))
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn: NSWorkspace.shared.open(update.releasePageURL)
        case .alertSecondButtonReturn where hasDownload:
            NSWorkspace.shared.activateFileViewerSelecting([updater.downloadedDMG])
            return  // keep the disk image that is now shown
        default: break
        }
        updater.cleanUp()
    }
}
