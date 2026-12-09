// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Translated from Spooky View for Windows: UpdateChecker.cpp and
// UpdateResponse.h. Modified 2026-12-08: the request targets
// AppInfo.updateCheckURL (unset by default, so no request is made) instead of
// the upstream author's server, and reports packaging "dmg".
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The server's answer, same fields as upstream.
public struct UpdateResponse: Codable, Equatable, Sendable {
    public var version: String
    public var downloadURL: String?
    public var message: String?
    public var updateAvailable: Bool

    enum CodingKeys: String, CodingKey {
        case version
        case downloadURL = "download_url"
        case message
        case updateAvailable = "update_available"
    }

    public init(version: String, downloadURL: String?, message: String?, updateAvailable: Bool) {
        self.version = version
        self.downloadURL = downloadURL
        self.message = message
        self.updateAvailable = updateAvailable
    }
}

public enum UpdateCheck {
    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Builds the request URL:
    /// `<base>?version=<v>&language=<xx-YY>&arch=<arm64|x86_64>&packaging=dmg`.
    /// Returns nil when no base URL is configured.
    public static func requestURL(base: URL?, version: String, language: String, arch: String) -> URL? {
        guard let base, var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "version", value: version))
        items.append(URLQueryItem(name: "language", value: language))
        items.append(URLQueryItem(name: "arch", value: arch))
        items.append(URLQueryItem(name: "packaging", value: "dmg"))
        // URLComponents leaves "+" as is, which servers read as a space, so the
        // query is encoded here: only unreserved characters stay literal.
        func encode(_ text: String) -> String {
            text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text
        }
        components.percentEncodedQuery = items
            .map { item in item.value.map { encode(item.name) + "=" + encode($0) } ?? encode(item.name) }
            .joined(separator: "&")
        return components.url
    }

    public static func parse(_ data: Data) throws -> UpdateResponse {
        try JSONDecoder().decode(UpdateResponse.self, from: data)
    }

    /// Whether the update dialog should be shown: the server says an update is
    /// available and the user has not skipped that version.
    public static func shouldNotify(_ response: UpdateResponse, skippedVersion: String?) -> Bool {
        guard response.updateAvailable else { return false }
        return response.version != skippedVersion
    }

    /// The download link, only when it is an http(s) URL with a host.
    public static func safeDownloadURL(_ response: UpdateResponse) -> URL? {
        guard let text = response.downloadURL, let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host(percentEncoded: false), !host.isEmpty else { return nil }
        return url
    }
}
