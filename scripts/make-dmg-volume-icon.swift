import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Builds the mounted-volume icon for the Glass Solitaire disk image:
// the app icon on a disk-image volume shape, with a legible ".dmg" badge at the bottom.
//
// Usage:
//   swiftc -O scripts/make-dmg-volume-icon.swift -o make-dmg-volume-icon
//   make-dmg-volume-icon <app-icon-1024.png> <output.icns> [preview-directory]
//
// The icon is drawn at 1024 px and packed with iconutil into every size from 16 to 1024 px.
// An optional preview directory receives the individual PNGs.

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write(Data("usage: make-dmg-volume-icon <app-icon-1024.png> <output.icns> [preview-directory]\n".utf8))
    exit(2)
}
let sourcePath = args[1]
let outputPath = args[2]
let previewDirectory = args.count > 3 ? args[3] : nil

guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: sourcePath) as CFURL, nil),
      let appIcon = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    FileHandle.standardError.write(Data("Could not read the app icon at \(sourcePath)\n".utf8))
    exit(1)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Draws the 1024 px master. Coordinates use a top-left origin for placement.
func drawMaster(size: Int) -> CGImage {
    let s = CGFloat(size)
    let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .high
    // The placement helper below converts top-left fractions to Core Graphics coordinates.
    func topRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x * s, y: (1 - y - h) * s, width: w * s, height: h * s)
    }

    // Volume body: a rounded square like a disk image, slightly inset from the canvas.
    let body = topRect(0.06, 0.04, 0.88, 0.90)
    let bodyPath = roundedRect(body, radius: 0.17 * s)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -0.012 * s), blur: 0.03 * s, color: color(0, 0, 0, 0.35))
    context.addPath(bodyPath)
    context.setFillColor(color(0.86, 0.89, 0.92))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(bodyPath)
    context.clip()
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [color(0.97, 0.98, 0.99), color(0.80, 0.84, 0.88), color(0.70, 0.75, 0.80)] as CFArray,
        locations: [0, 0.6, 1]
    )!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
    // Soft glass sheen across the upper half.
    let sheen = CGGradient(
        colorsSpace: space,
        colors: [color(1, 1, 1, 0.55), color(1, 1, 1, 0)] as CFArray,
        locations: [0, 1]
    )!
    context.drawLinearGradient(sheen, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.midY), options: [])
    context.restoreGState()

    context.addPath(bodyPath)
    context.setStrokeColor(color(0.45, 0.50, 0.56, 0.55))
    context.setLineWidth(0.006 * s)
    context.strokePath()

    // App icon, centered in the upper part of the volume.
    let iconRect = topRect(0.19, 0.07, 0.62, 0.62)
    context.draw(appIcon, in: iconRect)

    // ".dmg" badge.
    let badge = topRect(0.20, 0.665, 0.60, 0.20)
    let badgePath = roundedRect(badge, radius: badge.height * 0.32)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -0.006 * s), blur: 0.014 * s, color: color(0, 0, 0, 0.35))
    context.addPath(badgePath)
    context.setFillColor(color(0.10, 0.36, 0.22))
    context.fillPath()
    context.restoreGState()
    context.addPath(badgePath)
    context.setStrokeColor(color(1, 1, 1, 0.85))
    context.setLineWidth(0.008 * s)
    context.strokePath()

    let fontSize = badge.height * 0.66
    let font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .heavy)
    let text = NSAttributedString(string: ".dmg", attributes: [
        .font: font,
        .foregroundColor: NSColor.white,
        .kern: fontSize * 0.02
    ])
    let line = CTLineCreateWithAttributedString(text)
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    context.saveGState()
    // Core Text draws upright in the default (bottom-left) coordinate system.
    context.textMatrix = .identity
    context.textPosition = CGPoint(
        x: badge.midX - bounds.width / 2 - bounds.minX,
        y: badge.midY - bounds.height / 2 - bounds.minY
    )
    CTLineDraw(line, context)
    context.restoreGState()

    return context.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        FileHandle.standardError.write(Data("Could not write \(url.path)\n".utf8))
        exit(1)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { exit(1) }
}

func scaled(_ image: CGImage, to pixels: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    return context.makeImage()!
}

let master = drawMaster(size: 1024)
let fileManager = FileManager.default
let iconset = fileManager.temporaryDirectory.appendingPathComponent("VolumeIcon-\(UUID().uuidString).iconset", isDirectory: true)
try! fileManager.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fileManager.removeItem(at: iconset) }

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]
for (name, pixels) in entries {
    writePNG(pixels == 1024 ? master : scaled(master, to: pixels), to: iconset.appendingPathComponent(name))
}
if let previewDirectory {
    let dir = URL(fileURLWithPath: previewDirectory, isDirectory: true)
    try! fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
    for (name, pixels) in entries {
        writePNG(pixels == 1024 ? master : scaled(master, to: pixels), to: dir.appendingPathComponent(name))
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", outputPath, iconset.path]
try! iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
