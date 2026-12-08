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

    static func appKitRect(fromWindowServer rect: CGRect) -> NSRect {
        NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func displayID(of screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// The display that shows most of a window (window-server coordinates).
    static func bestDisplay(for rect: CGRect) -> (id: CGDirectDisplayID, bounds: CGRect, scale: CGFloat)? {
        var best: (CGDirectDisplayID, CGRect, CGFloat)?
        var bestArea: CGFloat = 0
        for screen in NSScreen.screens {
            guard let id = displayID(of: screen) else { continue }
            let bounds = CGDisplayBounds(id)
            let overlap = bounds.intersection(rect)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > bestArea {
                bestArea = area
                best = (id, bounds, screen.backingScaleFactor)
            }
        }
        return best.map { (id: $0.0, bounds: $0.1, scale: $0.2) }
    }
}

/// Borderless panel that never takes focus.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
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
    private(set) var alpha: UInt8 = 255
    private(set) var pinned = false
    private(set) var dragSuspended = false

    let panel: OverlayPanel
    private let contentView = OverlayContentView()
    private let backgroundLayer = CALayer()
    private let windowLayer = CALayer()
    private var backgroundStream: CaptureStream?
    private var windowStream: CaptureStream?
    private var display: (id: CGDirectDisplayID, bounds: CGRect, scale: CGFloat)?
    private var content: SCShareableContent?
    private var ownWindowIDs: Set<CGWindowID> = []
    private static let framesPerSecond = 30

    /// Called when capture needs fresh shareable content (new display, new mode, errors).
    var needsContent: (() -> Void)?

    var windowNumber: CGWindowID { CGWindowID(max(panel.windowNumber, 0)) }

    init(targetID: CGWindowID, pid: pid_t) {
        self.targetID = targetID
        self.pid = pid
        panel = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                             styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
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

    func apply(frame newFrame: CGRect, alpha newAlpha: UInt8, pinned newPinned: Bool) {
        let frameChanged = newFrame != frame
        let modeChanged = newPinned != pinned
        frame = newFrame
        alpha = newAlpha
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

    private func layoutForFrame() {
        panel.setFrame(ScreenGeometry.appKitRect(fromWindowServer: frame), display: false)
        let newDisplay = ScreenGeometry.bestDisplay(for: frame)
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
            panel.ignoresMouseEvents = false
            windowLayer.isHidden = false
            startWindowStreamIfPossible()
        } else {
            panel.level = .normal
            panel.ignoresMouseEvents = true
            windowLayer.isHidden = true
            windowLayer.contents = nil
            windowStream?.stop()
            windowStream = nil
            orderAboveTarget()
        }
    }

    private func applyOpacity() {
        if dragSuspended {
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

    /// (Re)starts capture with fresh shareable content. `ownWindowIDs` are all
    /// overlay panels, which must never appear in any capture.
    func configureCapture(content: SCShareableContent, ownWindowIDs: Set<CGWindowID>) {
        self.content = content
        self.ownWindowIDs = ownWindowIDs
        guard let display, let scDisplay = content.displays.first(where: { $0.displayID == display.id }) else { return }
        let excluded = content.windows.filter { $0.windowID == targetID || ownWindowIDs.contains($0.windowID) }
        let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)
        if let stream = backgroundStream {
            stream.update(filter: filter)
            stream.update(configuration: backgroundConfiguration())
        } else {
            let stream = CaptureStream(
                onFrame: { [weak self] surface in self?.backgroundLayer.contents = surface },
                onStop: { [weak self] _ in self?.captureStopped(background: true) })
            backgroundStream = stream
            stream.start(filter: filter, configuration: backgroundConfiguration())
        }
        if pinned { startWindowStreamIfPossible() }
    }

    private func startWindowStreamIfPossible() {
        guard windowStream == nil else { return }
        guard let content, let window = content.windows.first(where: { $0.windowID == targetID }) else {
            needsContent?()
            return
        }
        let stream = CaptureStream(
            onFrame: { [weak self] surface in self?.windowLayer.contents = surface },
            onStop: { [weak self] _ in self?.captureStopped(background: false) })
        windowStream = stream
        stream.start(filter: SCContentFilter(desktopIndependentWindow: window), configuration: windowConfiguration())
    }

    private func captureStopped(background: Bool) {
        if background {
            backgroundStream = nil
            backgroundLayer.contents = nil
        } else {
            windowStream = nil
            windowLayer.contents = nil
        }
        needsContent?()
    }
}
