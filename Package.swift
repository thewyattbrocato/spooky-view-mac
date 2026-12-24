// swift-tools-version:6.0
//
// Spooky View for Mac - a macOS port of Spooky View (Windows).
// Copyright (c) 2022 Martijn van Antwerpen (original Spooky View for Windows).
// Copyright (c) 2026 Spooky View for Mac contributors (macOS port).
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "SpookyView",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SpookyView", targets: ["SpookyView"]),
    ],
    targets: [
        // Platform-independent logic: rules, opacity math, hotkey actions,
        // settings persistence, update-check parsing and UI text.
        .target(
            name: "SpookyCore",
            path: "Sources/SpookyCore"
        ),
        // The AppKit menu bar app: overlays, window tracking, windows and menus.
        .executableTarget(
            name: "SpookyView",
            dependencies: ["SpookyCore"],
            path: "Sources/SpookyView",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("QuartzCore"),
            ]
        ),
        // Reproducible benchmark of the per-tick hot paths (swift run -c release SpookyBench).
        .executableTarget(
            name: "SpookyBench",
            dependencies: ["SpookyCore"],
            path: "Benchmarks/SpookyBench"
        ),
        .testTarget(
            name: "SpookyCoreTests",
            dependencies: ["SpookyCore"],
            path: "Tests/SpookyCoreTests"
        ),
        // The app's own windows and overlay panels, created but never shown.
        .testTarget(
            name: "SpookyViewTests",
            dependencies: ["SpookyView", "SpookyCore"],
            path: "Tests/SpookyViewTests"
        ),
    ],
    swiftLanguageModes: [.v5]
)
