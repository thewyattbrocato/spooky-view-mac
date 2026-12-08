// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// Replaces CRegistrySettingsManager.cpp of Spooky View for Windows. Modified
// 2026-12-08: settings are stored as one JSON document in UserDefaults
// (~/Library/Preferences/<bundle id>.plist) instead of the Windows registry.
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Minimal key-value storage, so tests can use an in-memory store.
public protocol KeyValueStore: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: KeyValueStore {}

/// In-memory store for tests and previews.
public final class MemoryKeyValueStore: KeyValueStore {
    public private(set) var values: [String: Any] = [:]
    public init() {}
    public func data(forKey key: String) -> Data? { values[key] as? Data }
    public func set(_ value: Any?, forKey key: String) { values[key] = value }
}

public enum SettingsLoadResult: Equatable {
    /// Nothing stored yet; defaults were used.
    case defaults
    case loaded
    /// Stored data could not be read; defaults were used and the bad data kept
    /// under `SettingsStore.corruptBackupKey`.
    case corrupt
}

public final class SettingsStore {
    public static let settingsKey = "SpookyViewSettings"
    public static let corruptBackupKey = "SpookyViewSettings.corrupt"
    /// Bumped when the stored format changes incompatibly.
    public static let formatVersion = 1

    private let store: KeyValueStore

    public init(store: KeyValueStore) {
        self.store = store
    }

    private struct Envelope: Codable {
        var formatVersion: Int
        var settings: Settings
    }

    public func load() -> (Settings, SettingsLoadResult) {
        guard let data = store.data(forKey: Self.settingsKey) else {
            return (Settings(), .defaults)
        }
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            return (envelope.settings, .loaded)
        } catch {
            store.set(data, forKey: Self.corruptBackupKey)
            return (Settings(), .corrupt)
        }
    }

    public func save(_ settings: Settings) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(Envelope(formatVersion: Self.formatVersion, settings: settings))
        store.set(data, forKey: Self.settingsKey)
    }
}
