// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ScreenCaptureKit
import SpookyCore
import Testing
@testable import SpookyView

/// Which part of which display is captured, and where in the overlay it is drawn.
/// Displays and windows are measured from the top left, panels and layers from the bottom left.
@MainActor @Suite struct GeometryTests {
    private let mac = PretendMac()
    private let left: ScreenGeometry.Display = (id: 2, bounds: CGRect(x: -1200, y: 200, width: 1200, height: 800), scale: 1)

    private func show(_ frame: CGRect, alwaysOnTop: Bool = false) {
        mac.arrangement.append(left)
        mac.displays = [1, 2]
        mac.add(1, alwaysOnTop: alwaysOnTop)
        mac.place(frame)
        mac.run(1)
    }
    private var session: OverlaySession { mac.sessions[0] }
    private var background: SCStreamConfiguration { mac.captures[0].configuration }

    @Test func aWindowOnTheMainDisplay() {
        show(CGRect(x: 100, y: 50, width: 300, height: 200))
        #expect(background.sourceRect == CGRect(x: 100, y: 50, width: 300, height: 200))
        #expect(background.width == 600 && background.height == 400)
        #expect(session.panel.frame == NSRect(x: 100, y: 750, width: 300, height: 200))
        #expect(session.backgroundLayer.frame == CGRect(x: 0, y: 0, width: 300, height: 200))
    }

    @Test func aWindowOnADisplayToTheLeftAndLower() {
        show(CGRect(x: -1000, y: 300, width: 400, height: 300))
        #expect(background.sourceRect == CGRect(x: 200, y: 100, width: 400, height: 300))
        #expect(background.width == 400 && background.height == 300)
        #expect(session.panel.frame == NSRect(x: -1000, y: 400, width: 400, height: 300))
    }

    /// Only the visible part is captured, and it is drawn where it belongs, not stretched.
    @Test func aWindowPartlyOffTheScreen() {
        show(CGRect(x: 1400, y: 100, width: 300, height: 200))
        #expect(background.sourceRect == CGRect(x: 1400, y: 100, width: 100, height: 200))
        #expect(session.backgroundLayer.frame == CGRect(x: 0, y: 0, width: 100, height: 200))

        mac.place(CGRect(x: 100, y: 900, width: 300, height: 200))   // over the bottom edge
        mac.run(0.1)
        #expect(background.sourceRect == CGRect(x: 100, y: 900, width: 300, height: 100))
        #expect(session.backgroundLayer.frame == CGRect(x: 0, y: 100, width: 300, height: 100))

        mac.place(CGRect(x: 100, y: -40, width: 300, height: 200))   // over the top edge
        mac.run(0.1)
        #expect(background.sourceRect == CGRect(x: 100, y: 0, width: 300, height: 160))
        #expect(session.backgroundLayer.frame == CGRect(x: 0, y: 0, width: 300, height: 160))
    }

    @Test func aWindowAcrossTwoDisplaysUsesTheOneThatShowsMost() {
        show(CGRect(x: -100, y: 300, width: 400, height: 200))
        #expect(background.sourceRect == CGRect(x: 0, y: 300, width: 300, height: 200))
        #expect(session.backgroundLayer.frame == CGRect(x: 100, y: 0, width: 300, height: 200))
        mac.place(CGRect(x: -300, y: 300, width: 400, height: 200))
        mac.run(1)
        #expect(background.sourceRect == CGRect(x: 900, y: 100, width: 300, height: 200))
        #expect(session.backgroundLayer.frame == CGRect(x: 0, y: 0, width: 300, height: 200))
        #expect(mac.captures.count == 1)
    }

    @Test func aChangedResolutionIsTakenOverWhileTheWindowStaysPut() {
        show(CGRect(x: 100, y: 50, width: 300, height: 200))
        mac.arrangement[0].scale = 1
        mac.arrangement[0].bounds.size.height = 800
        session.screensChanged()
        #expect(background.width == 300 && background.height == 200)
        #expect(session.panel.frame.minY == 550)
    }

    @Test func aDisplayThatIsUnpluggedHandsItsWindowOver() {
        show(CGRect(x: -1000, y: 300, width: 400, height: 300))
        mac.arrangement.removeLast()
        mac.displays = [1]
        session.screensChanged()                                     // before macOS moves the window
        mac.run(1)
        mac.place(CGRect(x: 0, y: 300, width: 400, height: 300))
        mac.run(31)
        #expect(mac.running == 1)
        #expect(mac.captures.last!.configuration.sourceRect == CGRect(x: 0, y: 300, width: 400, height: 300))
        #expect(mac.captures.last!.configuration.width == 800)
    }

    @Test func theFloatingCopyShowsTheWholeWindow() {
        mac.front = 99
        show(CGRect(x: 1400, y: 100, width: 300, height: 200), alwaysOnTop: true)
        #expect(mac.captures.count == 2)
        let copy = mac.captures[1].configuration!
        #expect(copy.width == 600 && copy.height == 400)
        #expect(session.windowLayer.frame == CGRect(x: 0, y: 0, width: 300, height: 200))
        #expect(!session.windowLayer.isHidden)
    }

    @Test func theFloatingCopyTakesOverTheScaleOfAnotherDisplay() {
        mac.front = 99
        show(CGRect(x: 100, y: 300, width: 400, height: 300), alwaysOnTop: true)
        #expect(mac.captures[1].configuration.width == 800 && mac.captures[1].configuration.height == 600)
        mac.place(CGRect(x: -1000, y: 300, width: 400, height: 300))
        mac.run(1)
        #expect(mac.captures.count == 2)
        #expect(mac.captures[1].configuration.width == 400 && mac.captures[1].configuration.height == 300)
    }

    @Test func noDisplayShowsAWindowOutsideAllOfThem() {
        #expect(ScreenGeometry.bestDisplay(for: CGRect(x: 5000, y: 0, width: 100, height: 100), among: mac.arrangement) == nil)
        #expect(ScreenGeometry.bestDisplay(for: CGRect(x: 0, y: 0, width: 100, height: 100), among: []) == nil)
    }
}
