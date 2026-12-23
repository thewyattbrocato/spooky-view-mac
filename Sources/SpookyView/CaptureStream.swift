// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (no upstream equivalent).
// This program is free software under the GNU GPL v3.0 or later, WITHOUT ANY
// WARRANTY; see the LICENSE file. SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CoreMedia
import CoreVideo
import IOSurface
import os
import ScreenCaptureKit

/// A ScreenCaptureKit stream that hands each new frame (an IOSurface) to the
/// main thread. Only changed frames are delivered, so a still background costs
/// almost nothing.
final class CaptureStream: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "SpookyView.capture", qos: .userInteractive)
    private let onFrame: @MainActor (IOSurface) -> Void
    private let onStop: @MainActor (Error?) -> Void
    /// Set on the main thread, read on the capture queue and in completion handlers.
    private let stopped = OSAllocatedUnfairLock(initialState: false)
    private var isStopped: Bool { stopped.withLock { $0 } }

    init(onFrame: @escaping @MainActor (IOSurface) -> Void, onStop: @escaping @MainActor (Error?) -> Void) {
        self.onFrame = onFrame
        self.onStop = onStop
    }

    static func configuration(width: Int, height: Int, sourceRect: CGRect?, framesPerSecond: Int) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.width = max(width, 2)
        config.height = max(height, 2)
        if let sourceRect { config.sourceRect = sourceRect }
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(framesPerSecond, 1)))
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.queueDepth = 5
        config.scalesToFit = false
        return config
    }

    func start(filter: SCContentFilter, configuration: SCStreamConfiguration) {
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        } catch {
            report(error)
            return
        }
        self.stream = stream
        stream.startCapture { [weak self] error in
            guard let self, !self.isStopped else {
                // Closed while starting: stopCapture() came too early to have an effect,
                // and the stream would keep recording with nobody watching.
                stream.stopCapture { _ in }
                return
            }
            if let error { self.report(error) }
        }
    }

    func update(filter: SCContentFilter) {
        stream?.updateContentFilter(filter) { _ in }
    }

    func update(configuration: SCStreamConfiguration) {
        stream?.updateConfiguration(configuration) { _ in }
    }

    func stop() {
        stopped.withLock { $0 = true }
        stream?.stopCapture { _ in }
        stream = nil
    }

    private func report(_ error: Error) {
        DispatchQueue.main.async { [weak self] in
            // One report per stream: both startCapture and the delegate can fail.
            guard let self, !self.isStopped else { return }
            self.stopped.withLock { $0 = true }
            MainActor.assumeIsolated { self.onStop(error) }
        }
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, !isStopped,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: rawStatus), status == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let surface = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return }
        let frame = unsafeBitCast(surface, to: IOSurface.self)
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isStopped else { return }
            MainActor.assumeIsolated { self.onFrame(frame) }
        }
    }

    // MARK: SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        report(error)
    }
}
