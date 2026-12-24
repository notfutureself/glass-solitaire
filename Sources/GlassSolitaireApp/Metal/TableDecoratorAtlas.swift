import AppKit
import CoreText
import Metal
import simd

/// Rasterizes table decorators (empty-slot glyphs and pile count badges) into small
/// premultiplied sRGB textures and packs the ones a frame uses into a texture2d_array.
///
/// Each decorator is rasterized at its native Retina pixel size (points x backing scale),
/// and its quad is the same pixel size snapped to the pixel grid, so the text stays as sharp
/// as the SwiftUI Text it replaces on 1x, 2x, and 3x displays. Textures are cached per
/// style, text, card scale, and backing scale, so a stock count going 24 -> 23 -> 0 only
/// rasterizes a badge once per distinct number.
@MainActor
final class TableDecoratorAtlas {
    struct Key: Hashable {
        var style: TableDecoratorStyle
        var text: String
        /// Card scale rounded to 1/1000 to keep cache keys stable.
        var scaleMilli: Int
        var backingScale: Int
    }

    struct Raster {
        var texture: MTLTexture
        /// Size in points.
        var pointSize: SIMD2<Float>
    }

    struct Packed {
        var texture: MTLTexture
        var instances: [DecoratorInstance]
    }

    private struct PackedKey: Hashable {
        var keys: [Key]
    }

    private let device: MTLDevice
    private var cache: [Key: Raster] = [:]
    private var packedCache: [PackedKey: MTLTexture] = [:]

    init(device: MTLDevice) {
        self.device = device
    }

    /// Number of cached rasters. Tests read this.
    var cachedRasterCount: Int { cache.count }

    static func key(for decorator: TableDecorator, backingScale: Int) -> Key {
        Key(
            style: decorator.style,
            text: decorator.text,
            scaleMilli: Int((decorator.scale * 1000).rounded()),
            backingScale: max(1, backingScale)
        )
    }

    func raster(for decorator: TableDecorator, backingScale: Int) -> Raster? {
        let key = Self.key(for: decorator, backingScale: backingScale)
        if let cached = cache[key] { return cached }
        guard let built = Self.rasterize(decorator, backingScale: key.backingScale, device: device) else { return nil }
        // Bounded cache: badge numbers and glyphs are few, but table scales vary continuously
        // while the window resizes.
        if cache.count > 512 { cache.removeAll() }
        cache[key] = built
        return built
    }

    /// Builds instances for the decorators and one texture array holding their slices, in order.
    /// Quads snap to the drawable pixel grid, using canvasOrigin (canvas origin in view points).
    func pack(_ decorators: [TableDecorator], backingScale: Int, canvasOrigin: SIMD2<Float>) -> Packed? {
        guard !decorators.isEmpty else { return nil }
        let scale = Float(max(1, backingScale))
        var rasters: [Raster] = []
        var keys: [Key] = []
        var kept: [TableDecorator] = []
        for decorator in decorators where !decorator.text.isEmpty {
            guard let raster = raster(for: decorator, backingScale: backingScale) else { continue }
            rasters.append(raster)
            keys.append(Self.key(for: decorator, backingScale: backingScale))
            kept.append(decorator)
        }
        guard !rasters.isEmpty else { return nil }

        let packedKey = PackedKey(keys: keys)
        let texture: MTLTexture
        if let cached = packedCache[packedKey] {
            texture = cached
        } else {
            let width = rasters.map { $0.texture.width }.max() ?? 1
            let height = rasters.map { $0.texture.height }.max() ?? 1
            let d = MTLTextureDescriptor()
            d.textureType = .type2DArray
            d.pixelFormat = .bgra8Unorm_srgb
            d.width = width
            d.height = height
            d.arrayLength = rasters.count
            d.mipmapLevelCount = 1
            d.storageMode = .shared
            d.usage = .shaderRead
            guard let made = device.makeTexture(descriptor: d) else { return nil }
            for (slice, raster) in rasters.enumerated() {
                let w = raster.texture.width, h = raster.texture.height
                var bytes = [UInt8](repeating: 0, count: w * h * 4)
                bytes.withUnsafeMutableBytes { raw in
                    raster.texture.getBytes(raw.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
                }
                // Top-left aligned inside the slice; the quad uses only the raster's own size,
                // so the unused right and bottom area is never sampled.
                made.replace(
                    region: MTLRegionMake2D(0, 0, w, h),
                    mipmapLevel: 0,
                    slice: slice,
                    withBytes: bytes,
                    bytesPerRow: w * 4,
                    bytesPerImage: w * h * 4
                )
            }
            if packedCache.count > 64 { packedCache.removeAll() }
            packedCache[packedKey] = made
            texture = made
        }

        var instances: [DecoratorInstance] = []
        instances.reserveCapacity(kept.count)
        for (slice, decorator) in kept.enumerated() {
            let size = rasters[slice].pointSize
            let origin = decorator.center - size * 0.5 + canvasOrigin
            let snapped = SIMD2<Float>((origin.x * scale).rounded() / scale, (origin.y * scale).rounded() / scale) - canvasOrigin
            var instance = DecoratorInstance()
            instance.center = snapped + size * 0.5
            instance.size = size
            instance.sliceIndex = UInt32(slice)
            // Smaller rasters sit top-left in a larger slice; limit the UV range to their texels.
            instance.uvMax = SIMD2(
                Float(rasters[slice].texture.width) / Float(texture.width),
                Float(rasters[slice].texture.height) / Float(texture.height)
            )
            instances.append(instance)
        }
        return Packed(texture: texture, instances: instances)
    }

    // MARK: Rasterizers

    static func font(for style: TableDecoratorStyle, text: String, scale: CGFloat) -> NSFont {
        switch style {
        case .slotSymbol:
            // Matches .font(.system(size: (symbol.count > 1 ? 18 : 26) * scale, weight: .semibold, design: .serif)).
            let size = (text.count > 1 ? 18 : 26) * scale
            let base = NSFont.systemFont(ofSize: size, weight: .semibold)
            if let serif = base.fontDescriptor.withDesign(.serif), let font = NSFont(descriptor: serif, size: size) {
                return font
            }
            return base
        case .pileBadge:
            // Matches .font(.system(size: max(9, 11 * scale), weight: .semibold)).
            return NSFont.systemFont(ofSize: max(9, 11 * scale), weight: .semibold)
        }
    }

    private static func rasterize(_ decorator: TableDecorator, backingScale: Int, device: MTLDevice) -> Raster? {
        let scale = CGFloat(decorator.scale)
        let backing = CGFloat(backingScale)
        let font = font(for: decorator.style, text: decorator.text, scale: scale)
        let color: NSColor = decorator.style == .slotSymbol
            ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.62)
            : NSColor.white
        let string = NSAttributedString(string: decorator.text, attributes: [.font: font, .foregroundColor: color])
        // SwiftUI lays Text out at its typographic size (advance width, ascender + descender).
        let line = CTLineCreateWithAttributedString(string)
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let textSize = CGSize(width: advance, height: ascent + descent)

        var pointSize: CGSize
        switch decorator.style {
        case .slotSymbol:
            pointSize = textSize
        case .pileBadge:
            pointSize = CGSize(
                width: textSize.width + 2 * 5 * scale,
                height: textSize.height + 2 * 1 * scale
            )
        }
        // One point of margin so antialiased edges are never clipped.
        let margin: CGFloat = 1
        pointSize.width += margin * 2
        pointSize.height += margin * 2

        let width = max(1, Int((pointSize.width * backing).rounded(.up)))
        let height = max(1, Int((pointSize.height * backing).rounded(.up)))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: space,
                  bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
              ), let data = ctx.data else { return nil }
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.scaleBy(x: backing, y: backing)
        let canvas = CGSize(width: CGFloat(width) / backing, height: CGFloat(height) / backing)

        if decorator.style == .pileBadge {
            let rect = CGRect(
                x: margin,
                y: margin,
                width: canvas.width - margin * 2,
                height: canvas.height - margin * 2
            )
            ctx.setFillColor(NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.5).cgColor)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2, transform: nil))
            ctx.fillPath()
        }

        // Core Text draws y-up, and the bitmap's first memory row is the top, same as Metal.
        ctx.textPosition = CGPoint(
            x: (canvas.width - advance) / 2,
            y: (canvas.height - (ascent + descent)) / 2 + descent
        )
        CTLineDraw(line, ctx)

        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        td.usage = .shaderRead
        td.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: td) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: data, bytesPerRow: width * 4)
        return Raster(
            texture: texture,
            pointSize: SIMD2(Float(canvas.width), Float(canvas.height))
        )
    }
}
