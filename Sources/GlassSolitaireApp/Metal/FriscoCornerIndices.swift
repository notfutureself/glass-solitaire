import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import GlassSolitaireEngine

/// Replaces the printed corner rank glyphs on Frisco Liquid Glass faces with
/// Apple New York Bold, drawn at runtime with Core Text.
///
/// No Apple font file and no pre-rasterized Apple-font image ships in the repository: the
/// serif face is requested from the system at runtime through
/// `NSFont.systemFont(ofSize:weight:.bold).fontDescriptor.withDesign(.serif)`.
/// The old corner ranks are removed with grayscale masks derived from the CC0 artwork
/// (`FriscoDeck/rank_masks`), so the suit pips and court artwork stay untouched.
enum FriscoCornerIndices {
    /// Apple New York Bold at the requested size (system serif design).
    static func newYorkBold(ofSize size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        guard let descriptor = base.fontDescriptor.withDesign(.serif),
              let font = NSFont(descriptor: descriptor, size: size) else {
            return base
        }
        return font
    }

    /// PostScript name of the runtime font, for tests.
    static var resolvedFontName: String { newYorkBold(ofSize: 24).fontName }

    /// Clears the old corner ranks in `ctx` (bitmap rows stored top first) and draws
    /// New York Bold ranks in the same places and ink color.
    static func replaceCornerRanks(
        in ctx: CGContext,
        rank: Rank,
        suit: Suit,
        deckURL: URL,
        contentRect: CGRect? = nil
    ) {
        guard let data = ctx.data else { return }
        let width = ctx.width
        let height = ctx.height
        guard width > 0, height > 0, ctx.bitsPerPixel == 32 else { return }
        let maskURL = FriscoDeck.rankMaskURL(rank: rank, suit: suit, in: deckURL)
        // The mask follows the face artwork, which may be drawn centered and scaled down.
        let maskRect = contentRect ?? CGRect(x: 0, y: 0, width: width, height: height)
        guard let mask = grayscaleMask(at: maskURL, width: width, height: height, in: maskRect) else { return }

        let bytesPerRow = ctx.bytesPerRow
        let pixels = data.assumingMemoryBound(to: UInt8.self)

        var boxes: [CGRect] = []
        for corner in 0..<2 {
            let x0 = corner == 0 ? 0 : width / 2
            let x1 = corner == 0 ? width / 2 : width
            let y0 = corner == 0 ? 0 : height / 2
            let y1 = corner == 0 ? height / 2 : height
            var minX = width, minY = height, maxX = -1, maxY = -1
            for y in y0..<y1 {
                for x in x0..<x1 where mask[y * width + x] > 96 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                }
            }
            if maxX >= minX, maxY >= minY {
                boxes.append(CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
            }
        }
        guard !boxes.isEmpty else { return }

        // Ink color: median-luminance strongly covered glyph pixel (straight sRGB, BGRA memory).
        var samples: [(rgb: SIMD3<Double>, l: Double)] = []
        for y in 0..<height {
            for x in 0..<width where mask[y * width + x] > 200 {
                let o = y * bytesPerRow + x * 4
                let a = Double(pixels[o + 3]) / 255
                guard a > 0.85 else { continue }
                let b = Double(pixels[o]) / 255 / a
                let g = Double(pixels[o + 1]) / 255 / a
                let r = Double(pixels[o + 2]) / 255 / a
                samples.append((SIMD3(r, g, b), 0.2126 * r + 0.7152 * g + 0.0722 * b))
            }
        }
        var ink = SIMD3<Double>(0.12, 0.12, 0.14)
        if !samples.isEmpty {
            samples.sort { $0.l < $1.l }
            ink = samples[samples.count / 2].rgb
        }

        // Erase: dilate the mask slightly (covers bevel and soft halo), soften, then knock the
        // coverage out of the premultiplied pixels. Only the corner index areas can hold mask
        // pixels, so dilate and blur run inside padded corner regions, and the box blur is
        // separated into a horizontal and a vertical pass with a single final integer division,
        // which yields exactly the same bytes as the former full-card 2D blur.
        let radius = max(2, Int((Double(width) / 344.0 * 3.0).rounded()))
        let blurRadius = max(1, radius / 2)
        let rois = cornerRegions(mask, width: width, height: height, padding: radius + blurRadius + 1)
        var dilated = [UInt8](repeating: 0, count: width * height)
        dilate(mask, into: &dilated, width: width, height: height, radius: radius, rois: rois)
        var soft = [UInt8](repeating: 0, count: width * height)
        boxBlur(dilated, into: &soft, width: width, height: height, radius: blurRadius, rois: rois)
        for roi in rois {
            for y in roi.y0..<roi.y1 {
                for x in roi.x0..<roi.x1 {
                    let m = soft[y * width + x]
                    if m == 0 { continue }
                    let keep = 1.0 - min(1.0, Double(m) / 255.0 * 1.25)
                    let o = y * bytesPerRow + x * 4
                    for c in 0..<4 {
                        pixels[o + c] = UInt8(max(0, min(255, (Double(pixels[o + c]) * keep).rounded())))
                    }
                }
            }
        }

        let color = NSColor(srgbRed: ink.x, green: ink.y, blue: ink.z, alpha: 1)
        for box in boxes {
            let bottomRight = box.midY > CGFloat(height) / 2
            drawIndex(rank.symbol, in: box, rotated: bottomRight, color: color)
        }
    }

    private static func drawIndex(_ text: String, in box: CGRect, rotated: Bool, color: NSColor) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        var size = box.height * 1.38
        var line = makeLine(text, size: size, color: color)
        var bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        if bounds.width > box.width * 1.04, bounds.width > 0 {
            size *= (box.width * 1.04) / bounds.width
            line = makeLine(text, size: size, color: color)
            bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        }
        ctx.saveGState()
        // The atlas context is flipped (y down). Work y-up around the old glyph box center.
        ctx.translateBy(x: box.midX, y: box.midY)
        if rotated { ctx.rotate(by: .pi) }
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func makeLine(_ text: String, size: CGFloat, color: NSColor) -> CTLine {
        let font = newYorkBold(ofSize: size)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .kern: text.count > 1 ? -size * 0.03 : 0
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }

    private static func grayscaleMask(at url: URL, width: Int, height: Int, in rect: CGRect) -> [UInt8]? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        var out = [UInt8](repeating: 0, count: width * height)
        let ok: Bool = out.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            ctx.interpolationQuality = .high
            // The mask bitmap stores rows top first, like the flipped atlas context, so the
            // rect maps directly (no vertical flip needed).
            ctx.draw(image, in: rect)
            return true
        }
        return ok ? out : nil
    }

    /// Pixel rectangle, half-open.
    struct Region {
        var x0: Int
        var y0: Int
        var x1: Int
        var y1: Int
    }

    /// Bounding boxes of every non-zero mask pixel in the top-left and bottom-right corner
    /// halves, padded and clamped to the card. Mask pixels outside those halves (none in the
    /// shipped masks) are covered too by scanning the whole card for non-zero pixels and
    /// assigning them to the nearest region, so the result never differs from a full-card pass.
    static func cornerRegions(_ mask: [UInt8], width: Int, height: Int, padding: Int) -> [Region] {
        var minX = width, minY = height, maxX = -1, maxY = -1
        var minX2 = width, minY2 = height, maxX2 = -1, maxY2 = -1
        for y in 0..<height {
            for x in 0..<width where mask[y * width + x] != 0 {
                if x < width / 2 && y < height / 2 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                } else {
                    minX2 = min(minX2, x); maxX2 = max(maxX2, x)
                    minY2 = min(minY2, y); maxY2 = max(maxY2, y)
                }
            }
        }
        var rois: [Region] = []
        if maxX >= 0 {
            rois.append(Region(x0: max(0, minX - padding), y0: max(0, minY - padding), x1: min(width, maxX + padding + 1), y1: min(height, maxY + padding + 1)))
        }
        if maxX2 >= 0 {
            rois.append(Region(x0: max(0, minX2 - padding), y0: max(0, minY2 - padding), x1: min(width, maxX2 + padding + 1), y1: min(height, maxY2 + padding + 1)))
        }
        return rois
    }

    private static func dilate(_ src: [UInt8], into out: inout [UInt8], width: Int, height: Int, radius: Int, rois: [Region]) {
        var tmp = [UInt8](repeating: 0, count: src.count)
        // Horizontal: every row that the vertical pass reads inside a ROI, over columns the ROI
        // can read from (ROI expanded by radius horizontally).
        for roi in rois {
            let vy0 = max(0, roi.y0 - radius), vy1 = min(height, roi.y1 + radius)
            for y in vy0..<vy1 {
                for x in roi.x0..<roi.x1 {
                    var m: UInt8 = 0
                    for k in max(0, x - radius)...min(width - 1, x + radius) {
                        m = max(m, src[y * width + k])
                    }
                    tmp[y * width + x] = m
                }
            }
        }
        for roi in rois {
            for y in roi.y0..<roi.y1 {
                for x in roi.x0..<roi.x1 {
                    var m: UInt8 = 0
                    for k in max(0, y - radius)...min(height - 1, y + radius) {
                        m = max(m, tmp[k * width + x])
                    }
                    out[y * width + x] = m
                }
            }
        }
    }

    /// Separable box blur. Edge windows shrink exactly like the former 2D loop, and the division
    /// happens once at the end, so the truncated integer result is identical.
    private static func boxBlur(_ src: [UInt8], into out: inout [UInt8], width: Int, height: Int, radius: Int, rois: [Region]) {
        guard radius > 0 else {
            for roi in rois {
                for y in roi.y0..<roi.y1 {
                    for x in roi.x0..<roi.x1 { out[y * width + x] = src[y * width + x] }
                }
            }
            return
        }
        var sums = [Int](repeating: 0, count: src.count)
        var counts = [Int](repeating: 0, count: width)
        for x in 0..<width {
            counts[x] = min(width - 1, x + radius) - max(0, x - radius) + 1
        }
        for roi in rois {
            let vy0 = max(0, roi.y0 - radius), vy1 = min(height, roi.y1 + radius)
            for y in vy0..<vy1 {
                for x in roi.x0..<roi.x1 {
                    var sum = 0
                    for k in max(0, x - radius)...min(width - 1, x + radius) {
                        sum += Int(src[y * width + k])
                    }
                    sums[y * width + x] = sum
                }
            }
            for y in roi.y0..<roi.y1 {
                let y0 = max(0, y - radius), y1 = min(height - 1, y + radius)
                let ny = y1 - y0 + 1
                for x in roi.x0..<roi.x1 {
                    var sum = 0
                    for k in y0...y1 {
                        sum += sums[k * width + x]
                    }
                    out[y * width + x] = UInt8(sum / max(counts[x] * ny, 1))
                }
            }
        }
    }
}
