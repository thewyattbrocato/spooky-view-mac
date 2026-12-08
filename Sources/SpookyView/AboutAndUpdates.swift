// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: CAbout.cpp / IDD_ABOUTBOX and
// UpdateChecker.cpp / CUpdateAvailableDialog.cpp. Modified 2026-12-08: the
// standard macOS About panel carries the GPL notices, the original copyright,
// the modification notice and where to get the source; the update check has
// no server until AppInfo.updateCheckURL is set.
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

/// Upstream UpdateCheckerThread + CUpdateAvailableDialog.
@MainActor
final class UpdateController {
    private let skippedVersion: () -> String?
    private let skipVersion: (String) -> Void

    init(skippedVersion: @escaping () -> String?, skipVersion: @escaping (String) -> Void) {
        self.skippedVersion = skippedVersion
        self.skipVersion = skipVersion
    }

    func checkInBackground() {
        let language = Locale.preferredLanguages.first ?? "en-US"
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        guard let url = UpdateCheck.requestURL(base: AppInfo.updateCheckURL, version: AppInfo.version,
                                               language: language, arch: arch) else { return }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("SpookyViewMac/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            guard let data, (response as? HTTPURLResponse)?.statusCode == 200,
                  let update = try? UpdateCheck.parse(data) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.present(update) }
            }
        }.resume()
    }

    private func present(_ update: UpdateResponse) {
        guard UpdateCheck.shouldNotify(update, skippedVersion: skippedVersion()) else { return }
        let alert = NSAlert()
        alert.messageText = L10n.format(.updateTitle, AppInfo.name)
        alert.informativeText = update.message ?? update.version
        alert.icon = Icons.ghost
        let download = UpdateCheck.safeDownloadURL(update)
        if download != nil { alert.addButton(withTitle: L10n.string(.updateDownload)) }
        alert.addButton(withTitle: L10n.string(.updateSkipVersion))
        alert.addButton(withTitle: L10n.string(.close))
        NSApp.activate()
        let response = alert.runModal()
        let offset = download == nil ? 1 : 0
        switch response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + offset {
        case 0: if let download { NSWorkspace.shared.open(download) }
        case 1: skipVersion(update.version)
        default: break
        }
    }
}
