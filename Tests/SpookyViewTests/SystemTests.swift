// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import os
import ServiceManagement
@testable import SpookyCore
import Testing
@testable import SpookyView

@Suite struct LoginItemTests {
    private final class FakeService: LoginItemService {
        var status: SMAppService.Status
        let afterRegister: SMAppService.Status
        let error: Error?
        private(set) var calls: [String] = []
        init(_ status: SMAppService.Status, afterRegister: SMAppService.Status = .enabled, error: Error? = nil) {
            self.status = status
            self.afterRegister = afterRegister
            self.error = error
        }
        func register() throws { calls.append("register"); status = afterRegister; if let error { throw error } }
        func unregister() throws { calls.append("unregister"); status = .notRegistered }
    }

    @Test func switchesOnAndOff() throws {
        let service = FakeService(.notRegistered)
        #expect(try LoginItem.set(true, service: service) == .done)
        #expect(try LoginItem.set(true, service: service) == .done)
        #expect(try LoginItem.set(false, service: service) == .done)
        #expect(service.calls == ["register", "unregister"])
    }

    /// macOS may refuse with an error or just stay in this state.
    @Test func asksForApprovalWhenMacOSHasItSwitchedOff() throws {
        for error in [NSError(domain: "SMAppServiceErrorDomain", code: 1), nil] {
            let service = FakeService(.requiresApproval, afterRegister: .requiresApproval, error: error)
            #expect(try LoginItem.set(true, service: service) == .needsApproval)
        }
    }

    @Test func otherErrorsAreShown() {
        let service = FakeService(.notRegistered, afterRegister: .notRegistered, error: CocoaError(.fileNoSuchFile))
        #expect(throws: CocoaError.self) { try LoginItem.set(true, service: service) }
    }
}

/// Waiting for a program blocks its thread, and Swift concurrency has only one shared thread per
/// core, so tests do that waiting here.
private let programQueue = DispatchQueue(label: "SpookyViewTests.programs")

/// Runs `work` on `programQueue`. A program still running after `seconds` is killed, and the
/// calling test fails with its command.
private func offThePool<T>(seconds: TimeInterval = 60, sourceLocation: SourceLocation = #_sourceLocation,
                           _ work: @escaping () throws -> T) async throws -> T {
    let late = OSAllocatedUnfairLock(initialState: [String]())
    let limit = ProcessRunner.TimeLimit(seconds: seconds) { command in late.withLock { $0.append(command) } }
    // Recorded here, in the test's own task: the app ignores some failures of its programs.
    defer {
        for command in late.withLock({ $0 }) {
            Issue.record("still running after \(seconds) s, killed: \(command)", sourceLocation: sourceLocation)
        }
    }
    return try await withCheckedThrowingContinuation { continuation in
        programQueue.async {
            continuation.resume(with: Swift.Result { try ProcessRunner.$timeLimit.withValue(limit, operation: work) })
        }
    }
}

/// Every test that starts a real program, one at a time.
@Suite(.serialized) struct RealProgramTests {}

extension RealProgramTests {
@Suite struct ProcessRunnerTests {
    /// More than a pipe holds (64 KB), on the stream that used to be read last.
    @Test(.timeLimit(.minutes(1))) func aLotOfErrorOutputDoesNotHang() async throws {
        let r = try await offThePool {
            try ProcessRunner.run("/bin/sh", ["-c", "head -c 300000 /dev/zero | tr '\\0' x >&2; echo done; exit 3"])
        }
        #expect(r.status == 3)
        #expect(r.error.count == 300_000)
        #expect(String(decoding: r.output, as: UTF8.self) == "done\n")
    }

    /// The pipeline makes the shell start programs of its own, which hold its pipes open.
    @Test(.timeLimit(.minutes(1))) func aProgramThatNeverEndsIsStoppedAtTheTimeLimit() async throws {
        let expired = OSAllocatedUnfairLock(initialState: [String]())
        let limit = ProcessRunner.TimeLimit(seconds: 1) { command in expired.withLock { $0.append(command) } }
        let r = try await offThePool {
            try ProcessRunner.$timeLimit.withValue(limit) {
                try ProcessRunner.run("/bin/sh", ["-c", "sleep 1000 | cat"])
            }
        }
        #expect(r.status == SIGKILL)
        #expect(expired.withLock { $0 } == ["/bin/sh -c sleep 1000 | cat"])
    }
}
}

extension RealProgramTests {
/// The real file operations of the self-update, on made-up apps in a temporary folder.
@Suite struct RealInstallTests {
    private let folder: URL
    private let app: URL
    private let new = BundleSummary(identifier: "org.example.SpookyViewTest", version: "2.0.0")

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("RealInstallTests-\(UUID().uuidString)")
        app = folder.appendingPathComponent("Applications/SpookyView.app")
        try Self.makeApp(at: app, version: "1.0.0")
    }

    private static func makeApp(at url: URL, version: String) throws {
        let mac = url.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "org.example.SpookyViewTest", "CFBundleShortVersionString": version]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: url.appendingPathComponent("Contents/Info.plist"))
        try Data(version.utf8).write(to: mac.appendingPathComponent("SpookyView"))
    }

    private func tool(_ path: String, _ arguments: String...) async throws -> ProcessRunner.Result {
        try await offThePool { try ProcessRunner.run(path, arguments) }
    }

    /// Serves a folder as if it were the opened disk image.
    private struct FolderMounter: DiskImageMounter {
        func mount(_ dmg: URL) throws -> URL { dmg }
        func unmount(_ mountPoint: URL) {}
    }

    private func names(_ url: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: url.path).sorted() }

    @Test func replacesTheAppKeepsTheOldOneAndClearsQuarantine() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("image")
        try Self.makeApp(at: image.appendingPathComponent("SpookyView.app"), version: "2.0.0")
        for url in [app, image.appendingPathComponent("SpookyView.app")] {
            let marked = try await tool("/usr/bin/xattr", "-w", "com.apple.quarantine", "0081;0;Test;", url.path)
            #expect(marked.status == 0)
        }
        let plan = InstallPlan(appURL: app)
        let installer = Installer(mounter: FolderMounter(), inspector: BundleReader(), fileSystem: FileManagerInstallFS())
        try await offThePool { try installer.install(dmg: image, plan: plan, expected: new) }
        #expect(BundleReader().summary(of: app) == new)
        #expect(BundleReader().summary(of: plan.backupURL)?.version == "1.0.0")
        #expect(try names(plan.folder) == [".SpookyView-previous.app", "SpookyView.app"])
        let listed = try await tool("/usr/bin/xattr", "-r", app.path)
        #expect(!String(decoding: listed.output, as: UTF8.self).contains("quarantine"))
        installer.removeLeftovers(plan: plan)
        #expect(try names(plan.folder) == ["SpookyView.app"])
    }

    @Test func aFolderThatCannotBeChangedIsLeftAsItIs() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("image")
        try Self.makeApp(at: image.appendingPathComponent("SpookyView.app"), version: "2.0.0")
        let plan = InstallPlan(appURL: app)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: plan.folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: plan.folder.path) }
        let installer = Installer(mounter: FolderMounter(), inspector: BundleReader(), fileSystem: FileManagerInstallFS())
        await #expect(throws: InstallError.notWritable) {
            try await offThePool { try installer.install(dmg: image, plan: plan, expected: new) }
        }
        #expect(BundleReader().summary(of: app)?.version == "1.0.0")
    }

    // MARK: The whole update, with answers from the test instead of GitHub

    private func updater(checksum: String? = nil, checksumStatus: Int = 200, dmgStatus: Int = 200)
        async throws -> (SelfUpdater, AvailableUpdate) {
        let source = folder.appendingPathComponent("source"), dmg = folder.appendingPathComponent("served.dmg")
        try Self.makeApp(at: source.appendingPathComponent("SpookyView.app"), version: "2.0.0")
        let made = try await tool("/usr/bin/hdiutil", "makehybrid", "-quiet", "-hfs", "-hfs-volume-name", "SpookyTest",
                            "-o", dmg.path, source.path)
        try #require(made.status == 0, "\(made.error)")
        let base = "https://github.com/thewyattbrocato/spooky-view-mac/releases/"
        let update = AvailableUpdate(version: SemanticVersion("2.0.0")!, releasePageURL: URL(string: base + "tag/v2.0.0")!,
                                     dmgURL: URL(string: base + "download/v2.0.0/SpookyView-2.0.0.dmg")!,
                                     checksumURL: URL(string: base + "download/v2.0.0/SpookyView-2.0.0.dmg.sha256")!)
        let line = try checksum ?? Checksum.sha256Hex(of: dmg) + "  SpookyView-2.0.0.dmg\n"
        let downloaded = folder.appendingPathComponent("downloaded.tmp")
        let updater = SelfUpdater(client: FixedClient(response: HTTPResponse(data: Data(line.utf8), statusCode: checksumStatus)),
                                  download: { _ in
                                      try FileManager.default.copyItem(at: dmg, to: downloaded)
                                      return (downloaded, dmgStatus)
                                  },
                                  appURL: app, bundleID: new.identifier)
        return (updater, update)
    }

    private struct FixedClient: HTTPClient {
        let response: HTTPResponse
        func send(_ request: URLRequest) async throws -> HTTPResponse { response }
    }

    private var installedVersion: String? { BundleReader().summary(of: app)?.version }

    @Test(.timeLimit(.minutes(2))) func downloadsChecksAndInstallsARealDiskImage() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (updater, update) = try await updater()
        try await updater.fetchVerifiedDMG(update)
        try await offThePool { try updater.install(update) }
        updater.cleanUp()
        #expect(installedVersion == "2.0.0")
        #expect(!FileManager.default.fileExists(atPath: updater.workFolder.path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("downloaded.tmp").path))
        // Only this disk image: another run of the tests may have its own mounted.
        let attached = try await tool("/usr/bin/hdiutil", "info")
        #expect(attached.status == 0)
        #expect(!String(decoding: attached.output, as: UTF8.self).contains(updater.workFolder.lastPathComponent))
    }

    @Test func aWrongChecksumIsRefused() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (updater, update) = try await updater(checksum: String(repeating: "0", count: 64))
        defer { updater.cleanUp() }
        do {
            try await updater.fetchVerifiedDMG(update)
            Issue.record("accepted a wrong checksum")
        } catch SelfUpdater.Failure.checksum {}
        #expect(installedVersion == "1.0.0")
    }

    @Test func aFailedDownloadIsReportedAndLeavesNoFile() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (updater, update) = try await updater(dmgStatus: 503)
        defer { updater.cleanUp() }
        do {
            try await updater.fetchVerifiedDMG(update)
            Issue.record("accepted a failed download")
        } catch SelfUpdater.Failure.download(let text) { #expect(text == "HTTP 503") }
        #expect(!FileManager.default.fileExists(atPath: updater.downloadedDMG.path))
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("downloaded.tmp").path))
    }

    @Test func aMissingChecksumStopsTheDownload() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (updater, update) = try await updater(checksumStatus: 404)
        defer { updater.cleanUp() }
        do {
            try await updater.fetchVerifiedDMG(update)
            Issue.record("accepted a missing checksum")
        } catch SelfUpdater.Failure.download(let text) { #expect(text == "HTTP 404") }
    }

    @Test func untrustedTraversalUpdateIsRefusedBeforeNetwork() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        final class CountingClient: HTTPClient, @unchecked Sendable {
            var count = 0
            func send(_ request: URLRequest) async throws -> HTTPResponse {
                count += 1
                return HTTPResponse(data: Data(), statusCode: 404)
            }
        }
        let client = CountingClient()
        let base = "https://github.com/\(AppInfo.repository)/releases/"
        let goodPage = URL(string: base + "tag/v2.0.0")!
        let goodDMG = URL(string: base + "download/v2.0.0/SpookyView-2.0.0.dmg")!
        let goodSum = URL(string: base + "download/v2.0.0/SpookyView-2.0.0.dmg.sha256")!
        let badAsset = URL(string: base + "download/../../../other/repo/releases/download/v2.0.0/SpookyView-2.0.0.dmg")!
        let badPage = URL(string: base + "../../other/repo")!
        let updater = SelfUpdater(client: client,
                                  download: { _ in Issue.record("should not download"); throw URLError(.cancelled) },
                                  appURL: app, bundleID: new.identifier)
        defer { updater.cleanUp() }
        for bad in [
            AvailableUpdate(version: SemanticVersion("2.0.0")!, releasePageURL: goodPage, dmgURL: badAsset, checksumURL: goodSum),
            AvailableUpdate(version: SemanticVersion("2.0.0")!, releasePageURL: goodPage, dmgURL: goodDMG, checksumURL: badAsset),
            AvailableUpdate(version: SemanticVersion("2.0.0")!, releasePageURL: badPage, dmgURL: goodDMG, checksumURL: goodSum),
        ] {
            do {
                try await updater.fetchVerifiedDMG(bad)
                Issue.record("accepted untrusted update: \(bad)")
            } catch SelfUpdater.Failure.download {}
        }
        #expect(client.count == 0)
        #expect(!FileManager.default.fileExists(atPath: updater.workFolder.path))
    }

    /// The helper waits for the old app to quit. The app to open does not exist, so nothing opens.
    @Test(.timeLimit(.minutes(1))) func relaunchHelperWaitsForTheOldApp() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let gone = folder.appendingPathComponent("It's gone.app").path
        let (old, start, helper) = try await offThePool {
            let old = Process()
            old.executableURL = URL(fileURLWithPath: "/bin/sleep")
            old.arguments = ["1.5"]  // ends by itself
            let start = Date()
            try old.run()
            let helper = try ProcessRunner.run("/bin/sh", RelaunchCommand.arguments(
                pid: old.processIdentifier, appPath: gone, oldVersion: "1.0.0"))
            return (old, start, helper)
        }
        #expect(!old.isRunning)
        #expect(Date().timeIntervalSince(start) >= 1.4)
        #expect(helper.status != 0)
        #expect(helper.error.contains("It's gone.app"))
    }

    @Test func aBrokenDiskImageIsRefused() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let dmg = folder.appendingPathComponent("update.dmg")
        try Data("not a disk image".utf8).write(to: dmg)
        await #expect(throws: InstallError.self) { try await offThePool { _ = try HdiutilMounter().mount(dmg) } }
    }
}
}
