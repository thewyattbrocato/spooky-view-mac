// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (replaces the upstream update check, which
// asked the original author's server). This program is free software under
// the GNU GPL v3.0 or later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation

// MARK: - Checksum

public enum ChecksumError: Error, Equatable {
    case unreadableChecksumFile
    case mismatch(expected: String, actual: String)
}

public enum Checksum {
    /// Reads the SHA-256 from a `.sha256` file: `<64 hex>` alone or `<64 hex>  <file name>`
    /// (the `shasum` format, with an optional `*` before the name). When a file name is
    /// present it must be `fileName`.
    public static func parseExpected(_ text: String, fileName: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard let hash = tokens.first, hash.count == 64,
              hash.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        if tokens.count > 1 {
            let name = tokens.dropFirst().joined(separator: " ")
            guard name.hasPrefix("*") ? String(name.dropFirst()) == fileName : name == fileName else { return nil }
        }
        return hash.lowercased()
    }

    /// SHA-256 of a file, read in chunks.
    public static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func verify(file: URL, expectedChecksumFile: String, fileName: String) throws {
        guard let expected = parseExpected(expectedChecksumFile, fileName: fileName) else {
            throw ChecksumError.unreadableChecksumFile
        }
        let actual = try sha256Hex(of: file)
        guard actual == expected else { throw ChecksumError.mismatch(expected: expected, actual: actual) }
    }
}

// MARK: - Install seams

public struct BundleSummary: Equatable, Sendable {
    public var identifier: String
    public var version: String
    public init(identifier: String, version: String) {
        self.identifier = identifier
        self.version = version
    }
}

public protocol DiskImageMounter {
    /// Attaches read-only, without opening a Finder window, and returns the mount point.
    func mount(_ dmg: URL) throws -> URL
    func unmount(_ mountPoint: URL)
}

public protocol BundleInspector {
    func summary(of app: URL) -> BundleSummary?
}

public struct BundleReader: BundleInspector {
    public init() {}
    public func summary(of app: URL) -> BundleSummary? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let id = info["CFBundleIdentifier"] as? String,
              let version = info["CFBundleShortVersionString"] as? String else { return nil }
        return BundleSummary(identifier: id, version: version)
    }
}

public protocol InstallFileSystem {
    func exists(_ url: URL) -> Bool
    func isWritableDirectory(_ url: URL) -> Bool
    func copy(_ source: URL, to destination: URL) throws
    /// Atomically puts `replacement` where `original` is, leaving the old app at `backup`.
    func swap(original: URL, with replacement: URL, backup: URL) throws
    func remove(_ url: URL) throws
    /// Clears `com.apple.quarantine` from the bundle, recursively. Best effort.
    func removeQuarantine(from url: URL) throws
}

public enum InstallError: Error, Equatable {
    /// The folder holding the app cannot be written to.
    case notWritable
    case appNotInImage
    case wrongBundle
    case mountFailed(String)
    case copyFailed(String)
    case swapFailed(String)

    /// What went wrong, in words for the person using the app.
    public func explanation(_ language: Language? = nil) -> String {
        func text(_ key: L10nKey) -> String { L10n.string(key, language ?? L10n.language) }
        switch self {
        case .notWritable: return text(.updateDetailNotWritable)
        case .appNotInImage, .wrongBundle: return text(.updateDetailWrongApp)
        case .mountFailed(let reason): return Self.join(text(.updateDetailMountFailed), reason)
        case .copyFailed(let reason), .swapFailed(let reason): return Self.join(text(.updateDetailReplaceFailed), reason)
        }
    }

    private static func join(_ text: String, _ reason: String) -> String {
        reason.isEmpty ? text : text + " (" + reason + ")"
    }
}

/// Where the staged copy and the rollback copy live: next to the app, so they are on the
/// same volume and the swap can be atomic.
public struct InstallPlan: Equatable, Sendable {
    public let appURL: URL
    public let stagedURL: URL
    public let backupURL: URL

    public init(appURL: URL) {
        self.appURL = appURL
        let folder = appURL.deletingLastPathComponent()
        stagedURL = folder.appendingPathComponent(".SpookyView-update.app")
        backupURL = folder.appendingPathComponent(".SpookyView-previous.app")
    }

    public var folder: URL { appURL.deletingLastPathComponent() }
}

public struct Installer {
    public static let appNameInImage = "SpookyView.app"
    let mounter: DiskImageMounter
    let inspector: BundleInspector
    let fileSystem: InstallFileSystem

    public init(mounter: DiskImageMounter, inspector: BundleInspector, fileSystem: InstallFileSystem) {
        self.mounter = mounter
        self.inspector = inspector
        self.fileSystem = fileSystem
    }

    /// Replaces `plan.appURL` with the app inside `dmg`. Until the final atomic swap the
    /// installed app is never touched; if anything fails before it, nothing has changed.
    /// After the swap the old app stays at `plan.backupURL` until `removeLeftovers` is called.
    public func install(dmg: URL, plan: InstallPlan, expected: BundleSummary) throws {
        guard fileSystem.isWritableDirectory(plan.folder) else { throw InstallError.notWritable }
        try? discard(plan.stagedURL)
        try? discard(plan.backupURL)

        let mountPoint = try mounter.mount(dmg)
        defer { mounter.unmount(mountPoint) }
        let source = mountPoint.appendingPathComponent(Self.appNameInImage)
        guard fileSystem.exists(source) else { throw InstallError.appNotInImage }
        guard inspector.summary(of: source) == expected else { throw InstallError.wrongBundle }

        do { try fileSystem.copy(source, to: plan.stagedURL) } catch {
            try? discard(plan.stagedURL)
            throw InstallError.copyFailed(error.localizedDescription)
        }
        guard inspector.summary(of: plan.stagedURL) == expected else {
            try? discard(plan.stagedURL)
            throw InstallError.wrongBundle
        }

        do { try fileSystem.swap(original: plan.appURL, with: plan.stagedURL, backup: plan.backupURL) } catch {
            try? discard(plan.stagedURL)
            throw InstallError.swapFailed(error.localizedDescription)
        }
        // Make sure the app now in place is the new one; if not, put the old one back.
        if inspector.summary(of: plan.appURL) != expected {
            try? fileSystem.swap(original: plan.appURL, with: plan.backupURL, backup: plan.stagedURL)
            try? discard(plan.stagedURL)
            throw InstallError.wrongBundle
        }
        // The app is only ad-hoc signed, so a quarantine flag would make Gatekeeper block the
        // relaunch ("Apple cannot check it for malware"). Failing to clear it does not undo the update.
        try? fileSystem.removeQuarantine(from: plan.appURL)
    }

    /// Removes the staged and rollback copies (called after the new version has started).
    public func removeLeftovers(plan: InstallPlan) {
        try? discard(plan.stagedURL)
        try? discard(plan.backupURL)
    }

    private func discard(_ url: URL) throws {
        if fileSystem.exists(url) { try fileSystem.remove(url) }
    }
}

// MARK: - Small pure helpers

public enum HdiutilOutput {
    /// The mount point from `hdiutil attach -plist` output.
    public static func mountPoint(fromPlist data: Data) -> URL? {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = root["system-entities"] as? [[String: Any]] else { return nil }
        for entity in entities {
            if let path = entity["mount-point"] as? String, !path.isEmpty { return URL(fileURLWithPath: path) }
        }
        return nil
    }

    public static func attachArguments(dmg: URL, mountParent: URL) -> [String] {
        ["attach", "-readonly", "-nobrowse", "-noautoopen", "-noverify", "-plist",
         "-mountrandom", mountParent.path, dmg.path]
    }
}

public enum InstallSource {
    /// Homebrew keeps a folder per cask under its Caskroom, so its presence means the
    /// app was (or still is) managed by `brew`.
    public static func isHomebrew(exists: (String) -> Bool) -> Bool {
        ["/opt/homebrew/Caskroom/spooky-view", "/usr/local/Caskroom/spooky-view"].contains(where: exists)
    }
}

public enum RelaunchCommand {
    /// `/bin/sh` arguments that wait until process `pid` has quit (at most about 20 seconds)
    /// and then open the app again, telling it which version it replaced.
    public static func arguments(pid: Int32, appPath: String, oldVersion: String) -> [String] {
        let script = #"i=0; while kill -0 "$1" 2>/dev/null && [ $i -lt 100 ]; do sleep 0.2; i=$((i+1)); done; exec /usr/bin/open "$2" --args --updated-from "$3""#
        return ["-c", script, "sh", String(pid), appPath, oldVersion]
    }
}

public enum QuarantineCommand {
    /// Arguments for `/usr/bin/xattr` that clear the quarantine flag of a whole bundle.
    public static func arguments(path: String) -> [String] { ["-dr", "com.apple.quarantine", path] }
}

public enum UpdateInstallLocation {
    /// Only a real `.app` bundle can be replaced (not a `swift run` binary).
    public static func canSelfReplace(bundleURL: URL) -> Bool {
        bundleURL.pathExtension == "app"
    }
}
