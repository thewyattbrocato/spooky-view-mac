// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import ScreenCaptureKit
import SpookyCore
@testable import SpookyView

/// A real overlay panel that is never put on the screen.
final class HiddenPanel: OverlayPanel {
    private(set) var isOrderedIn = false
    override var isVisible: Bool { isOrderedIn }
    override func orderFront(_ sender: Any?) { isOrderedIn = true }
    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) { isOrderedIn = place != .out }
    override func orderOut(_ sender: Any?) { isOrderedIn = false }
}

/// One capture of the overlay code, answered by the test.
@MainActor final class FakeCapture: WindowCapturing {
    let onFrame: @MainActor (IOSurface) -> Void
    let onStop: @MainActor (Error?) -> Void
    nonisolated(unsafe) var isRunning = false
    nonisolated(unsafe) private(set) var configuration: SCStreamConfiguration!
    init(onFrame: @escaping @MainActor (IOSurface) -> Void, onStop: @escaping @MainActor (Error?) -> Void) {
        self.onFrame = onFrame
        self.onStop = onStop
    }
    nonisolated func start(filter: SCContentFilter, configuration: SCStreamConfiguration) {
        isRunning = true
        self.configuration = configuration
    }
    nonisolated func update(filter: SCContentFilter) {}
    nonisolated func update(configuration: SCStreamConfiguration) { self.configuration = configuration }
    nonisolated func stop() { isRunning = false }

    func sendFrame() { onFrame(IOSurface(properties: [.width: 2, .height: 2, .bytesPerElement: 4])!) }
    func fail(_ code: Int = SCStreamError.Code.internalError.rawValue) {
        isRunning = false
        onStop(NSError(domain: SCStreamErrorDomain, code: code))
    }
}

struct FakeContent: CaptureContent {
    var displays: Set<CGDirectDisplayID> = [1]
    var windows: Set<CGWindowID>
    func hasWindow(_ id: CGWindowID) -> Bool { windows.contains(id) }
    func displayFilter(_ id: CGDirectDisplayID, excluding: Set<CGWindowID>) -> SCContentFilter? {
        displays.contains(id) ? SCContentFilter() : nil
    }
    func windowFilter(_ id: CGWindowID) -> SCContentFilter? { windows.contains(id) ? SCContentFilter() : nil }
}

/// The real engine and overlays on a pretend Mac: windows, clock and capture are the test's.
@MainActor final class PretendMac {
    var now = Date(timeIntervalSince1970: 1_000_000)
    var windows: [WindowEntry] = []
    var front: pid_t? = 1
    var mouseDown = false
    var granted = true
    /// The display is there and the screen is unlocked.
    var canCapture = true
    var displays: Set<CGDirectDisplayID> = [1]
    /// Where the displays are, in window-server coordinates; the first is the main one.
    var arrangement: [ScreenGeometry.Display] = [(id: 1, bounds: CGRect(x: 0, y: 0, width: 1500, height: 1000), scale: 2)]
    /// When set, answers wait until the test takes them.
    var holdsAnswers = false
    var heldAnswers: [() -> Void] = []
    var settings = Settings()

    private(set) var captures: [FakeCapture] = []
    private(set) var sessions: [OverlaySession] = []
    private(set) var loads: [Date] = []
    private(set) var windowReads = 0
    private(set) var engine: TransparencyEngine!

    init() {
        var system = EngineEnvironment()
        system.now = { [unowned self] in now }
        system.screenRecordingGranted = { [unowned self] in granted }
        system.windows = { [unowned self] in windowReads += 1; return windows }
        system.frontmostPID = { [unowned self] in front }
        system.mouseDown = { [unowned self] in mouseDown }
        system.identity = { AppIdentity(appID: "app\($0)", name: "App \($0)") }
        system.subroles = { _ in [:] }
        system.loadContent = { [unowned self] answer in
            loads.append(now)
            let reply = { [unowned self] in
                answer(canCapture ? FakeContent(displays: displays, windows: Set(windows.map(\.id))) : nil)
            }
            if holdsAnswers { heldAnswers.append(reply) } else { reply() }
        }
        system.makeSession = { [unowned self] window in
            let session = OverlaySession(targetID: window.id, pid: window.pid, panel: HiddenPanel())
            session.now = { [unowned self] in now }
            session.primaryHeight = { [unowned self] in arrangement[0].bounds.height }
            session.findDisplay = { [unowned self] in ScreenGeometry.bestDisplay(for: $0, among: arrangement) }
            session.makeCapture = { [unowned self] onFrame, onStop in
                let capture = FakeCapture(onFrame: onFrame, onStop: onStop)
                captures.append(capture)
                return capture
            }
            sessions.append(session)
            return session
        }
        engine = TransparencyEngine(system: system) { [unowned self] in settings }
    }

    var running: Int { captures.filter(\.isRunning).count }

    /// Adds an app with one window and a rule for it. The process id doubles as window id.
    func add(_ pid: pid_t, alpha: UInt8 = 128, alwaysOnTop: Bool = false, x: CGFloat = 100) {
        windows.append(WindowEntry(id: CGWindowID(pid), pid: pid, frame: CGRect(x: x, y: 100, width: 300, height: 200),
                                   title: nil, layer: 0, alpha: 1))
        let index = settings.addApp(appID: "app\(pid)")
        settings.apps[index].settings = ModificationSettings(enabled: true, alwaysOnTop: alwaysOnTop, foreground: alpha)
    }

    /// Moves or resizes the first window.
    func place(_ frame: CGRect) {
        let w = windows[0]
        windows[0] = WindowEntry(id: w.id, pid: w.pid, frame: frame, title: nil, layer: 0, alpha: 1)
    }

    /// Lets the 10 Hz loop run for a while; `each` runs after every step.
    func run(_ seconds: Double, each: () -> Void = {}) {
        for _ in 0..<Int((seconds * 10).rounded()) {
            now.addTimeInterval(0.1)
            engine.tick()
            each()
        }
    }
}
