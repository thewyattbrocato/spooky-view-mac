// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import ScreenCaptureKit
import Testing
@testable import SpookyView

/// An SCStream that starts and fails when the test says so.
private final class FakeScreenStream: ScreenStream, @unchecked Sendable {
    var onStarted: ((Error?) -> Void)?
    private(set) var stops = 0
    func addStreamOutput(_ output: SCStreamOutput, type: SCStreamOutputType, sampleHandlerQueue: DispatchQueue?) throws {}
    func startCapture(completionHandler: (@Sendable (Error?) -> Void)?) { onStarted = completionHandler }
    func stopCapture(completionHandler: (@Sendable (Error?) -> Void)?) { stops += 1 }
    func updateContentFilter(_ filter: SCContentFilter, completionHandler: (@Sendable (Error?) -> Void)?) {}
    func updateConfiguration(_ configuration: SCStreamConfiguration, completionHandler: (@Sendable (Error?) -> Void)?) {}
}

@MainActor @Suite struct CaptureStreamTests {
    @MainActor private final class Log { var stops: [Int] = [] }
    private let screen = FakeScreenStream()
    private let log = Log()
    private let error = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.failedToStart.rawValue)

    private func started() -> CaptureStream {
        let stream = CaptureStream(onFrame: { _ in }, onStop: { [log] in log.stops.append(($0! as NSError).code) },
                                   makeStream: { [screen] _, _, _ in screen })
        stream.start(filter: SCContentFilter(), configuration: SCStreamConfiguration())
        return stream
    }

    /// Reports go through the main queue.
    private func settle() async { await withCheckedContinuation { c in DispatchQueue.main.async { c.resume() } } }

    @Test func stoppingWhileStartingStopsAgainOnceStarted() async {
        let stream = started()
        stream.stop()
        let before = screen.stops
        screen.onStarted?(nil)
        #expect(screen.stops == before + 1)
        await settle()
        #expect(log.stops.isEmpty)
    }

    @Test func aStreamDroppedWhileStartingIsStopped() {
        var stream: CaptureStream? = started()
        #expect(stream != nil)
        stream = nil
        screen.onStarted?(nil)
        #expect(screen.stops == 1)
    }

    @Test func aNormalStartIsNotStopped() async {
        let stream = started()
        screen.onStarted?(nil)
        await settle()
        #expect(screen.stops == 0 && log.stops.isEmpty)
        stream.stop()
        #expect(screen.stops == 1)
    }

    @Test func aFailureIsReportedOnce() async {
        let stream = started()
        screen.onStarted?(error)
        stream.report(error)
        await settle()
        #expect(log.stops == [error.code])
    }

    @Test func nothingIsReportedAfterStopping() async {
        let stream = started()
        screen.onStarted?(nil)
        stream.report(error)
        stream.stop()                       // before the report reaches the main queue
        await settle()
        #expect(log.stops.isEmpty)
    }
}
