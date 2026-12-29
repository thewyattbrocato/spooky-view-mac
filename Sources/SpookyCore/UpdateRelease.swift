// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS (replaces the upstream update check, which
// asked the original author's server). This program is free software under
// the GNU GPL v3.0 or later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A dotted version such as `1.1.0` (one to four numeric parts), optionally with a
/// pre-release tag (`1.2.0-beta.1`). A leading `v` and `+build` metadata are ignored.
public struct SemanticVersion: Comparable, Hashable, Sendable, Codable, CustomStringConvertible {
    public let numbers: [Int]
    public let prerelease: String?

    public init?(_ text: String) {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        if let plus = s.firstIndex(of: "+") { s = String(s[..<plus]) }
        var pre: String?
        if let dash = s.firstIndex(of: "-") {
            pre = String(s[s.index(after: dash)...])
            s = String(s[..<dash])
            if pre!.isEmpty { return nil }
        }
        let parts = s.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 9, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let n = Int(part) else { return nil }
            numbers.append(n)
        }
        self.numbers = numbers
        self.prerelease = pre
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = SemanticVersion(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad version"))
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    public var isPrerelease: Bool { prerelease != nil }

    public var description: String {
        numbers.map(String.init).joined(separator: ".") + (prerelease.map { "-" + $0 } ?? "")
    }

    public static func == (a: SemanticVersion, b: SemanticVersion) -> Bool { !(a < b) && !(b < a) }

    public func hash(into hasher: inout Hasher) {
        var n = numbers
        while n.count > 1, n.last == 0 { n.removeLast() }
        hasher.combine(n)
        hasher.combine(prerelease)
    }

    public static func < (a: SemanticVersion, b: SemanticVersion) -> Bool {
        let count = max(a.numbers.count, b.numbers.count)
        for i in 0..<count {
            let x = i < a.numbers.count ? a.numbers[i] : 0
            let y = i < b.numbers.count ? b.numbers[i] : 0
            if x != y { return x < y }
        }
        switch (a.prerelease, b.prerelease) {
        case (nil, nil): return false
        case (.some, nil): return true       // 1.0.0-beta < 1.0.0
        case (nil, .some): return false
        case let (.some(p), .some(q)): return p.compare(q, options: .numeric) == .orderedAscending
        }
    }
}

/// A newer release that can be installed.
public struct AvailableUpdate: Equatable, Sendable, Codable {
    public var version: SemanticVersion
    public var releasePageURL: URL
    public var dmgURL: URL
    public var checksumURL: URL
    public var dmgName: String { "SpookyView-\(version).dmg" }

    /// Whether the links are still the expected ones (used before trusting a remembered update).
    public var hasTrustedLinks: Bool {
        ReleaseParser.trustedAssetURL(dmgURL.absoluteString) != nil
            && ReleaseParser.trustedAssetURL(checksumURL.absoluteString) != nil
            && ReleaseParser.trustedPageURL(releasePageURL.absoluteString) != nil
    }
}

public enum ReleaseParseError: Error, Equatable {
    case malformed
    /// A draft or pre-release: never offered.
    case notStable
    case missingAssets
}

/// Reads the answer of GitHub's `releases/latest` endpoint.
public enum ReleaseParser {
    private struct Release: Decodable {
        var tag_name: String
        var draft: Bool?
        var prerelease: Bool?
        var html_url: String?
        var assets: [Asset]?
        struct Asset: Decodable { var name: String; var browser_download_url: String }
    }

    public static func parse(_ data: Data) throws -> AvailableUpdate {
        guard let release = try? JSONDecoder().decode(Release.self, from: data),
              let version = SemanticVersion(release.tag_name) else { throw ReleaseParseError.malformed }
        if release.draft == true || release.prerelease == true || version.isPrerelease { throw ReleaseParseError.notStable }
        let dmgName = "SpookyView-\(version).dmg"
        let assets = release.assets ?? []
        guard let dmg = assets.first(where: { $0.name == dmgName }).flatMap({ trustedAssetURL($0.browser_download_url) }),
              let sum = assets.first(where: { $0.name == dmgName + ".sha256" }).flatMap({ trustedAssetURL($0.browser_download_url) })
        else { throw ReleaseParseError.missingAssets }
        let page = release.html_url.flatMap(trustedPageURL) ?? AppInfo.releasesPageURL
        return AvailableUpdate(version: version, releasePageURL: page, dmgURL: dmg, checksumURL: sum)
    }

    /// Only https downloads from this project's own GitHub releases are accepted.
    static func trustedAssetURL(_ text: String) -> URL? {
        trustedURL(text, pathPrefix: "/\(AppInfo.repository.lowercased())/releases/download/", minTailSegments: 2)
    }

    static func trustedPageURL(_ text: String) -> URL? {
        trustedURL(text, pathPrefix: "/\(AppInfo.repository.lowercased())/", minTailSegments: 0)
    }

    private static func trustedURL(_ text: String, pathPrefix: String, minTailSegments: Int) -> URL? {
        guard let components = URLComponents(string: text),
              let url = URL(string: text),
              components.scheme == "https", url.scheme == "https",
              components.host?.lowercased() == "github.com",
              components.percentEncodedHost?.lowercased() == "github.com",
              url.host?.lowercased() == "github.com",
              components.user == nil, components.password == nil,
              components.port == nil || components.port == 443
        else { return nil }
        let rawPath = components.percentEncodedPath
        guard rawPath.hasPrefix("/"),
              rawPath.lowercased().hasPrefix(pathPrefix),
              url.path.lowercased().hasPrefix(pathPrefix),
              url.standardized.path.lowercased().hasPrefix(pathPrefix)
        else { return nil }
        var rawSegments = rawPath.dropFirst().split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if rawSegments.last == "" && minTailSegments == 0 {
            rawSegments.removeLast()
        }
        guard rawSegments.allSatisfy(isSafePathSegment) else { return nil }
        var tailSegments = String(rawPath.dropFirst(pathPrefix.count))
            .split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if tailSegments.last == "" && minTailSegments == 0 {
            tailSegments.removeLast()
        }
        guard tailSegments.count >= minTailSegments,
              tailSegments.allSatisfy({ !$0.isEmpty }) else { return nil }
        return url
    }

    /// Rejects empty, relative, separator-bearing, null-bearing, or invalidly/deeply encoded segments.
    private static func isSafePathSegment(_ raw: String) -> Bool {
        guard !raw.isEmpty else { return false }
        var current = raw
        for _ in 0..<8 {
            if current == "." || current == ".." { return false }
            if current.contains("/") || current.contains("\\") || current.contains("\0") { return false }
            guard let decoded = current.removingPercentEncoding else { return false }
            if decoded == current { return true }
            current = decoded
        }
        return false
    }
}
