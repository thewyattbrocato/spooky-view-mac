// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later
//
// Facts that README.md states about the code, checked against the code, so the
// README does not need to repeat them and cannot drift from them.

import Foundation
import Testing
@testable import SpookyCore

@Suite struct DocsConsistencyTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func read(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func readmeListsEveryDefaultShortcut() throws {
        let readme = try Self.read("README.md")
        let spaced = readme.replacingOccurrences(of: " / ", with: "\n")
        for action in HotkeyAction.allCases {
            let key = action.defaultKey.symbol
            #expect(spaced.contains(HotkeyLogic.modifierSymbols + key), "README does not list \(HotkeyLogic.shortcutText(action))")
        }
    }

    @Test func readmeVersionMatchesAppInfo() throws {
        let readme = try Self.read("README.md")
        #expect(readme.contains("SpookyView-\(AppInfo.version).dmg"))
    }

    @Test func minimumMacOSAgreesAcrossPackageReadmeAndCask() throws {
        #expect(try Self.read("Package.swift").contains(".macOS(.v14)"))
        #expect(try Self.read("README.md").contains("macOS 14"))
        #expect(try Self.read("packaging/homebrew/spooky-view.rb").contains(">= :sonoma"))
    }

    @Test func documentedDefaultsHold() {
        #expect(!Settings().enableHotkeys)                    // "Hotkeys: off by default"
        #expect(OpacityMath.sliderMinimum(allowFullTransparency: false) == 10)   // "10–100 %"
        #expect(OpacityMath.sliderMinimum(allowFullTransparency: true) == 0)     // "Full transparency is an opt-in setting"
        #expect(AppInfo.updateCheckURL == nil)                // "no request is made until a URL is set"
    }

    @Test func relativeLinksInMarkdownPointAtFiles() throws {
        let fm = FileManager.default
        let docs = ["README.md"]
        let link = try Regex(#"\]\((?!https?:|#)([^)#\s]+)"#)
        for doc in docs {
            let text = try Self.read(doc)
            let base = Self.root.appendingPathComponent(doc).deletingLastPathComponent()
            for m in text.matches(of: link) {
                let target = String(m.output[1].substring ?? "")
                #expect(fm.fileExists(atPath: base.appendingPathComponent(target).path), "\(doc) links to missing \(target)")
            }
        }
    }

    @Test func everySourceFileCarriesAnSPDXLine() throws {
        let fm = FileManager.default
        for dir in ["Sources", "Tests", "scripts"] {
            let url = Self.root.appendingPathComponent(dir)
            let files = fm.enumerator(at: url, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }
                .filter { ["swift", "sh"].contains($0.pathExtension) }
            #expect(!files.isEmpty)
            for f in files {
                let head = try String(contentsOf: f, encoding: .utf8).prefix(1200)
                #expect(head.contains("SPDX-License-Identifier: GPL-3.0-or-later"), "\(f.lastPathComponent) lacks an SPDX line")
            }
        }
    }
}
