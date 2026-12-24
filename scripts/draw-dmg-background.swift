#!/usr/bin/env swift
// Renders the Glass Solitaire disk-image background: the game's Classic Green felt (same colors,
// radial gradient, vignette and grain as CardTableShaders.metal), two empty-card-slot
// outlines framing the app and Applications icons, frosted pills behind the icon
// labels, and an arrow pointing from the app to Applications.
//
// Usage: draw-dmg-background.swift <out-1x.png> <out-2x.png> [width-pt] [height-pt]
//
// Geometry is shared with build-dmg.sh (points, origin top-left of the Finder content area).

import AppKit
import CoreGraphics
import Foundation

// MARK: - Layout (points)

struct Layout {
    var width: CGFloat = 540
    var height: CGFloat = 380
    var iconSize: CGFloat = 128
    var leftCenterX: CGFloat = 150
    var rightCenterX: CGFloat = 390
    var iconCenterY: CGFloat = 160
    // Offset from the icon center to the Finder label baseline area is not needed; the slot
    // is sized around icon + label extents measured from a real Finder window.
    var slotWidth: CGFloat = 172
    var slotTop: CGFloat = 76
    var slotBottom: CGFloat = 282
    var slotRadius: CGFloat = 16
    var slotLineWidth: CGFloat = 1.5
    var slotStrokeAlpha: CGFloat = 0.42
    // Arrow sits below the icon centers, toward the vertical middle of the card-slot
    // frames (which also enclose the labels): slot middle is (76 + 282) / 2 = 179.
    var arrowCenterY: CGFloat = 179
    var labelPillWidth: CGFloat = 112
    var labelPillHeight: CGFloat = 22
    var labelPillCenterY: CGFloat = 243.5
    var labelPillFillAlpha: CGFloat = 0.22
    var labelPillStrokeAlpha: CGFloat = 0.30
}

// Classic Green from Theme.swift (sRGB components).
let feltBase: (Float, Float, Float) = (0.04, 0.33, 0.22)
let feltHighlight: (Float, Float, Float) = (0.13, 0.48, 0.32)

func fract(_ x: Float) -> Float { x - floor(x) }

func hash21(_ x: Float, _ y: Float) -> Float {
    var px = fract(x * 0.1031)
    var py = fract(y * 0.1031)
    var pz = fract(x * 0.1031)
    let d = px * (py + 33.33) + py * (pz + 33.33) + pz * (px + 33.33)
    px += d; py += d; pz += d
    return fract((px + py) * pz)
}

func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    let t = min(max((x - e0) / (e1 - e0), 0), 1)
    return t * t * (3 - 2 * t)
}

func renderFelt(layout: Layout, scale: Int) -> CGContext {
    let w = Int(layout.width) * scale
    let h = Int(layout.height) * scale
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
    let stride = ctx.bytesPerRow
    let ppp = Float(scale)
    let vpW = Float(layout.width), vpH = Float(layout.height)
    let cx = vpW * 0.5, cy = vpH * 0.5
    let halfDiag = sqrt(cx * cx + cy * cy)
    for py in 0..<h {
        for px in 0..<w {
            // Pixel centers, top-left origin, matching the Metal fragment position.
            let fx = Float(px) + 0.5, fy = Float(py) + 0.5
            let ptx = fx / ppp, pty = fy / ppp
            let dist = sqrt((ptx - cx) * (ptx - cx) + (pty - cy) * (pty - cy))
            let t = min(max((dist - 40) / (980 - 40), 0), 1)
            var c = (
                feltHighlight.0 + (feltBase.0 - feltHighlight.0) * t,
                feltHighlight.1 + (feltBase.1 - feltHighlight.1) * t,
                feltHighlight.2 + (feltBase.2 - feltHighlight.2) * t
            )
            let nx = (ptx - cx) / halfDiag, ny = (pty - cy) / halfDiag
            let v = smoothstep(0.55, 1.25, sqrt(nx * nx + ny * ny))
            let shade = 1 - 0.10 * v
            c.0 *= shade; c.1 *= shade; c.2 *= shade
            let g = (hash21(floor(fx), floor(fy)) - 0.5) * 0.018
            c.0 += g; c.1 += g; c.2 += g
            let d1 = hash21(fx + 17, fy + 59)
            let d2 = hash21(fx + 91, fy + 7)
            let dither = (d1 + d2 - 1) / 255
            c.0 += dither; c.1 += dither; c.2 += dither
            let o = py * stride + px * 4
            data[o] = UInt8(min(max(c.0, 0), 1) * 255 + 0.5)
            data[o + 1] = UInt8(min(max(c.1, 0), 1) * 255 + 0.5)
            data[o + 2] = UInt8(min(max(c.2, 0), 1) * 255 + 0.5)
            data[o + 3] = 255
        }
    }
    return ctx
}

func drawDecorations(ctx: CGContext, layout L: Layout, scale: Int) {
    let s = CGFloat(scale)
    // Flip to a top-left origin in points.
    ctx.saveGState()
    ctx.scaleBy(x: s, y: s)
    ctx.translateBy(x: 0, y: L.height)
    ctx.scaleBy(x: 1, y: -1)

    // Subtle frosted-glass pills behind the Finder labels ("Glass Solitaire.app", "Applications").
    // Kept light and translucent so black labels (Light Mode) gain contrast while white
    // labels (Dark Mode) stay readable. Label extents measured from a real Finder window:
    // labels span about y 238...249 pt, centered on each icon column.
    for cx in [L.leftCenterX, L.rightCenterX] {
        let pill = CGRect(x: cx - L.labelPillWidth / 2, y: L.labelPillCenterY - L.labelPillHeight / 2,
                          width: L.labelPillWidth, height: L.labelPillHeight)
        let radius = L.labelPillHeight / 2
        let path = CGPath(roundedRect: pill, cornerWidth: radius, cornerHeight: radius, transform: nil)

        // Frosted fill.
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: L.labelPillFillAlpha))
        ctx.fillPath()
        ctx.restoreGState()

        // Thin glass rim, slightly brighter at the top edge.
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: pill.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: L.labelPillStrokeAlpha))
        ctx.setLineWidth(1)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Card-slot outlines.
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: L.slotStrokeAlpha))
    ctx.setLineWidth(L.slotLineWidth)
    for cx in [L.leftCenterX, L.rightCenterX] {
        let rect = CGRect(x: cx - L.slotWidth / 2, y: L.slotTop,
                          width: L.slotWidth, height: L.slotBottom - L.slotTop)
            .insetBy(dx: L.slotLineWidth / 2, dy: L.slotLineWidth / 2)
        let path = CGPath(roundedRect: rect, cornerWidth: L.slotRadius, cornerHeight: L.slotRadius, transform: nil)
        ctx.addPath(path)
        ctx.strokePath()
    }

    // Arrow from the left slot to the right slot, vertically centered on the icons.
    let leftEdge = L.leftCenterX + L.slotWidth / 2
    let rightEdge = L.rightCenterX - L.slotWidth / 2
    let gap = rightEdge - leftEdge
    let arrowLen = min(72, gap - 36)
    let x0 = (leftEdge + rightEdge) / 2 - arrowLen / 2
    let x1 = x0 + arrowLen
    let y = L.arrowCenterY
    let headLen: CGFloat = 20
    let headHalf: CGFloat = 13
    let shaftHalf: CGFloat = 3.5

    func arrowPath(dx: CGFloat, dy: CGFloat) -> CGPath {
        let p = CGMutablePath()
        // Shaft with a softly rounded tail.
        p.move(to: CGPoint(x: x0 + shaftHalf + dx, y: y - shaftHalf + dy))
        p.addLine(to: CGPoint(x: x1 - headLen + dx, y: y - shaftHalf + dy))
        p.addLine(to: CGPoint(x: x1 - headLen + dx, y: y - headHalf + dy))
        p.addLine(to: CGPoint(x: x1 + dx, y: y + dy))
        p.addLine(to: CGPoint(x: x1 - headLen + dx, y: y + headHalf + dy))
        p.addLine(to: CGPoint(x: x1 - headLen + dx, y: y + shaftHalf + dy))
        p.addLine(to: CGPoint(x: x0 + shaftHalf + dx, y: y + shaftHalf + dy))
        p.addArc(center: CGPoint(x: x0 + shaftHalf + dx, y: y + dy), radius: shaftHalf,
                 startAngle: .pi / 2, endAngle: 3 * .pi / 2, clockwise: false)
        p.closeSubpath()
        return p
    }

    // Soft shadow so the arrow reads on the lighter center of the felt.
    ctx.saveGState()
    ctx.addPath(arrowPath(dx: 0, dy: 1.5))
    ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.22))
    ctx.setShadow(offset: .zero, blur: 4, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.25))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(arrowPath(dx: 0, dy: 0))
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.90))
    ctx.fillPath()

    ctx.restoreGState()

    ctx.restoreGState()
}

func writePNG(_ image: CGImage, to path: String, dpi: Int) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    let pointsPerInch = 72.0
    let pixels = CGFloat(image.width)
    let points = pixels * pointsPerInch / CGFloat(dpi)
    rep.size = NSSize(width: points, height: CGFloat(image.height) * pointsPerInch / CGFloat(dpi))
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "dmg", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try png.write(to: URL(fileURLWithPath: path))
}

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("usage: draw-dmg-background.swift <out-1x.png> <out-2x.png> [width-pt] [height-pt]\n".data(using: .utf8)!)
    exit(2)
}
var layout = Layout()
if args.count >= 5, let w = Double(args[3]), let h = Double(args[4]) {
    layout.width = CGFloat(w)
    layout.height = CGFloat(h)
}
for (scale, path) in [(1, args[1]), (2, args[2])] {
    let ctx = renderFelt(layout: layout, scale: scale)
    drawDecorations(ctx: ctx, layout: layout, scale: scale)
    try writePNG(ctx.makeImage()!, to: path, dpi: 72 * scale)
}
