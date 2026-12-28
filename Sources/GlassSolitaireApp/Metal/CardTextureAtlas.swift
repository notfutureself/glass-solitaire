import AppKit
import CoreGraphics
import Metal
import GlassSolitaireEngine
import SwiftUI

/// Slice layout for the playing-card texture2d_array.
enum CardSliceLayout {
    static let faceCount = 52
    static let backSlice: UInt32 = 52
    static let coveredSuitStart: UInt32 = 53
    static let totalSlices = 57

    static func faceSlice(suit: Suit, rank: Rank) -> UInt32 {
        UInt32(suit.rawValue * 13 + (rank.rawValue - 1))
    }

    static func coveredSuitSlice(suit: Suit) -> UInt32 {
        coveredSuitStart + UInt32(suit.rawValue)
    }
}

/// Packs all 52 card faces, the card back, and optional covered-suit overlays into a single
/// MTLTextureType.type2DArray (bgra8Unorm_srgb) with GPU-generated mipmaps.
///
/// Using a 2D texture array instead of a packed 2D atlas isolates every card in its own slice,
/// eliminating mipmap bleeding between neighboring cards under scaling, rotation, and anisotropic
/// filtering.
@MainActor
final class CardTextureAtlas {
    let key: CardAtlasKey
    let texture: MTLTexture
    let sliceWidth: Int
    let sliceHeight: Int
    let hasCoveredSuitOverlays: Bool
    let usesPaperBorder: Bool
    let usesLiquidGlass: Bool

    init(
        key: CardAtlasKey,
        texture: MTLTexture,
        sliceWidth: Int,
        sliceHeight: Int,
        hasCoveredSuitOverlays: Bool,
        usesPaperBorder: Bool,
        usesLiquidGlass: Bool = false
    ) {
        self.key = key
        self.texture = texture
        self.sliceWidth = sliceWidth
        self.sliceHeight = sliceHeight
        self.hasCoveredSuitOverlays = hasCoveredSuitOverlays
        self.usesPaperBorder = usesPaperBorder
        self.usesLiquidGlass = usesLiquidGlass
    }

    static func sliceDimensions(backingScale: Int) -> (width: Int, height: Int) {
        // CardMetrics.design is 86 x 120 pt. 4x design (344 x 480 px) stays crisp on 2x Retina
        // displays even when cards scale up on large windows, while keeping VRAM around ~50 MB.
        let multiplier = max(3, min(backingScale * 2, 6))
        let width = Int((CardMetrics.design.width * CGFloat(multiplier)).rounded())
        let height = Int((CardMetrics.design.height * CGFloat(multiplier)).rounded())
        return (width, height)
    }

    static func cacheKey(
        cardsetID: String,
        cardset: CardsetInfo?,
        theme: FeltTheme,
        backingScale: CGFloat
    ) -> CardAtlasKey {
        let scale = max(1, min(Int(backingScale.rounded()), 3))
        // External bitmap cardsets with their own back image do not depend on the felt theme.
        let isLiquidGlass = AppearanceID.isLiquidGlassCardset(cardsetID)
        let usesThemedBack = !isLiquidGlass && (cardsetID == AppearanceID.builtinCardset
            || cardsetID == AppearanceID.classicCardset
            || cardset == nil)
        return CardAtlasKey(
            cardsetID: cardsetID,
            backTheme: usesThemedBack ? theme : .lawn,
            backingScale: scale
        )
    }

    static func build(
        device: MTLDevice,
        commandQueue: MTLCommandQueue,
        cardsetID: String,
        cardset: CardsetInfo?,
        classicDeckURL: URL?,
        friscoDeckURL: URL? = nil,
        art: CardArt,
        theme: FeltTheme,
        backingScale: CGFloat
    ) -> CardTextureAtlas? {
        let key = cacheKey(cardsetID: cardsetID, cardset: cardset, theme: theme, backingScale: backingScale)
        let (width, height) = sliceDimensions(backingScale: key.backingScale)
        let mipCount = Int(floor(log2(Double(max(width, height))))) + 1

        let desc = MTLTextureDescriptor()
        desc.textureType = .type2DArray
        desc.pixelFormat = .bgra8Unorm_srgb
        desc.width = width
        desc.height = height
        desc.arrayLength = CardSliceLayout.totalSlices
        desc.mipmapLevelCount = max(1, mipCount)
        desc.storageMode = .shared
        desc.usage = .shaderRead

        guard let texture = device.makeTexture(descriptor: desc),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            return nil
        }

        let bytesPerRow = width * 4
        let bytesPerImage = bytesPerRow * height
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: space,
            bitmapInfo: bitmapInfo
        ), let data = ctx.data else {
            return nil
        }

        let isCathedrale = AppearanceID.isCathedraleCardset(cardsetID)
        let sfVariation = FriscoVariation.from(cardsetID: cardsetID)
        let isFrisco = !isCathedrale && sfVariation != nil && friscoDeckURL != nil
        let isLiquidGlass = isFrisco || isCathedrale
        let isClassic = !isLiquidGlass && cardsetID == AppearanceID.classicCardset && classicDeckURL != nil
        let isExternal = !isLiquidGlass && !isClassic && cardsetID != AppearanceID.builtinCardset && cardset != nil
        let size = CGSize(width: CGFloat(width), height: CGFloat(height))
        let scale = size.width / CardMetrics.design.width

        func uploadSlice(_ slice: Int) {
            texture.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                slice: slice,
                withBytes: data,
                bytesPerRow: bytesPerRow,
                bytesPerImage: bytesPerImage
            )
        }

        func drawInFlippedContext(_ body: (CGContext) -> Void) {
            ctx.clear(CGRect(origin: .zero, size: size))
            ctx.saveGState()
            ctx.translateBy(x: 0, y: size.height)
            ctx.scaleBy(x: 1, y: -1)
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
            let previous = NSGraphicsContext.current
            NSGraphicsContext.current = nsCtx
            body(ctx)
            NSGraphicsContext.current = previous
            ctx.restoreGState()
        }

        // 1. All 52 faces (slices 0..51).
        for suit in Suit.allCases {
            for rank in Rank.allCases {
                let slice = Int(CardSliceLayout.faceSlice(suit: suit, rank: rank))
                drawInFlippedContext { ctx in
                    if isCathedrale {
                        CathedraleDeck.drawFace(suit: suit, rank: rank, in: ctx, size: size)
                    } else if isFrisco, let sfVariation, let friscoDeckURL,
                       let image = art.image(at: FriscoDeck.faceURL(rank: rank, suit: suit, variation: sfVariation, in: friscoDeckURL)) {
                        // Centered and slightly smaller so the margins match the Classic deck.
                        let faceRect = FriscoDeck.faceContentRect(in: size)
                        drawTransparentLayer(image: image, in: faceRect)
                        // Corner ranks in Apple New York Bold, drawn at runtime (no font files bundled).
                        FriscoCornerIndices.replaceCornerRanks(
                            in: ctx, rank: rank, suit: suit, deckURL: friscoDeckURL, contentRect: faceRect
                        )
                    } else if isClassic, let classicDeckURL,
                              let image = art.image(at: ClassicDeck.faceURL(rank: rank, suit: suit, in: classicDeckURL)) {
                        drawClassicFace(image: image, in: ctx, size: size, scale: scale)
                    } else if isExternal, let cardset,
                              let image = art.image(at: cardset.faceURL(rank: rank, suit: suit)) {
                        drawBitmapCard(image: image, in: size)
                    } else {
                        drawVectorFace(suit: suit, rank: rank, in: ctx, size: size, scale: scale)
                    }
                }
                uploadSlice(slice)
            }
        }

        // 2. Card back (slice 52).
        drawInFlippedContext { ctx in
            if isCathedrale {
                CathedraleDeck.drawBack(in: ctx, size: size)
            } else if isFrisco, let friscoDeckURL,
               let back = art.image(at: FriscoDeck.backURL(in: friscoDeckURL)) {
                drawTransparentLayer(image: back, in: CGRect(origin: .zero, size: size))
            } else if isExternal, let cardset, let back = art.image(at: cardset.backURL) {
                drawBitmapCard(image: back, in: size)
            } else {
                drawVectorBack(theme: theme, in: ctx, size: size, scale: scale)
            }
        }
        uploadSlice(Int(CardSliceLayout.backSlice))

        // 3. Optional ClassicDeck covered top-right suit marks (slices 53..56).
        for suit in Suit.allCases {
            let slice = Int(CardSliceLayout.coveredSuitSlice(suit: suit))
            drawInFlippedContext { ctx in
                if isClassic {
                    drawCoveredSuitMark(suit: suit, in: ctx, size: size, scale: scale, usePaperShadow: true)
                } else if isCathedrale {
                    CathedraleDeck.drawCoveredSuitMark(suit: suit, in: ctx, size: size)
                } else if isFrisco {
                    drawCoveredSuitMark(suit: suit, in: ctx, size: size, scale: scale, usePaperShadow: false)
                }
            }
            uploadSlice(slice)
        }

        // 4. Generate full mipmap chain on the GPU for crisp scaling and anisotropic filtering.
        // Committed on the shared MTLCommandQueue so Metal orders it strictly before any
        // subsequent render pass without stalling the main thread.
        if texture.mipmapLevelCount > 1,
           let buffer = commandQueue.makeCommandBuffer(),
           let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            buffer.commit()
        }

        return CardTextureAtlas(
            key: key,
            texture: texture,
            sliceWidth: width,
            sliceHeight: height,
            hasCoveredSuitOverlays: isClassic || isLiquidGlass,
            usesPaperBorder: !isExternal && !isLiquidGlass,
            usesLiquidGlass: isLiquidGlass
        )
    }

    /// Re-rasterizes and uploads only the card back slice (slice 52) when only the felt theme
    /// changed, reusing the existing 57-slice MTLTexture and regenerating mipmaps asynchronously.
    func updateBack(
        commandQueue: MTLCommandQueue,
        cardsetID: String,
        cardset: CardsetInfo?,
        classicDeckURL: URL?,
        friscoDeckURL: URL? = nil,
        art: CardArt,
        theme: FeltTheme,
        backingScale: CGFloat
    ) -> CardTextureAtlas? {
        let newKey = Self.cacheKey(cardsetID: cardsetID, cardset: cardset, theme: theme, backingScale: backingScale)
        guard newKey.cardsetID == key.cardsetID, newKey.backingScale == key.backingScale else {
            return nil
        }
        let width = sliceWidth
        let height = sliceHeight
        let bytesPerRow = width * 4
        let bytesPerImage = bytesPerRow * height
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: space,
                  bitmapInfo: bitmapInfo
              ),
              let data = ctx.data else {
            return nil
        }

        let isCathedrale = AppearanceID.isCathedraleCardset(cardsetID)
        let sfVariation = FriscoVariation.from(cardsetID: cardsetID)
        let isFrisco = !isCathedrale && sfVariation != nil && friscoDeckURL != nil
        let isLiquidGlass = isFrisco || isCathedrale
        let isClassic = !isLiquidGlass && cardsetID == AppearanceID.classicCardset && classicDeckURL != nil
        let isExternal = !isLiquidGlass && !isClassic && cardsetID != AppearanceID.builtinCardset && cardset != nil
        let size = CGSize(width: CGFloat(width), height: CGFloat(height))
        let scale = size.width / CardMetrics.design.width

        ctx.clear(CGRect(origin: .zero, size: size))
        ctx.saveGState()
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = nsCtx
        if isCathedrale {
            CathedraleDeck.drawBack(in: ctx, size: size)
        } else if isFrisco, let friscoDeckURL,
           let back = art.image(at: FriscoDeck.backURL(in: friscoDeckURL)) {
            Self.drawTransparentLayer(image: back, in: CGRect(origin: .zero, size: size))
        } else if isExternal, let cardset, let back = art.image(at: cardset.backURL) {
            Self.drawBitmapCard(image: back, in: size)
        } else {
            Self.drawVectorBack(theme: theme, in: ctx, size: size, scale: scale)
        }
        NSGraphicsContext.current = previous
        ctx.restoreGState()

        texture.replace(
            region: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0,
            slice: Int(CardSliceLayout.backSlice),
            withBytes: data,
            bytesPerRow: bytesPerRow,
            bytesPerImage: bytesPerImage
        )

        if texture.mipmapLevelCount > 1,
           let buffer = commandQueue.makeCommandBuffer(),
           let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            buffer.commit()
        }

        return CardTextureAtlas(
            key: newKey,
            texture: texture,
            sliceWidth: sliceWidth,
            sliceHeight: sliceHeight,
            hasCoveredSuitOverlays: hasCoveredSuitOverlays,
            usesPaperBorder: usesPaperBorder,
            usesLiquidGlass: usesLiquidGlass
        )
    }

    // MARK: - Rasterizers

    private static let paperColor = NSColor(srgbRed: 0.99, green: 0.98, blue: 0.96, alpha: 1)

    private static func inkColor(for suit: Suit) -> NSColor {
        suit.isRed
            ? NSColor(srgbRed: 0.76, green: 0.09, blue: 0.16, alpha: 1)
            : NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1)
    }

    private static func drawTransparentLayer(image: NSImage, in rect: CGRect) {
        image.draw(
            in: rect,
            from: .zero,
            operation: .copy,
            fraction: 1.0,
            respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        )
    }

    private static func drawBitmapCard(image: NSImage, in size: CGSize) {
        image.draw(
            in: CGRect(origin: .zero, size: size),
            from: .zero,
            operation: .copy,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        )
    }

    private static func drawClassicFace(image: NSImage, in ctx: CGContext, size: CGSize, scale: CGFloat) {
        ctx.setFillColor(paperColor.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        let padX = 5 * scale
        let padY = 4 * scale
        let avail = CGRect(x: padX, y: padY, width: size.width - padX * 2, height: size.height - padY * 2)
        let imgSize = image.size
        guard imgSize.width > 0, imgSize.height > 0 else { return }
        let fit = min(avail.width / imgSize.width, avail.height / imgSize.height)
        let w = imgSize.width * fit
        let h = imgSize.height * fit
        let target = CGRect(
            x: avail.midX - w * 0.5,
            y: avail.midY - h * 0.5,
            width: w,
            height: h
        )
        image.draw(
            in: target,
            from: .zero,
            operation: .sourceOver,
            fraction: 1,
            respectFlipped: true,
            hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
        )
    }

    private static func drawCoveredSuitMark(
        suit: Suit,
        in ctx: CGContext,
        size: CGSize,
        scale: CGFloat,
        usePaperShadow: Bool = true
    ) {
        let font = NSFont.systemFont(ofSize: 13 * scale, weight: .bold)
        let ink = inkColor(for: suit)
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ink
        ]
        if usePaperShadow {
            let shadow = NSShadow()
            shadow.shadowColor = paperColor
            shadow.shadowBlurRadius = scale
            shadow.shadowOffset = .zero
            attrs[.shadow] = shadow
        }
        let str = NSAttributedString(string: suit.symbol, attributes: attrs)
        let strSize = str.size()
        let x = size.width - 4 * scale - strSize.width
        let y = 1 * scale
        str.draw(at: CGPoint(x: x, y: y))
    }

    private static func drawVectorFace(suit: Suit, rank: Rank, in ctx: CGContext, size: CGSize, scale: CGFloat) {
        ctx.setFillColor(paperColor.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        let ink = inkColor(for: suit)

        // Corners
        let rankSize: CGFloat = (rank == .ten ? 12 : 15) * scale
        let rankFont: NSFont = {
            let base = NSFont.systemFont(ofSize: rankSize, weight: .bold)
            if let desc = base.fontDescriptor.withDesign(.rounded), let rounded = NSFont(descriptor: desc, size: rankSize) {
                return rounded
            }
            return base
        }()
        let suitFont = NSFont.systemFont(ofSize: 12 * scale, weight: .regular)
        let cornerSuitFont = NSFont.systemFont(ofSize: 15 * scale, weight: .bold)
        let rankStr = NSAttributedString(string: rank.symbol, attributes: [.font: rankFont, .foregroundColor: ink])
        let suitStr = NSAttributedString(string: suit.symbol, attributes: [.font: suitFont, .foregroundColor: ink])
        let cornerSuitStr = NSAttributedString(string: suit.symbol, attributes: [.font: cornerSuitFont, .foregroundColor: ink])

        let inset = 7 * scale
        rankStr.draw(at: CGPoint(x: inset, y: 5 * scale))
        suitStr.draw(at: CGPoint(x: inset, y: 21 * scale))
        let cornerSuitSize = cornerSuitStr.size()
        cornerSuitStr.draw(at: CGPoint(x: size.width - inset - cornerSuitSize.width, y: 5 * scale))

        // Bottom-right inverted rank + suit
        ctx.saveGState()
        ctx.translateBy(x: size.width - inset, y: size.height - 5 * scale)
        ctx.rotate(by: .pi)
        rankStr.draw(at: .zero)
        suitStr.draw(at: CGPoint(x: 0, y: 16 * scale))
        ctx.restoreGState()

        // Bottom-left inverted corner suit
        ctx.saveGState()
        ctx.translateBy(x: inset, y: size.height - 5 * scale)
        ctx.rotate(by: .pi)
        cornerSuitStr.draw(at: CGPoint(x: -cornerSuitSize.width, y: 0))
        ctx.restoreGState()

        switch rank {
        case .jack, .queen, .king:
            drawVectorCourt(suit: suit, rank: rank, ink: ink, in: ctx, size: size, scale: scale)
        default:
            drawVectorPips(suit: suit, rank: rank, ink: ink, in: ctx, size: size, scale: scale)
        }
    }

    private static func drawVectorCourt(suit: Suit, rank: Rank, ink: NSColor, in ctx: CGContext, size: CGSize, scale: CGFloat) {
        let panel = CGRect(x: 16 * scale, y: 28 * scale, width: size.width - 32 * scale, height: size.height - 48 * scale)
        let outerPath = CGPath(roundedRect: panel, cornerWidth: 8 * scale, cornerHeight: 8 * scale, transform: nil)
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.4 * scale)
        ctx.addPath(outerPath)
        ctx.strokePath()

        let innerPanel = panel.insetBy(dx: 4 * scale, dy: 4 * scale)
        let innerPath = CGPath(roundedRect: innerPanel, cornerWidth: 6 * scale, cornerHeight: 6 * scale, transform: nil)
        ctx.setStrokeColor(ink.withAlphaComponent(0.65).cgColor)
        ctx.setLineWidth(0.8 * scale)
        ctx.addPath(innerPath)
        ctx.strokePath()

        let mid = CGPoint(x: panel.midX, y: panel.midY)
        let diamond = CGMutablePath()
        diamond.move(to: CGPoint(x: mid.x, y: panel.minY + 10 * scale))
        diamond.addLine(to: CGPoint(x: panel.maxX - 8 * scale, y: mid.y))
        diamond.addLine(to: CGPoint(x: mid.x, y: panel.maxY - 10 * scale))
        diamond.addLine(to: CGPoint(x: panel.minX + 8 * scale, y: mid.y))
        diamond.closeSubpath()
        ctx.setFillColor(ink.withAlphaComponent(0.08).cgColor)
        ctx.addPath(diamond)
        ctx.fillPath()
        ctx.setStrokeColor(ink.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(0.8 * scale)
        ctx.addPath(diamond)
        ctx.strokePath()

        let letterSize = 40 * scale
        let letterFont: NSFont = {
            let base = NSFont.systemFont(ofSize: letterSize, weight: .semibold)
            if let desc = base.fontDescriptor.withDesign(.serif), let serif = NSFont(descriptor: desc, size: letterSize) {
                return serif
            }
            return base
        }()
        let suitFont = NSFont.systemFont(ofSize: 14 * scale, weight: .regular)
        drawCentered(rank.symbol, font: letterFont, color: ink, at: mid)
        drawCentered(suit.symbol, font: suitFont, color: ink, at: CGPoint(x: mid.x, y: mid.y - 24 * scale))
        drawCentered(suit.symbol, font: suitFont, color: ink, at: CGPoint(x: mid.x, y: mid.y + 24 * scale))
    }

    private static func drawVectorPips(suit: Suit, rank: Rank, ink: NSColor, in ctx: CGContext, size: CGSize, scale: CGFloat) {
        let fontSize: CGFloat = (rank == .ace ? 42 : (rank == .ten ? 13 : 16)) * scale
        let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        for pip in vectorPips(for: rank) {
            let pt = CGPoint(x: pip.0 * size.width, y: pip.1 * size.height)
            if pip.2 {
                ctx.saveGState()
                ctx.translateBy(x: pt.x, y: pt.y)
                ctx.rotate(by: .pi)
                drawCentered(suit.symbol, font: font, color: ink, at: .zero)
                ctx.restoreGState()
            } else {
                drawCentered(suit.symbol, font: font, color: ink, at: pt)
            }
        }
    }

    private static func drawCentered(_ text: String, font: NSFont, color: NSColor, at center: CGPoint) {
        let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let s = str.size()
        str.draw(at: CGPoint(x: center.x - s.width * 0.5, y: center.y - s.height * 0.5))
    }

    private static func drawVectorBack(theme: FeltTheme, in ctx: CGContext, size: CGSize, scale: CGFloat) {
        let rect = CGRect(origin: .zero, size: size)
        let backColor = NSColor(theme.cardBack).usingColorSpace(.sRGB) ?? NSColor.systemBlue
        let inkColor = NSColor(theme.cardBackInk).usingColorSpace(.sRGB) ?? NSColor.white

        ctx.setFillColor(backColor.cgColor)
        ctx.fill(rect)

        let inner = rect.insetBy(dx: 7 * scale, dy: 7 * scale)
        let innerPath = CGPath(roundedRect: inner, cornerWidth: 6 * scale, cornerHeight: 6 * scale, transform: nil)
        ctx.setStrokeColor(inkColor.withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(1.4 * scale)
        ctx.addPath(innerPath)
        ctx.strokePath()

        ctx.setFillColor(inkColor.withAlphaComponent(0.38).cgColor)
        let step = 12 * scale
        var y = inner.minY + 8 * scale
        var row = 0
        while y < inner.maxY - 6 * scale {
            var x = inner.minX + 8 * scale + (row.isMultiple(of: 2) ? 0 : step * 0.5)
            while x < inner.maxX - 6 * scale {
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: 3.2 * scale, height: 3.2 * scale))
                x += step
            }
            y += step
            row += 1
        }

        let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let diamond = CGMutablePath()
        diamond.move(to: CGPoint(x: center.x, y: center.y - 16 * scale))
        diamond.addLine(to: CGPoint(x: center.x + 12 * scale, y: center.y))
        diamond.addLine(to: CGPoint(x: center.x, y: center.y + 16 * scale))
        diamond.addLine(to: CGPoint(x: center.x - 12 * scale, y: center.y))
        diamond.closeSubpath()
        ctx.setStrokeColor(inkColor.cgColor)
        ctx.setLineWidth(1.3 * scale)
        ctx.addPath(diamond)
        ctx.strokePath()
    }

    private static func vectorPips(for rank: Rank) -> [(CGFloat, CGFloat, Bool)] {
        switch rank {
        case .ace:
            return [(0.50, 0.52, false)]
        case .two:
            return [(0.50, 0.30, false), (0.50, 0.74, true)]
        case .three:
            return [(0.50, 0.30, false), (0.50, 0.52, false), (0.50, 0.74, true)]
        case .four:
            return [(0.32, 0.30, false), (0.68, 0.30, false), (0.32, 0.74, true), (0.68, 0.74, true)]
        case .five:
            return [(0.32, 0.30, false), (0.68, 0.30, false), (0.50, 0.52, false), (0.32, 0.74, true), (0.68, 0.74, true)]
        case .six:
            return [(0.32, 0.30, false), (0.68, 0.30, false), (0.32, 0.52, false), (0.68, 0.52, false), (0.32, 0.74, true), (0.68, 0.74, true)]
        case .seven:
            return [
                (0.32, 0.28, false), (0.68, 0.28, false), (0.50, 0.40, false),
                (0.32, 0.52, false), (0.68, 0.52, false), (0.32, 0.74, true), (0.68, 0.74, true)
            ]
        case .eight:
            return [
                (0.32, 0.26, false), (0.68, 0.26, false), (0.32, 0.42, false), (0.68, 0.42, false),
                (0.32, 0.60, true), (0.68, 0.60, true), (0.32, 0.76, true), (0.68, 0.76, true)
            ]
        case .nine:
            return [
                (0.32, 0.26, false), (0.68, 0.26, false), (0.32, 0.40, false), (0.68, 0.40, false), (0.50, 0.52, false),
                (0.32, 0.64, true), (0.68, 0.64, true), (0.32, 0.78, true), (0.68, 0.78, true)
            ]
        case .ten:
            return [
                (0.32, 0.24, false), (0.68, 0.24, false), (0.50, 0.34, false), (0.32, 0.44, false), (0.68, 0.44, false),
                (0.32, 0.60, true), (0.68, 0.60, true), (0.50, 0.70, true),
                (0.32, 0.80, true), (0.68, 0.80, true)
            ]
        case .jack, .queen, .king:
            return []
        }
    }
}

