// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Carbon.HIToolbox
import SpookyCore
import Testing
@testable import SpookyView

@MainActor @Suite struct ShortcutTests {
    private struct Shortcut: Hashable {
        let modifiers: Int, key: Int
        init(_ modifiers: Int, _ key: Int) { self.modifiers = modifiers; self.key = key }
    }

    /// Both sets of defaults that Rectangle offers, and its Todo mode (as of December 2026).
    private static let rectangle: Set<Shortcut> = {
        let ctrlAlt = controlKey | optionKey, cmdAlt = cmdKey | optionKey
        let halves = [kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow]
        let recommended = halves + [
            kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_U, kVK_ANSI_I, kVK_Return, kVK_ANSI_Equal, kVK_ANSI_Minus, kVK_ANSI_C,
            kVK_Delete, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_T, kVK_ANSI_G, kVK_ANSI_R, kVK_ANSI_B, kVK_ANSI_N,
        ]
        var all = Set(recommended.map { Shortcut(ctrlAlt, $0) })
        all.formUnion((halves + [kVK_ANSI_F, kVK_ANSI_C]).map { Shortcut(cmdAlt, $0) })
        all.formUnion([kVK_UpArrow, kVK_LeftArrow, kVK_RightArrow].map { Shortcut(ctrlAlt | shiftKey, $0) })
        for arrow in [kVK_LeftArrow, kVK_RightArrow] {
            all.formUnion([ctrlAlt | cmdKey, controlKey | cmdKey, controlKey | cmdKey | shiftKey].map { Shortcut($0, arrow) })
        }
        return all
    }()

    /// What macOS itself has on Control+Option+Command: contrast and inverted colours.
    private static let system = Set([kVK_ANSI_Period, kVK_ANSI_Comma, kVK_ANSI_8]
        .map { Shortcut(controlKey | optionKey | cmdKey, $0) })

    @Test(arguments: HotkeyAction.allCases) func theDefaultIsNotTakenByRectangleOrMacOS(_ action: HotkeyAction) {
        let shortcut = Shortcut(Int(HotkeyManager.modifiers), Int(action.defaultKey.keyCode))
        #expect(!Self.rectangle.contains(shortcut), "\(HotkeyLogic.shortcutText(action))")
        #expect(!Self.system.contains(shortcut), "\(HotkeyLogic.shortcutText(action))")
    }

    /// What Settings and the README show is what gets registered.
    @Test func theShownShortcutIsTheRegisteredOne() {
        let symbols: [(Character, Int)] = [("⌃", controlKey), ("⌥", optionKey), ("⇧", shiftKey), ("⌘", cmdKey)]
        let shown = symbols.filter { HotkeyLogic.modifierSymbols.contains($0.0) }.reduce(0) { $0 | $1.1 }
        #expect(shown == Int(HotkeyManager.modifiers))
        let keys = ["T": kVK_ANSI_T, "B": kVK_ANSI_B, "V": kVK_ANSI_V, "N": kVK_ANSI_N, "↑": kVK_UpArrow,
                    "↓": kVK_DownArrow, "=": kVK_ANSI_Equal]
        for action in HotkeyAction.allCases { #expect(keys[action.defaultKey.symbol] == Int(action.defaultKey.keyCode)) }
    }
}
