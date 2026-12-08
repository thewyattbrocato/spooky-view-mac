// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. This program is free software under the GNU GPL v3.0 or
// later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Builds the app icon set and the menu bar template icon from the original
// Spooky View art (Assets/spookyview.ico and Assets/spooky-view-logo.svg,
// Copyright (c) 2022 Martijn van Antwerpen, GPL-3.0-or-later).
//
//   swift scripts/make-icons.swift Assets/spookyview.ico Assets/spooky-view-logo.svg <out-dir>
//
// Output: <out-dir>/AppIcon.iconset/*.png (for iconutil) and <out-dir>/MenuBarIcon.png.
// Sizes up to 256 px reuse the original .ico bitmaps pixel for pixel; 512 and
// 1024 px are rendered from the original SVG (macOS 14+ reads SVG natively).

import AppKit

let args = CommandLine.arguments
guard args.count == 4 else {
    FileHandle.standardError.write("usage: make-icons.swift <ico> <svg> <out-dir>\n".data(using: .utf8)!)
    exit(2)
}
let icoURL = URL(fileURLWithPath: args[1])
let svgURL = URL(fileURLWithPath: args[2])
let outURL = URL(fileURLWithPath: args[3])
let iconsetURL = outURL.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconsetURL)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("make-icons: \(message)\n".data(using: .utf8)!)
    exit(1)
}

func blankRep(_ size: Int) -> NSBitmapImageRep {
    NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                     bytesPerRow: 0, bitsPerPixel: 0)!
}

func render(_ draw: (NSRect) -> Void, size: Int) -> NSBitmapImageRep {
    let rep = blankRep(size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    draw(NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func writePNG(_ rep: NSBitmapImageRep, _ url: URL) {
    guard let data = rep.representation(using: .png, properties: [:]) else { fail("cannot encode \(url.lastPathComponent)") }
    try! data.write(to: url)
}

guard let ico = NSImage(contentsOf: icoURL) else { fail("cannot read \(icoURL.path)") }
guard let svg = NSImage(contentsOf: svgURL) else { fail("cannot read \(svgURL.path)") }
let icoReps = ico.representations.compactMap { $0 as? NSBitmapImageRep }

/// The original bitmap of exactly this size, else the SVG rendered at it.
func icon(_ pixels: Int) -> NSBitmapImageRep {
    if let exact = icoReps.first(where: { $0.pixelsWide == pixels && $0.pixelsHigh == pixels }) {
        return render({ rect in exact.draw(in: rect) }, size: pixels)
    }
    return render({ rect in svg.draw(in: rect) }, size: pixels)
}

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, pixels) in entries {
    writePNG(icon(pixels), iconsetURL.appendingPathComponent(name))
}

// Menu bar template: the ghost alone, as a black silhouette with alpha.
// Ghost pixels are the green body (#41633F-ish) and its tail, which fades to
// white; "greenness" g − max(r, b) measures how much ghost a pixel holds. The
// black eyes, mouth and outline drop out, so the face shows as holes.
let big = render({ rect in svg.draw(in: rect) }, size: 1024)
var alpha = [Double](repeating: 0, count: 1024 * 1024)
var minX = 1024, minY = 1024, maxX = -1, maxY = -1
for y in 0..<1024 {
    for x in 0..<1024 {
        guard let c = big.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.5 else { continue }
        let greenness = (c.greenComponent - max(c.redComponent, c.blueComponent)) * 255
        let a = min(max(greenness / 30.0, 0), 1)
        if a > 0.05 {
            alpha[y * 1024 + x] = a
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
guard maxX > minX, maxY > minY else { fail("ghost not found in SVG") }
let ghost = blankRep(1024)
for y in minY...maxY {
    for x in minX...maxX {
        let a = alpha[y * 1024 + x]
        if a > 0 { ghost.setColor(NSColor(deviceRed: 0, green: 0, blue: 0, alpha: a), atX: x, y: y) }
    }
}
let crop = NSRect(x: minX, y: 1024 - maxY - 1, width: maxX - minX + 1, height: maxY - minY + 1)
let side = 36 // 18 pt at 2x
let menuIcon = render({ rect in
    let scale = min(CGFloat(side - 2) / crop.width, CGFloat(side - 2) / crop.height)
    let w = crop.width * scale, h = crop.height * scale
    let target = NSRect(x: (rect.width - w) / 2, y: (rect.height - h) / 2, width: w, height: h)
    ghost.draw(in: target, from: crop, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
}, size: side)
writePNG(menuIcon, outURL.appendingPathComponent("MenuBarIcon.png"))
print("make-icons: wrote \(iconsetURL.path) and MenuBarIcon.png")
