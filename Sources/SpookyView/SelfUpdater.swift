// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (replaces the upstream update check, which
// asked the original author's server). This program is free software under
// the GNU GPL v3.0 or later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SpookyCore

// Real implementations of the seams SpookyCore's update code is written against.

struct URLSessionClient: HTTPClient {
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        return HTTPResponse(data: data, statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

enum ProcessRunner {
    struct Result { var status: Int32; var output: Data; var error: String }

    struct TimeLimit: Sendable {
        let seconds: TimeInterval
        let expired: @Sendable (_ command: String) -> Void
    }

    /// The app sets none, so that an update that takes long for a good reason is not cut off.
    /// The tests do, so that a program that never ends fails them.
    @TaskLocal static var timeLimit: TimeLimit?

    static func run(_ path: String, _ arguments: [String]) throws -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        var watchdog: DispatchWorkItem?
        if let limit = timeLimit {
            let group = process.processIdentifier
            let item = DispatchWorkItem {
                limit.expired(([path] + arguments).joined(separator: " "))
                kill(-group, SIGKILL)  // its own children too: they hold the pipes open
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + limit.seconds, execute: item)
            watchdog = item
        }
        defer { watchdog?.cancel() }
        // Read both at the same time and before waiting: a full pipe blocks the child, and it
        // would never close the other one.
        var error = Data()
        let errorRead = DispatchGroup()
        DispatchQueue.global().async(group: errorRead) { error = err.fileHandleForReading.readDataToEndOfFile() }
        let output = out.fileHandleForReading.readDataToEndOfFile()
        errorRead.wait()
        process.waitUntilExit()
        return Result(status: process.terminationStatus, output: output,
                      error: String(data: error, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
    }
}

struct HdiutilMounter: DiskImageMounter {
    func mount(_ dmg: URL) throws -> URL {
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent("SpookyViewMount-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let result = try ProcessRunner.run("/usr/bin/hdiutil", HdiutilOutput.attachArguments(dmg: dmg, mountParent: parent))
        guard result.status == 0, let mountPoint = HdiutilOutput.mountPoint(fromPlist: result.output) else {
            try? FileManager.default.removeItem(at: parent)
            throw InstallError.mountFailed(result.error)
        }
        return mountPoint
    }

    func unmount(_ mountPoint: URL) {
        let first = try? ProcessRunner.run("/usr/bin/hdiutil", ["detach", "-quiet", mountPoint.path])
        if first?.status != 0 { _ = try? ProcessRunner.run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mountPoint.path]) }
        try? FileManager.default.removeItem(at: mountPoint.deletingLastPathComponent())
    }
}

struct FileManagerInstallFS: InstallFileSystem {
    private var fm: FileManager { .default }
    func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }
    func isWritableDirectory(_ url: URL) -> Bool { fm.isWritableFile(atPath: url.path) }
    func copy(_ source: URL, to destination: URL) throws { try fm.copyItem(at: source, to: destination) }
    func remove(_ url: URL) throws { try fm.removeItem(at: url) }
    func removeQuarantine(from url: URL) throws {
        _ = try ProcessRunner.run("/usr/bin/xattr", QuarantineCommand.arguments(path: url.path))
    }
    func swap(original: URL, with replacement: URL, backup: URL) throws {
        // Atomic exchange on the same volume; the old item is kept under the backup name.
        _ = try fm.replaceItemAt(original, withItemAt: replacement, backupItemName: backup.lastPathComponent,
                                 options: [.withoutDeletingBackupItem])
    }
}

/// Download, verify, install and relaunch. Everything that can be decided without
/// the system lives in SpookyCore and is tested there.
struct SelfUpdater {
    enum Failure: Error {
        case download(String)
        case checksum
        case install(String)
    }

    typealias Download = @Sendable (URLRequest) async throws -> (file: URL, status: Int)

    // Replaced in tests.
    var client: HTTPClient = URLSessionClient()
    var download: Download = { request in
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (file, response) = try await session.download(for: request)
        return (file, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
    var appURL: URL = Bundle.main.bundleURL
    var bundleID = Bundle.main.bundleIdentifier ?? ""

    let workFolder = FileManager.default.temporaryDirectory
        .appendingPathComponent("SpookyViewUpdate-\(UUID().uuidString)")

    var downloadedDMG: URL { workFolder.appendingPathComponent("update.dmg") }

    /// Downloads the DMG and its checksum, and refuses a mismatch.
    func fetchVerifiedDMG(_ update: AvailableUpdate) async throws {
        guard update.hasTrustedLinks else { throw Failure.download("untrusted update URL") }
        try FileManager.default.createDirectory(at: workFolder, withIntermediateDirectories: true)
        let checksumResponse: HTTPResponse
        do {
            checksumResponse = try await client.send(UpdateChecker.request(version: AppInfo.version, url: update.checksumURL))
        } catch { throw Failure.download(error.localizedDescription) }
        guard checksumResponse.statusCode == 200 else { throw Failure.download("HTTP \(checksumResponse.statusCode)") }
        let checksumText = String(data: checksumResponse.data, encoding: .utf8) ?? ""
        do {
            let (temporary, status) = try await download(UpdateChecker.request(version: AppInfo.version, url: update.dmgURL))
            defer { try? FileManager.default.removeItem(at: temporary) }  // gone after the move
            guard status == 200 else { throw Failure.download("HTTP \(status)") }
            try FileManager.default.moveItem(at: temporary, to: downloadedDMG)
        } catch let failure as Failure { throw failure } catch { throw Failure.download(error.localizedDescription) }
        do {
            try Checksum.verify(file: downloadedDMG, expectedChecksumFile: checksumText, fileName: update.dmgName)
        } catch { throw Failure.checksum }
    }

    var installer: Installer {
        Installer(mounter: HdiutilMounter(), inspector: BundleReader(), fileSystem: FileManagerInstallFS())
    }

    var plan: InstallPlan { InstallPlan(appURL: appURL) }

    func install(_ update: AvailableUpdate) throws {
        guard UpdateInstallLocation.canSelfReplace(bundleURL: appURL) else { throw Failure.install("not an app bundle") }
        let expected = BundleSummary(identifier: bundleID, version: update.version.description)
        do { try installer.install(dmg: downloadedDMG, plan: plan, expected: expected) } catch {
            throw Failure.install((error as? InstallError)?.explanation() ?? error.localizedDescription)
        }
    }

    func cleanUp() { try? FileManager.default.removeItem(at: workFolder) }

    /// Starts a helper that reopens the new app once this process has quit.
    func relaunch() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = RelaunchCommand.arguments(pid: getpid(), appPath: appURL.path, oldVersion: AppInfo.version)
        do { try process.run() } catch { throw Failure.install(error.localizedDescription) }
    }

    /// Run on the first launch after an update: drop the rollback copy.
    static func finishUpdate() {
        let updater = SelfUpdater()
        updater.installer.removeLeftovers(plan: updater.plan)
    }
}
