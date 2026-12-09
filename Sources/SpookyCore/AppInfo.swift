// This file is part of Spooky View for Mac, a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
//
// This program is free software: you can redistribute it and/or modify it under
// the terms of the GNU General Public License as published by the Free Software
// Foundation, either version 3 of the License, or (at your option) any later
// version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Identity of the app. `name` is the single place the product name is set
/// (scripts/build.sh reads it from this file).
public enum AppInfo {
    /// The product name shown in the menu bar tooltip, windows, About panel and DMG.
    public static let name = "Spooky View for Mac"

    /// Marketing version of the Mac port (scripts/build.sh reads it from this file).
    public static let version = "1.1.0"

    /// The upstream Windows release this port follows.
    public static let upstreamVersion = "1.1.1"

    /// The public GitHub repository (owner/name) whose releases carry the updates.
    public static let repository = "thewyattbrocato/spooky-view-mac"

    /// The only server the update check talks to: GitHub's latest-release endpoint.
    public static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!

    /// Where to send people when an update cannot be installed automatically.
    public static let releasesPageURL = URL(string: "https://github.com/\(repository)/releases/latest")!

    /// Public location of the source code, shown in the About panel when set.
    /// The disk image always contains the full source in its "Source" folder.
    public static let sourceCodeURL: URL? = nil

    /// Original author and project, credited in the About panel and NOTICE.
    public static let originalProjectURL = URL(string: "https://github.com/littletijn/spooky-view")!
    public static let portCopyright = "Copyright (c) 2026 Spooky View for Mac contributors"
    public static let modificationDate = "2026-12-08"
}
