import AppKit
import Metal

// Renders the Glass Solitaire disk-image background with the app's own Metal table renderer:
// the Lawn (Gramado) procedural metallic table, exactly as the game draws it, plus one clean
// arrow pointing from the app icon to the Applications shortcut.
//
// Usage: render-dmg-background <out.png> <width-pt> <height-pt> <scale> <arrow-center-y-pt>
//
// The arrow is centered horizontally. Geometry is shared with build-dmg.sh (points,
// top-left origin of the Finder content area).

@main
struct RenderDMGBackground {
    @MainActor static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 6,
              let widthPt = Double(args[2]), let heightPt = Double(args[3]),
              let scale = Int(args[4]), let arrowY = Double(args[5]) else {
            fputs("usage: render-dmg-background <out.png> <width-pt> <height-pt> <scale> <arrow-center-y-pt>\n", stderr)
            exit(2)
        }
        let renderer = try MetalTableRenderer()
        let uniforms = FeltUniforms.make(theme: .lawn, tile: nil, tileTexture: nil, scale: .tile,
                                         viewportPoints: CGSize(width: widthPt, height: heightPt),
                                         pixelsPerPoint: CGFloat(scale))
        let pixelWidth = Int(widthPt) * scale
        let pixelHeight = Int(heightPt) * scale
        guard let felt = renderer.renderCGImage(uniforms: uniforms, tile: nil, slots: [], cards: [],
                                                cardAtlas: nil, canvasOrigin: .zero, contentClipPixels: nil,
                                                pixelWidth: pixelWidth, pixelHeight: pixelHeight) else {
            fputs("The Metal renderer did not produce the Lawn background.\n", stderr)
            exit(1)
        }
        FileHandle.standardError.write("Metal library: \(renderer.librarySource)\n".data(using: .utf8)!)

        guard let ctx = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            fputs("Could not create the background canvas.\n", stderr)
            exit(1)
        }
        ctx.interpolationQuality = .high
        ctx.draw(felt, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

        // Top-left origin in points.
        let s = CGFloat(scale)
        ctx.saveGState()
        ctx.scaleBy(x: s, y: s)
        ctx.translateBy(x: 0, y: CGFloat(heightPt))
        ctx.scaleBy(x: 1, y: -1)
        drawArrow(ctx: ctx, centerX: CGFloat(widthPt) / 2, centerY: CGFloat(arrowY))
        ctx.restoreGState()

        guard let image = ctx.makeImage() else {
            fputs("Could not finish the background image.\n", stderr)
            exit(1)
        }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = NSSize(width: widthPt, height: heightPt) // 72 dpi at 1x, 144 dpi at 2x
        guard let png = rep.representation(using: .png, properties: [:]) else {
            fputs("PNG encoding failed.\n", stderr)
            exit(1)
        }
        try png.write(to: URL(fileURLWithPath: args[1]))
    }

    /// A slim, softly rounded arrow with a gentle shadow and a hairline rim, so it stays
    /// crisp and legible on the satin Lawn surface without looking heavy.
    @MainActor static func drawArrow(ctx: CGContext, centerX: CGFloat, centerY y: CGFloat) {
        let length: CGFloat = 84
        let x0 = centerX - length / 2
        let x1 = centerX + length / 2
        let headLength: CGFloat = 24
        let headHalf: CGFloat = 13
        let shaftHalf: CGFloat = 3.25
        let neck = x1 - headLength

        let path = CGMutablePath()
        path.move(to: CGPoint(x: x0 + shaftHalf, y: y - shaftHalf))
        path.addLine(to: CGPoint(x: neck, y: y - shaftHalf))
        path.addLine(to: CGPoint(x: neck, y: y - headHalf))
        path.addLine(to: CGPoint(x: x1, y: y))
        path.addLine(to: CGPoint(x: neck, y: y + headHalf))
        path.addLine(to: CGPoint(x: neck, y: y + shaftHalf))
        path.addLine(to: CGPoint(x: x0 + shaftHalf, y: y + shaftHalf))
        // Rounded tail.
        path.addArc(center: CGPoint(x: x0 + shaftHalf, y: y), radius: shaftHalf,
                    startAngle: .pi / 2, endAngle: 3 * .pi / 2, clockwise: false)
        path.closeSubpath()

        // Soft drop shadow (drawn in the flipped space, so a positive dy moves down on screen
        // only if the sign matches; use a symmetric blur instead to stay orientation-agnostic).
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 7, color: CGColor(srgbRed: 0, green: 0.08, blue: 0.03, alpha: 0.55))
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
        ctx.fillPath()
        ctx.restoreGState()

        // Hairline rim in deep green for definition against the lighter middle of the table.
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(srgbRed: 0.02, green: 0.20, blue: 0.10, alpha: 0.35))
        ctx.setLineWidth(0.75)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }
}
