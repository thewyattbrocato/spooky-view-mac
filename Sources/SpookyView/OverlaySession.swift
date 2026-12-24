// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Replaces SetLayeredWindowAttributes / SetWindowPos(HWND_TOPMOST) from
// WindowsEnum.cpp, which have no public macOS equivalent for other apps'
// windows. Modified 2026-12-08: transparency is shown with a click-through
// overlay that draws what is behind the window on top of it.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import QuartzCore
import ScreenCaptureKit
import SpookyCore

enum ScreenGeometry {
    /// Height of the primary display (the one with the menu bar), used to flip
    /// between window-server (top-left origin) and AppKit (bottom-left) coordinates.
    static var primaryHeight: CGFloat {
        CGDisplayBounds(CGMainDisplayID()).height
    }

    static func appKitRect(fromWindowServer rect: CGRect, primaryHeight: CGFloat = primaryHeight) -> NSRect {
        NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    typealias Display = (id: CGDirectDisplayID, bounds: CGRect, scale: CGFloat)

    static func displays() -> [Display] {
        NSScreen.screens.compactMap { screen in
            displayID(of: screen).map { (id: $0, bounds: CGDisplayBounds($0), scale: screen.backingScaleFactor) }
        }
    }

    /// The display that shows most of a window (window-server coordinates); nil when none does.
    static func bestDisplay(for rect: CGRect, among displays: [Display] = displays()) -> Display? {
        func area(_ display: Display) -> CGFloat {
            let overlap = display.bounds.intersection(rect)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        return displays.max { area($0) < area($1) }.flatMap { area($0) > 0 ? $0 : nil }
    }
}

/// Borderless panel that never takes focus.
class OverlayPanel: NSPanel {
    convenience init() {
        self.init(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// AppKit moves windows down to keep them clear of the menu bar. An overlay must stay
    /// exactly on its window, also when that is full screen or was pushed up off the screen.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Content view that reports clicks (used while showing an always-on-top copy).
final class OverlayContentView: NSView {
    var onClick: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
}

/// The overlay for one target window.
///
/// See-through mode (the normal case): a click-through panel ordered directly
/// above the target shows a live capture of what is behind the target, at
/// opacity `1 − alpha`. On screen that blends to `alpha·window + (1 − alpha)·background`.
///
/// Always-on-top mode (target not focused and its rule has "Always on top"):
/// a floating panel shows the background capture with a live capture of the
/// window itself on top at opacity `alpha`. Clicking it brings the real window forward.
@MainActor
final class OverlaySession {
    let targetID: CGWindowID
    let pid: pid_t
    private(set) var frame: CGRect = .zero
    /// What the window's rule asks for.
    private(set) var effect = WindowEffect(alpha: 255, alwaysOnTop: false)
    private var alpha: UInt8 { effect.alpha }
    /// Showing the floating copy (always on top, and the window is not active).
    private(set) var pinned = false
    private(set) var dragSuspended = false

    let panel: OverlayPanel
    private let contentView = OverlayContentView()
    let backgroundLayer = CALayer()
    let windowLayer = CALayer()
    private var backgroundStream: WindowCapturing?
    private var windowStream: WindowCapturing?
    private var display: ScreenGeometry.Display?
    private var content: CaptureContent?
    /// One per stream: frames of the background must not hide that the window capture fails.
    private var backgroundRetry = RetryBackoff(first: 0.5, limit: 10)
    private var windowRetry = RetryBackoff(first: 0.5, limit: 10)
    private static let framesPerSecond = 30

    /// Called when capture needs fresh shareable content (new display, new mode).
    var needsContent: (() -> Void)?
    /// Called when the person stopped the recording from the macOS menu bar.
    var onStoppedByUser: (() -> Void)?

    typealias MakeCapture = (_ onFrame: @escaping @MainActor (IOSurface) -> Void,
                             _ onStop: @escaping @MainActor (Error?) -> Void) -> WindowCapturing

    /// The system around the overlay; replaced in tests.
    var makeCapture: MakeCapture = { CaptureStream(onFrame: $0, onStop: $1) }
    var now: () -> Date = Date.init
    var findDisplay: (CGRect) -> ScreenGeometry.Display? = { ScreenGeometry.bestDisplay(for: $0) }
    var primaryHeight: () -> CGFloat = { ScreenGeometry.primaryHeight }

    var windowNumber: CGWindowID { CGWindowID(max(panel.windowNumber, 0)) }

    init(targetID: CGWindowID, pid: pid_t, panel: OverlayPanel? = nil) {
        self.targetID = targetID
        self.pid = pid
        let panel = panel ?? OverlayPanel()
        self.panel = panel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .normal
        panel.animationBehavior = .none
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.alphaValue = 0

        contentView.wantsLayer = true
        contentView.layer = CALayer()
        contentView.layer?.masksToBounds = true
        for layer in [backgroundLayer, windowLayer] {
            layer.contentsGravity = .resize
            layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(),
                             "opacity": NSNull(), "hidden": NSNull()]
            contentView.layer?.addSublayer(layer)
        }
        windowLayer.isHidden = true
        panel.contentView = contentView
        contentView.onClick = { [weak self] in
            guard let self else { return }
            AXHelper.raise(windowID: self.targetID, pid: self.pid)
        }
    }

    // MARK: Updates from the tracking loop

    func apply(frame newFrame: CGRect, effect newEffect: WindowEffect, pinned newPinned: Bool) {
        let frameChanged = newFrame != frame
        let modeChanged = newPinned != pinned
        frame = newFrame
        effect = newEffect
        pinned = newPinned
        if frameChanged { layoutForFrame() }
        if modeChanged { applyMode() }
        applyOpacity()
        if panel.isVisible == false {
            panel.orderFront(nil)
            if !pinned { orderAboveTarget() }
        }
    }

    /// Keeps the overlay where it is while the user drags or resizes the window,
    /// so the effect is dropped instead of trailing behind; restored on mouse-up.
    func setDragSuspended(_ suspended: Bool) {
        guard suspended != dragSuspended else { return }
        dragSuspended = suspended
        applyOpacity()
    }

    func orderAboveTarget() {
        guard !pinned else { return }
        panel.order(.above, relativeTo: Int(targetID))
    }

    func close() {
        backgroundStream?.stop()
        windowStream?.stop()
        backgroundStream = nil
        windowStream = nil
        panel.orderOut(nil)
        panel.close()
    }

    // MARK: Layout

    /// A display was added, removed, moved or changed its resolution: the window can
    /// keep its frame while everything that is computed from the displays changes.
    func screensChanged() { layoutForFrame() }

    private func layoutForFrame() {
        panel.setFrame(ScreenGeometry.appKitRect(fromWindowServer: frame, primaryHeight: primaryHeight()), display: false)
        let newDisplay = findDisplay(frame)
        let displayChanged = newDisplay?.id != display?.id
        display = newDisplay
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentView.layer?.frame = contentView.bounds
        windowLayer.frame = contentView.bounds
        backgroundLayer.frame = backgroundLayerFrame()
        CATransaction.commit()
        if displayChanged {
            needsContent?()
        } else {
            backgroundStream?.update(configuration: backgroundConfiguration())
            windowStream?.update(configuration: windowConfiguration())
        }
    }

    /// Part of the window that lies on its display, in window-server coordinates.
    private var visiblePart: CGRect {
        guard let display else { return frame }
        let part = frame.intersection(display.bounds)
        return part.isNull ? frame : part
    }

    private func backgroundLayerFrame() -> CGRect {
        let part = visiblePart
        return CGRect(x: part.minX - frame.minX, y: frame.maxY - part.maxY, width: part.width, height: part.height)
    }

    private func backgroundConfiguration() -> SCStreamConfiguration {
        let part = visiblePart
        let scale = display?.scale ?? 2
        let origin = display?.bounds.origin ?? .zero
        let source = part.offsetBy(dx: -origin.x, dy: -origin.y)
        return CaptureStream.configuration(width: Int(part.width * scale), height: Int(part.height * scale),
                                           sourceRect: source, framesPerSecond: Self.framesPerSecond)
    }

    private func windowConfiguration() -> SCStreamConfiguration {
        let scale = display?.scale ?? 2
        let config = CaptureStream.configuration(width: Int(frame.width * scale), height: Int(frame.height * scale),
                                                 sourceRect: nil, framesPerSecond: Self.framesPerSecond)
        config.ignoreShadowsSingleWindow = true
        return config
    }

    private func applyMode() {
        if pinned {
            panel.level = .floating
            windowLayer.isHidden = false
            // Start at once from the content seen last, if the window is in it.
            if let content, content.hasWindow(targetID) {
                startWindowStream(content: content)
            } else {
                needsContent?()
            }
        } else {
            panel.level = .normal
            windowLayer.isHidden = true
            windowLayer.contents = nil
            windowStream?.stop()
            windowStream = nil
            orderAboveTarget()
        }
    }

    private func applyOpacity() {
        // Without a picture of the window the copy would hide it behind the background and
        // still take its clicks: show nothing until there is one.
        let showsCopy = pinned && windowLayer.contents != nil
        if panel.ignoresMouseEvents == showsCopy { panel.ignoresMouseEvents = !showsCopy }
        if dragSuspended || (pinned && !showsCopy) {
            panel.alphaValue = 0
            return
        }
        if pinned {
            panel.alphaValue = 1
            windowLayer.opacity = Float(alpha) / 255
        } else {
            panel.alphaValue = CGFloat(OpacityMath.overlayOpacity(forAlpha: alpha))
        }
    }

    // MARK: Capture

    /// A stream is missing and it is time to try (again) to start it.
    func wantsCapture(at now: Date) -> Bool {
        (backgroundStream == nil && backgroundRetry.isDue(at: now))
            || (pinned && windowStream == nil && windowRetry.isDue(at: now))
    }

    /// Nothing could be captured; `wantsCapture` asks again later, less and less often.
    func captureFailed(at now: Date) {
        if backgroundStream == nil { backgroundRetry.failed(at: now) }
        if pinned && windowStream == nil { windowRetry.failed(at: now) }
    }

    /// The reason for earlier failures may be gone (for example after waking up).
    func retryCaptureNow() {
        backgroundRetry.reset()
        windowRetry.reset()
    }

    /// A frame arrived, so capturing works.
    func received(_ surface: IOSurface, background: Bool) {
        if background {
            backgroundLayer.contents = surface
            backgroundRetry.reset()
        } else {
            let isFirst = windowLayer.contents == nil
            windowLayer.contents = surface
            windowRetry.reset()
            if isFirst { applyOpacity() }
        }
    }

    /// (Re)starts capture with fresh shareable content. `ownWindowIDs` are all
    /// overlay panels, which must never appear in any capture. Returns false when the
    /// window's display is not in the content (yet).
    @discardableResult
    func configureCapture(content: CaptureContent, ownWindowIDs: Set<CGWindowID>) -> Bool {
        self.content = content
        guard let display else {
            captureFailed(at: now())
            return true  // `needsContent` follows when it is on a display again
        }
        guard let filter = content.displayFilter(display.id, excluding: ownWindowIDs.union([targetID])) else {
            captureFailed(at: now())
            return false
        }
        if let stream = backgroundStream {
            stream.update(filter: filter)
            stream.update(configuration: backgroundConfiguration())
        } else {
            let stream = makeCapture(
                { [weak self] surface in self?.received(surface, background: true) },
                { [weak self] error in self?.captureStopped(background: true, error: error) })
            backgroundStream = stream
            stream.start(filter: filter, configuration: backgroundConfiguration())
        }
        windowStream?.update(configuration: windowConfiguration())
        if pinned { startWindowStream(content: content) }
        return true
    }

    private func startWindowStream(content: CaptureContent) {
        guard windowStream == nil else { return }
        guard let filter = content.windowFilter(targetID) else {
            windowRetry.failed(at: now())
            return
        }
        let stream = makeCapture(
            { [weak self] surface in self?.received(surface, background: false) },
            { [weak self] error in self?.captureStopped(background: false, error: error) })
        windowStream = stream
        stream.start(filter: filter, configuration: windowConfiguration())
    }

    private func captureStopped(background: Bool, error: Error?) {
        if background {
            backgroundStream = nil
            backgroundLayer.contents = nil
            backgroundRetry.failed(at: now())
        } else {
            windowStream = nil
            windowLayer.contents = nil
            windowRetry.failed(at: now())
            applyOpacity()
        }
        if CaptureStopReason(error) == .user { onStoppedByUser?() }
    }
}
