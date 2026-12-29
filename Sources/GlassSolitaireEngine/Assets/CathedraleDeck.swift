import CoreGraphics
import CoreText
import Foundation

/// Color palette mode for the procedural Cathédrale Gothic stained-glass deck.
public enum CathedraleSuitPalette: String, CaseIterable, Sendable, Equatable {
    /// Traditional 2-family cathedral harmony:
    /// Hearts deep ruby, Diamonds ruby-amber, Spades Chartres cobalt blue, Clubs slate-blue.
    case traditional
    /// Optional 4-color cathedral harmony:
    /// Hearts ruby, Diamonds warm amber/gold, Spades Chartres blue, Clubs emerald stained glass.
    case fourColor
}

/// 100% procedural Gothic stained-glass deck ("Cathédrale") rendered with CoreGraphics.
/// Zero external assets or SVGs; design space is 1000 x 1395 (matching CardMetrics.design 86 x 120).
public enum CathedraleDeck {
    public static let designWidth: CGFloat = 1000
    public static let designHeight: CGFloat = 1395
    static let leadWidth: CGFloat = 18.5
    static let outerLeadOffset: CGFloat = 18
    static let frontBorderThickness: CGFloat = 54

    /// Corner medallion geometry in design space (top-left; bottom-right is rotated 180°).
    /// Elongated height with generous vertical separation so descenders like 'Q' never touch the suit pip.
    public static let medallionX: CGFloat = 20
    public static let medallionY: CGFloat = 20
    public static let medallionWidth: CGFloat = 196
    public static let medallionHeight: CGFloat = 338
    public static let medallionRankCenterY: CGFloat = 20 + 96
    public static let medallionSuitCenterY: CGFloat = 20 + 242
    public static let medallionRankFontSizeSingle: CGFloat = 164
    public static let medallionRankFontSizeTen: CGFloat = 144
    public static let medallionSuitGlyphSize: CGFloat = 86

    // MARK: - Public rendering entry points

    /// Draws one card face into a flipped (y-down) CoreGraphics context of the given pixel size.
    public static func drawFace(
        suit: Suit,
        rank: Rank,
        palette: CathedraleSuitPalette = .traditional,
        in ctx: CGContext,
        size: CGSize
    ) {
        let art = buildFaceArt(suit: suit, rank: rank, palette: palette)
        renderArt(art, rankLabel: rankLabel(for: rank), suit: suit, palette: palette, in: ctx, size: size)
    }

    /// Draws the symmetric Gothic Rose Window card back into a flipped (y-down) CoreGraphics context.
    public static func drawBack(in ctx: CGContext, size: CGSize) {
        let art = buildRoseWindowBack()
        renderArt(art, rankLabel: nil, suit: nil, palette: .traditional, in: ctx, size: size)
    }

    /// Draws the top-right covered-card suit overlay for Compact / Normal tableau cascades.
    public static func drawCoveredSuitMark(
        suit: Suit,
        palette: CathedraleSuitPalette = .traditional,
        in ctx: CGContext,
        size: CGSize
    ) {
        let scaleX = size.width / designWidth
        let scaleY = size.height / designHeight
        ctx.saveGState()
        ctx.scaleBy(x: scaleX, y: scaleY)

        // Compact pale-glass shield in the top-right corner so covered cards remain unmistakably readable.
        let cx: CGFloat = designWidth - 110
        let cy: CGFloat = 114
        let shield = circle(cx, cy, 66)
        let pane = Pane(path: shield, color: CathedralePalette.medallionIvory, kind: .pale, softEdge: true, seedSalt: 9101)
        drawGlass(ctx, pane)
        drawLead(ctx, [shield], width: leadWidth * 0.72)

        let ink = suitColors(for: suit, palette: palette).ink
        drawSuitGlyph(ctx, suit: suit, cx: cx, cy: cy, size: 78, color: ink, flip: false)
        ctx.restoreGState()
    }

    /// Renders a standalone CGImage for headless testing or SwiftUI previews.
    public static func makeFaceImage(
        suit: Suit,
        rank: Rank,
        palette: CathedraleSuitPalette = .traditional,
        width: Int = 344,
        height: Int = 480
    ) -> CGImage? {
        renderToImage(width: width, height: height) { ctx, size in
            drawFace(suit: suit, rank: rank, palette: palette, in: ctx, size: size)
        }
    }

    /// Renders a standalone CGImage of the Rose Window card back.
    public static func makeBackImage(width: Int = 344, height: Int = 480) -> CGImage? {
        renderToImage(width: width, height: height) { ctx, size in
            drawBack(in: ctx, size: size)
        }
    }

    private static func renderToImage(
        width: Int,
        height: Int,
        draw: (CGContext, CGSize) -> Void
    ) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: space,
                  bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
              ) else { return nil }
        let size = CGSize(width: width, height: height)
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        draw(ctx, size)
        return ctx.makeImage()
    }

    static func rankLabel(for rank: Rank) -> String {
        switch rank {
        case .ace: return "A"
        case .jack: return "J"
        case .queen: return "Q"
        case .king: return "K"
        default: return String(rank.rawValue)
        }
    }

    // MARK: - Color model & palette

    struct RGB: Sendable {
        var r: CGFloat
        var g: CGFloat
        var b: CGFloat

        init(_ hex: UInt32) {
            r = CGFloat((hex >> 16) & 0xFF) / 255
            g = CGFloat((hex >> 8) & 0xFF) / 255
            b = CGFloat(hex & 0xFF) / 255
        }

        init(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) {
            self.r = r
            self.g = g
            self.b = b
        }

        func mix(_ other: RGB, _ t: CGFloat) -> RGB {
            RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
        }

        func scaled(_ s: CGFloat) -> RGB {
            RGB(min(1, r * s), min(1, g * s), min(1, b * s))
        }

        func cg(_ alpha: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: r, green: g, blue: b, alpha: alpha)
        }

        var luminance: CGFloat { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    }

    enum CathedralePalette {
        static let cobaltNight = RGB(0x0F2C78)
        static let cobaltDeep = RGB(0x1644A8)
        static let cobalt = RGB(0x2864D8)
        static let sapphirePale = RGB(0x7FA6F2)

        static let slateNight = RGB(0x12223A)
        static let slateDeep = RGB(0x1D3354)
        static let slate = RGB(0x2E5278)
        static let slatePale = RGB(0x7898BD)

        static let rubyNight = RGB(0x7E0E20)
        static let rubyDeep = RGB(0xB3162D)
        static let ruby = RGB(0xDC2840)
        static let rose = RGB(0xF07A86)

        static let amberNight = RGB(0x74180F)
        static let amberRuby = RGB(0xC82D1E)
        static let vermilion = RGB(0xE56B24)
        static let amberPale = RGB(0xF4A662)

        /// Diamonds stained glass, distinct from the ruby of hearts: a mix of
        /// reference color 20-0058 TPM Copper Skillet (#B95118) and 20-0056 TPM Coralessence (#F3705F).
        static let diamondCopperNight = RGB(0x6E2F0C)
        static let diamondCopper = RGB(0xB95118)
        static let diamondCoral = RGB(0xF3705F)

        static let fourColorAmberNight = RGB(0x6C3D08)
        static let fourColorAmberDeep = RGB(0xB36810)
        static let fourColorAmber = RGB(0xE09222)
        static let fourColorAmberPale = RGB(0xF5C86B)

        static let emeraldNight = RGB(0x0C452C)
        static let emeraldDeep = RGB(0x156E47)
        static let emerald = RGB(0x1F8A5B)
        static let emeraldLight = RGB(0x3FB37A)

        static let gold = RGB(0xE6A825)
        static let goldBright = RGB(0xF2C64A)
        static let goldPale = RGB(0xF6DE8A)
        static let rubyGold = RGB(0xEAB338)

        static let ivory = RGB(0xF3E3BF)
        static let ivoryWarm = RGB(0xEFD6A6)
        static let medallionIvory = RGB(0xF4EBD6)
        static let borderGlass = RGB(0xEAE1CB)
        static let borderCorner = RGB(0xF1E6C8)

        static let purple = RGB(0x5B2A86)
        static let purpleLight = RGB(0x7B45A8)
        static let lead = RGB(0x1A1B1F)
        static let leadCrown = RGB(0x8C9099)
        static let white = RGB(1, 1, 1)
        static let black = RGB(0, 0, 0)
    }

    struct SuitColorSet: Sendable {
        var fieldNight: RGB
        var fieldDeep: RGB
        var fieldMid: RGB
        var accent: RGB
        var pipGold: RGB
        /// Two-color (red/black in traditional) or four-color stained glass fill for suit pips.
        var pipFill: RGB
        /// True when the pip fill is dark (black suit) and benefits from a bright luminous rim on dark glass.
        var pipNeedsBrightRim: Bool
        var ink: RGB
        var courtPrimary: RGB
        var courtSecondary: RGB
        var courtTrim: RGB
    }

    static func suitColors(for suit: Suit, palette: CathedraleSuitPalette) -> SuitColorSet {
        // Traditional 2-color inks: strict black (spades/clubs) and red (hearts/diamonds)
        // on the ivory medallions and suit pips, keeping blue/gold/amber in subtle stained-glass details.
        let traditionalBlackInk = RGB(0x14161A)
        let traditionalRedInk = RGB(0xB01628)
        let traditionalBlackPip = RGB(0x171A21)
        let traditionalRedPip = RGB(0xC81D32)
        switch (suit, palette) {
        case (.spades, .traditional):
            return SuitColorSet(
                fieldNight: CathedralePalette.cobaltNight,
                fieldDeep: CathedralePalette.cobaltDeep,
                fieldMid: CathedralePalette.cobalt,
                accent: CathedralePalette.ruby,
                pipGold: CathedralePalette.goldBright,
                pipFill: traditionalBlackPip,
                pipNeedsBrightRim: true,
                ink: traditionalBlackInk,
                courtPrimary: CathedralePalette.cobalt,
                courtSecondary: CathedralePalette.ruby,
                courtTrim: CathedralePalette.goldBright
            )
        case (.spades, .fourColor):
            return SuitColorSet(
                fieldNight: CathedralePalette.cobaltNight,
                fieldDeep: CathedralePalette.cobaltDeep,
                fieldMid: CathedralePalette.cobalt,
                accent: CathedralePalette.ruby,
                pipGold: CathedralePalette.goldBright,
                pipFill: CathedralePalette.cobalt,
                pipNeedsBrightRim: true,
                ink: RGB(0x123A94),
                courtPrimary: CathedralePalette.cobalt,
                courtSecondary: CathedralePalette.ruby,
                courtTrim: CathedralePalette.goldBright
            )
        case (.hearts, _):
            return SuitColorSet(
                fieldNight: CathedralePalette.rubyNight,
                fieldDeep: CathedralePalette.rubyDeep,
                fieldMid: CathedralePalette.ruby,
                accent: CathedralePalette.cobalt,
                pipGold: RGB(0xF3C24A),
                pipFill: traditionalRedPip,
                pipNeedsBrightRim: true,
                ink: traditionalRedInk,
                courtPrimary: CathedralePalette.ruby,
                courtSecondary: CathedralePalette.cobalt,
                courtTrim: CathedralePalette.rubyGold
            )
        case (.diamonds, .traditional):
            // Glass shifts to copper/coral (reference color 20-0058 + 20-0056 TPM); pip and index ink stays red.
            return SuitColorSet(
                fieldNight: CathedralePalette.diamondCopperNight,
                fieldDeep: CathedralePalette.diamondCopper,
                fieldMid: CathedralePalette.diamondCoral,
                accent: CathedralePalette.cobaltDeep,
                pipGold: CathedralePalette.goldBright,
                pipFill: traditionalRedPip,
                pipNeedsBrightRim: true,
                ink: traditionalRedInk,
                courtPrimary: CathedralePalette.diamondCopper,
                courtSecondary: CathedralePalette.diamondCoral,
                courtTrim: CathedralePalette.goldBright
            )
        case (.diamonds, .fourColor):
            return SuitColorSet(
                fieldNight: CathedralePalette.fourColorAmberNight,
                fieldDeep: CathedralePalette.fourColorAmberDeep,
                fieldMid: CathedralePalette.fourColorAmber,
                accent: CathedralePalette.cobaltDeep,
                pipGold: CathedralePalette.goldPale,
                pipFill: CathedralePalette.fourColorAmber,
                pipNeedsBrightRim: true,
                ink: RGB(0x9E5A08),
                courtPrimary: CathedralePalette.fourColorAmber,
                courtSecondary: CathedralePalette.cobalt,
                courtTrim: CathedralePalette.goldPale
            )
        case (.clubs, .traditional):
            return SuitColorSet(
                fieldNight: CathedralePalette.slateNight,
                fieldDeep: CathedralePalette.slateDeep,
                fieldMid: CathedralePalette.slate,
                accent: CathedralePalette.emerald,
                pipGold: CathedralePalette.goldBright,
                pipFill: traditionalBlackPip,
                pipNeedsBrightRim: true,
                ink: traditionalBlackInk,
                courtPrimary: CathedralePalette.slate,
                courtSecondary: CathedralePalette.emerald,
                courtTrim: CathedralePalette.goldBright
            )
        case (.clubs, .fourColor):
            return SuitColorSet(
                fieldNight: CathedralePalette.emeraldNight,
                fieldDeep: CathedralePalette.emeraldDeep,
                fieldMid: CathedralePalette.emerald,
                accent: CathedralePalette.gold,
                pipGold: CathedralePalette.goldBright,
                pipFill: CathedralePalette.emerald,
                pipNeedsBrightRim: false,
                ink: RGB(0x136B44),
                courtPrimary: CathedralePalette.emerald,
                courtSecondary: CathedralePalette.cobaltDeep,
                courtTrim: CathedralePalette.goldBright
            )
        }
    }

    // MARK: - Pane & Grisaille model

    enum GlassKind { case colored, pale, goldGlass }

    struct Pane {
        var path: CGPath
        var color: RGB
        var kind: GlassKind = .colored
        var lead: Bool = true
        var softEdge: Bool = false
        var seedSalt: UInt64 = 0
        var layer: Int = 0
    }

    struct Grisaille {
        var path: CGPath
        var width: CGFloat
        var alpha: CGFloat
        var fill: Bool = false
    }

    struct CardArtwork {
        var panes: [Pane] = []
        var grisaille: [Grisaille] = []
        var isBack: Bool = false
    }

    // MARK: - Deterministic RNG for mouth-blown glass variation

    struct RNG {
        var s: UInt64
        init(_ seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 &+ 0x1234567 }
        mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s }
        mutating func f() -> CGFloat { CGFloat(next() % 100000) / 100000 }
        mutating func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * f() }
    }

    static func hashSeed(_ x: CGFloat, _ y: CGFloat, _ salt: UInt64) -> UInt64 {
        var h = UInt64(bitPattern: Int64(x * 7.13 + 10000)) &* 0x9E3779B97F4A7C15
        h ^= UInt64(bitPattern: Int64(y * 3.71 + 20000)) &* 0xC2B2AE3D27D4EB4F
        h ^= salt &* 0x165667B19E3779F9
        return h | 1
    }

    // MARK: - Geometry helpers (y-down design space)

    static func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    static func poly(_ pts: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: pts)
        p.closeSubpath()
        return p
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
        CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        ellipse(cx, cy, r, r)
    }

    /// Pointed Gothic lancet arch: rectangle with a pointed ogival top.
    static func lancet(x0: CGFloat, x1: CGFloat, bottom: CGFloat, spring: CGFloat, apex: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let cx = (x0 + x1) / 2
        p.move(to: P(x0, bottom))
        p.addLine(to: P(x0, spring))
        p.addQuadCurve(to: P(cx, apex), control: P(x0, apex + (spring - apex) * 0.18))
        p.addQuadCurve(to: P(x1, spring), control: P(x1, apex + (spring - apex) * 0.18))
        p.addLine(to: P(x1, bottom))
        p.closeSubpath()
        return p
    }

    /// Gothic trefoil arch/finial: three overlapping lobes forming a classic cathedral clover tracery.
    static func trefoil(cx: CGFloat, cy: CGFloat, radius: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let lobeR = radius * 0.56
        let topC = P(cx, cy - radius * 0.44)
        let leftC = P(cx - radius * 0.44, cy + radius * 0.24)
        let rightC = P(cx + radius * 0.44, cy + radius * 0.24)
        p.addEllipse(in: CGRect(x: topC.x - lobeR, y: topC.y - lobeR, width: lobeR * 2, height: lobeR * 2))
        p.addEllipse(in: CGRect(x: leftC.x - lobeR, y: leftC.y - lobeR, width: lobeR * 2, height: lobeR * 2))
        p.addEllipse(in: CGRect(x: rightC.x - lobeR, y: rightC.y - lobeR, width: lobeR * 2, height: lobeR * 2))
        return p
    }

    static func transformPath(_ path: CGPath, _ t: CGAffineTransform) -> CGPath {
        var tt = t
        return path.copy(using: &tt) ?? path
    }

    static func rotate180(_ path: CGPath) -> CGPath {
        transformPath(path, CGAffineTransform(translationX: designWidth, y: designHeight).scaledBy(x: -1, y: -1))
    }

    static func mirrorAbout(_ path: CGPath, _ cx: CGFloat) -> CGPath {
        transformPath(path, CGAffineTransform(translationX: 2 * cx, y: 0).scaledBy(x: -1, y: 1))
    }

    // MARK: - Suit shapes in unit box (0..1, y-down)

    static func heartUnit() -> CGPath {
        let p = CGMutablePath()
        p.move(to: P(0.50, 0.97))
        p.addCurve(to: P(0.02, 0.33), control1: P(0.30, 0.78), control2: P(0.02, 0.58))
        p.addCurve(to: P(0.27, 0.05), control1: P(0.02, 0.12), control2: P(0.15, 0.05))
        p.addCurve(to: P(0.50, 0.24), control1: P(0.38, 0.05), control2: P(0.46, 0.13))
        p.addCurve(to: P(0.73, 0.05), control1: P(0.54, 0.13), control2: P(0.62, 0.05))
        p.addCurve(to: P(0.98, 0.33), control1: P(0.85, 0.05), control2: P(0.98, 0.12))
        p.addCurve(to: P(0.50, 0.97), control1: P(0.98, 0.58), control2: P(0.70, 0.78))
        p.closeSubpath()
        return p
    }

    static func spadeUnit() -> CGPath {
        let p = CGMutablePath()
        p.move(to: P(0.50, 0.02))
        p.addCurve(to: P(0.98, 0.58), control1: P(0.62, 0.20), control2: P(0.98, 0.36))
        p.addCurve(to: P(0.74, 0.84), control1: P(0.98, 0.78), control2: P(0.84, 0.86))
        p.addCurve(to: P(0.56, 0.72), control1: P(0.66, 0.82), control2: P(0.59, 0.78))
        p.addCurve(to: P(0.68, 0.99), control1: P(0.57, 0.84), control2: P(0.61, 0.93))
        p.addLine(to: P(0.32, 0.99))
        p.addCurve(to: P(0.44, 0.72), control1: P(0.39, 0.93), control2: P(0.43, 0.84))
        p.addCurve(to: P(0.26, 0.84), control1: P(0.41, 0.78), control2: P(0.34, 0.82))
        p.addCurve(to: P(0.02, 0.58), control1: P(0.16, 0.86), control2: P(0.02, 0.78))
        p.addCurve(to: P(0.50, 0.02), control1: P(0.02, 0.36), control2: P(0.38, 0.20))
        p.closeSubpath()
        return p
    }

    static func diamondUnit() -> CGPath {
        poly([P(0.5, 0.02), P(0.95, 0.5), P(0.5, 0.98), P(0.05, 0.5)])
    }

    /// True Gothic trefoil Club silhouette with three crisp lobes and a flared cathedral stem.
    static func clubUnit() -> CGPath {
        let p = CGMutablePath()
        // Start at top-right junction between top lobe and right lobe
        p.move(to: P(0.61, 0.38))
        // Right lobe
        p.addCurve(to: P(0.97, 0.57), control1: P(0.79, 0.32), control2: P(0.97, 0.42))
        p.addCurve(to: P(0.72, 0.81), control1: P(0.97, 0.74), control2: P(0.84, 0.83))
        p.addCurve(to: P(0.55, 0.70), control1: P(0.64, 0.80), control2: P(0.58, 0.76))
        // Flared stem down to base
        p.addCurve(to: P(0.68, 0.98), control1: P(0.56, 0.83), control2: P(0.61, 0.93))
        p.addLine(to: P(0.32, 0.98))
        p.addCurve(to: P(0.45, 0.70), control1: P(0.39, 0.93), control2: P(0.44, 0.83))
        // Left lobe
        p.addCurve(to: P(0.28, 0.81), control1: P(0.42, 0.76), control2: P(0.36, 0.80))
        p.addCurve(to: P(0.03, 0.57), control1: P(0.16, 0.83), control2: P(0.03, 0.74))
        p.addCurve(to: P(0.39, 0.38), control1: P(0.03, 0.42), control2: P(0.21, 0.32))
        // Top lobe
        p.addCurve(to: P(0.27, 0.22), control1: P(0.31, 0.34), control2: P(0.27, 0.28))
        p.addCurve(to: P(0.50, 0.02), control1: P(0.27, 0.09), control2: P(0.38, 0.02))
        p.addCurve(to: P(0.73, 0.22), control1: P(0.62, 0.02), control2: P(0.73, 0.09))
        p.addCurve(to: P(0.61, 0.38), control1: P(0.73, 0.28), control2: P(0.69, 0.34))
        p.closeSubpath()
        return p
    }

    static func suitPath(suit: Suit, cx: CGFloat, cy: CGFloat, size: CGFloat, flip: Bool = false) -> CGPath {
        switch suit {
        case .hearts: return placeUnit(heartUnit(), cx: cx, cy: cy, w: size, h: size * 0.94, flip: flip)
        case .spades: return placeUnit(spadeUnit(), cx: cx, cy: cy, w: size * 0.92, h: size, flip: flip)
        case .diamonds: return placeUnit(diamondUnit(), cx: cx, cy: cy, w: size * 0.82, h: size, flip: flip)
        case .clubs: return placeUnit(clubUnit(), cx: cx, cy: cy, w: size * 0.96, h: size, flip: flip)
        }
    }

    static func placeUnit(_ unit: CGPath, cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat, flip: Bool = false) -> CGPath {
        var t = CGAffineTransform(translationX: cx, y: cy)
        if flip {
            t = t.rotated(by: .pi)
        }
        t = t.scaledBy(x: w, y: h).translatedBy(x: -0.5, y: -0.5)
        return transformPath(unit, t)
    }

    // MARK: - Glass & Lead rendering

    static func drawGlass(_ ctx: CGContext, _ pane: Pane) {
        let path = pane.path
        let bb = path.boundingBoxOfPath
        if bb.isNull || bb.width < 0.5 || bb.height < 0.5 { return }
        var rng = RNG(hashSeed(bb.midX, bb.midY, pane.seedSalt &+ UInt64(bb.width)))
        let base = pane.color

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setFillColor(base.cg())
        ctx.fill(bb.insetBy(dx: -4, dy: -4))

        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            ctx.restoreGState()
            return
        }
        let center = P(bb.midX + rng.r(-0.12, 0.12) * bb.width, bb.midY + rng.r(-0.12, 0.12) * bb.height)
        let radius = max(bb.width, bb.height) * 0.72

        // Internal radial luminance (backlit cathedral glass)
        let hiAmt: CGFloat = pane.kind == .pale ? 0.20 : 0.28
        let hiCol = base.mix(CathedralePalette.white, pane.kind == .goldGlass ? 0.52 : 0.40)
        if let g = CGGradient(
            colorsSpace: space,
            colors: [hiCol.cg(hiAmt), hiCol.cg(hiAmt * 0.35), hiCol.cg(0)] as CFArray,
            locations: [0, 0.45, 1]
        ) {
            ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        }

        // Antique mouth-blown mottling
        let area = bb.width * bb.height
        let blotches = pane.softEdge ? 2 : max(2, min(8, Int(area / 28000)))
        for _ in 0..<blotches {
            let bx = rng.r(bb.minX, bb.maxX)
            let by = rng.r(bb.minY, bb.maxY)
            let br = rng.r(0.18, 0.42) * max(bb.width, bb.height)
            let lighter = rng.f() > 0.45
            let c = lighter ? base.mix(CathedralePalette.white, 0.32) : base.scaled(pane.softEdge ? 0.88 : 0.74)
            let a: CGFloat = pane.softEdge ? 0.08 : (lighter ? 0.14 : 0.11)
            ctx.saveGState()
            ctx.translateBy(x: bx, y: by)
            ctx.rotate(by: rng.r(0, .pi))
            ctx.scaleBy(x: 1, y: rng.r(0.45, 0.9))
            if let g = CGGradient(colorsSpace: space, colors: [c.cg(a), c.cg(0)] as CFArray, locations: [0, 1]) {
                ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: br, options: [])
            }
            ctx.restoreGState()
        }

        // Subtle mouth-blown streaks
        if !pane.softEdge {
            let streaks = max(1, min(4, Int(max(bb.width, bb.height) / 100)))
            for _ in 0..<streaks {
                let sx = rng.r(bb.minX, bb.maxX)
                let lighter = rng.f() > 0.5
                let c = lighter ? base.mix(CathedralePalette.white, 0.48) : base.scaled(0.72)
                ctx.saveGState()
                ctx.translateBy(x: sx, y: bb.midY)
                ctx.rotate(by: rng.r(-0.25, 0.25))
                let w = bb.width * rng.r(0.05, 0.11)
                ctx.scaleBy(x: 1, y: bb.height / max(20, w))
                if let g = CGGradient(colorsSpace: space, colors: [c.cg(0), c.cg(lighter ? 0.12 : 0.09), c.cg(0)] as CFArray, locations: [0, 0.5, 1]) {
                    ctx.drawLinearGradient(g, start: P(-w, 0), end: P(w, 0), options: [])
                }
                ctx.restoreGState()
            }
        }

        // Occasional tiny glass air bubbles on larger panes
        if !pane.softEdge && area > 32000 {
            let bubbles = Int(rng.r(1, 3))
            for _ in 0..<bubbles {
                let bx = rng.r(bb.minX, bb.maxX)
                let by = rng.r(bb.minY, bb.maxY)
                let br = rng.r(2.8, 5.8)
                ctx.setFillColor(base.mix(CathedralePalette.white, 0.68).cg(0.24))
                ctx.fillEllipse(in: CGRect(x: bx - br, y: by - br, width: br * 2, height: br * 2))
                ctx.setStrokeColor(base.scaled(0.6).cg(0.22))
                ctx.setLineWidth(1.4)
                ctx.strokeEllipse(in: CGRect(x: bx - br, y: by - br, width: br * 2, height: br * 2))
            }
        }

        // Edge absorption near lead (Beer-Lambert thickening).
        // Soft edge mode keeps royal faces/hands luminous without heavy chin shadows.
        ctx.setLineJoin(.round)
        if pane.softEdge {
            let softDark = base.scaled(0.82)
            for (w, a) in [(22 as CGFloat, 0.04 as CGFloat), (10, 0.05)] {
                ctx.addPath(path)
                ctx.setStrokeColor(softDark.cg(a))
                ctx.setLineWidth(w)
                ctx.strokePath()
            }
        } else {
            let darkEdge = base.scaled(pane.kind == .pale ? 0.66 : 0.44)
            let steps: [(CGFloat, CGFloat)] = [(56, 0.06), (38, 0.07), (24, 0.09), (14, 0.11), (6, 0.11)]
            for (w, a) in steps {
                ctx.addPath(path)
                ctx.setStrokeColor(darkEdge.cg(a))
                ctx.setLineWidth(w)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
    }

    static func drawLead(_ ctx: CGContext, _ paths: [CGPath], width: CGFloat) {
        ctx.saveGState()
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        // Contact shadow (bottom-right)
        ctx.saveGState()
        ctx.translateBy(x: width * 0.20, y: width * 0.20)
        ctx.setStrokeColor(CathedralePalette.black.cg(0.26))
        ctx.setLineWidth(width * 1.04)
        for p in paths { ctx.addPath(p); ctx.strokePath() }
        ctx.restoreGState()
        // Lead body
        ctx.setStrokeColor(CathedralePalette.lead.cg())
        ctx.setLineWidth(width)
        for p in paths { ctx.addPath(p); ctx.strokePath() }
        // Rounded highlight on the came crown (top-left)
        ctx.saveGState()
        ctx.translateBy(x: -width * 0.15, y: -width * 0.15)
        ctx.setStrokeColor(CathedralePalette.leadCrown.cg(0.28))
        ctx.setLineWidth(width * 0.34)
        for p in paths { ctx.addPath(p); ctx.strokePath() }
        ctx.restoreGState()
        // Crisp specular bevel
        ctx.saveGState()
        ctx.translateBy(x: -width * 0.28, y: -width * 0.28)
        ctx.setStrokeColor(CathedralePalette.white.cg(0.15))
        ctx.setLineWidth(width * 0.14)
        for p in paths { ctx.addPath(p); ctx.strokePath() }
        ctx.restoreGState()
        ctx.restoreGState()
    }

    // MARK: - Corner Index Medallions

    static func medallionPath() -> CGPath {
        let x0 = medallionX
        let y0 = medallionY
        let x1 = x0 + medallionWidth
        let y1 = y0 + medallionHeight
        let p = CGMutablePath()
        p.move(to: P(x0, y0))
        p.addLine(to: P(x1, y0))
        p.addLine(to: P(x1, y0 + medallionHeight * 0.68))
        p.addQuadCurve(to: P(x0 + medallionWidth * 0.5, y1), control: P(x1, y0 + medallionHeight * 0.94))
        p.addQuadCurve(to: P(x0, y0 + medallionHeight * 0.68), control: P(x0, y0 + medallionHeight * 0.94))
        p.closeSubpath()
        return p
    }

    static func newYorkBold(_ size: CGFloat) -> CTFont {
        let base = CTFontCreateWithName("NewYork-Bold" as CFString, size, nil)
        let family = CTFontCopyFamilyName(base) as String
        if family.localizedCaseInsensitiveContains("New York") {
            return base
        }
        let sys = CTFontCreateUIFontForLanguage(.system, size, nil) ?? base
        let desc = CTFontCopyFontDescriptor(sys)
        if let serif = CTFontDescriptorCreateCopyWithAttributes(desc, [
            kCTFontTraitsAttribute: [kCTFontWeightTrait: 0.4]
        ] as CFDictionary) as CTFontDescriptor? {
            return CTFontCreateWithFontDescriptor(serif, size, nil)
        }
        return base
    }

    static func drawTextCentered(_ ctx: CGContext, _ text: String, font: CTFont, color: RGB, cx: CGFloat, cy: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cg()
        ]
        let attr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attr)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        // Align vertically by cap height so 'Q' aligns with 'K'/'A' and its tail descends cleanly into the gap below.
        let capHeight = CTFontGetCapHeight(font)
        ctx.saveGState()
        ctx.translateBy(x: cx, y: cy)
        ctx.scaleBy(x: 1, y: -1)
        let tx = -bounds.midX
        let ty = -capHeight * 0.5
        ctx.textPosition = CGPoint(x: tx, y: ty)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    static func drawSuitGlyph(
        _ ctx: CGContext,
        suit: Suit,
        cx: CGFloat,
        cy: CGFloat,
        size: CGFloat,
        color: RGB,
        flip: Bool
    ) {
        ctx.saveGState()
        let path = suitPath(suit: suit, cx: cx, cy: cy, size: size, flip: flip)
        ctx.addPath(path)
        ctx.setFillColor(color.cg())
        ctx.fillPath()
        ctx.addPath(path)
        ctx.setStrokeColor(color.scaled(0.55).cg(0.88))
        ctx.setLineWidth(size * 0.042)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawIndices(_ ctx: CGContext, rank: String, suit: Suit, palette: CathedraleSuitPalette) {
        let med = medallionPath()
        let medRot = rotate180(med)
        for path in [med, medRot] {
            let pane = Pane(path: path, color: CathedralePalette.medallionIvory, kind: .pale, softEdge: true, seedSalt: 500)
            drawGlass(ctx, pane)
        }
        drawLead(ctx, [med, medRot], width: leadWidth * 0.90)

        let cx = medallionX + medallionWidth * 0.5
        let rankSize: CGFloat = rank.count > 1 ? medallionRankFontSizeTen : medallionRankFontSizeSingle
        let ink = suitColors(for: suit, palette: palette).ink

        for rotated in [false, true] {
            ctx.saveGState()
            if rotated {
                ctx.translateBy(x: designWidth / 2, y: designHeight / 2)
                ctx.rotate(by: .pi)
                ctx.translateBy(x: -designWidth / 2, y: -designHeight / 2)
            }
            drawTextCentered(ctx, rank, font: newYorkBold(rankSize), color: ink, cx: cx, cy: medallionRankCenterY)
            drawSuitGlyph(ctx, suit: suit, cx: cx, cy: medallionSuitCenterY, size: medallionSuitGlyphSize, color: ink, flip: false)
            ctx.restoreGState()
        }
    }

    // MARK: - Stained-glass borders (front luminous border + back multi-color bordure)

    /// Midnight indigo-slate glass behind the Rose Window on the card back, clearly darker than
    /// the cobalt field so face-down cards recede behind the face-up cards stacked on them.
    static let backFieldMidnight = RGB(0x070F2C)
    /// Deepened outer border panes of the card back (still light enough to stay translucent glass).
    static let backBorderGlass = RGB(0x6E6A86)
    static let backBorderCorner = RGB(0x7C7690)

    /// Refined translucent stained-glass outer border around every front face.
    /// Painted in luminous pale cathedral glass so the Metal shader tints & glows it with the active Internal Light.
    static func addFrontStainedGlassBorder(_ art: inout CardArtwork) {
        let o = outerLeadOffset
        let t = frontBorderThickness
        let i0 = o + t
        // Corner squares
        for (cx, cy) in [(o, o), (designWidth - o - t, o), (o, designHeight - o - t), (designWidth - o - t, designHeight - o - t)] {
            art.panes.append(Pane(path: rect(cx, cy, t, t), color: CathedralePalette.borderCorner, kind: .pale, softEdge: true, seedSalt: 11))
        }
        // Top and bottom leaded glass segments
        let spanW = designWidth - 2 * i0
        let nTop = 6
        let sw = spanW / CGFloat(nTop)
        for k in 0..<nTop {
            let tint = (k % 2 == 0) ? CathedralePalette.borderGlass : CathedralePalette.borderCorner
            art.panes.append(Pane(path: rect(i0 + CGFloat(k) * sw, o, sw, t), color: tint, kind: .pale, softEdge: true, seedSalt: UInt64(20 + k)))
            art.panes.append(Pane(path: rect(i0 + CGFloat(k) * sw, designHeight - o - t, sw, t), color: tint, kind: .pale, softEdge: true, seedSalt: UInt64(40 + k)))
        }
        // Left and right leaded glass segments
        let spanH = designHeight - 2 * i0
        let nSide = 8
        let sh = spanH / CGFloat(nSide)
        for k in 0..<nSide {
            let tint = (k % 2 == 0) ? CathedralePalette.borderCorner : CathedralePalette.borderGlass
            art.panes.append(Pane(path: rect(o, i0 + CGFloat(k) * sh, t, sh), color: tint, kind: .pale, softEdge: true, seedSalt: UInt64(60 + k)))
            art.panes.append(Pane(path: rect(designWidth - o - t, i0 + CGFloat(k) * sh, t, sh), color: tint, kind: .pale, softEdge: true, seedSalt: UInt64(80 + k)))
        }
    }

    /// Outer stained-glass border of the Rose Window card back: same geometry and lead cames as
    /// the front border, painted in deeper dusk glass so face-down cards sit back visually.
    static func addBackStainedGlassBorder(_ art: inout CardArtwork) {
        var back = CardArtwork(isBack: true)
        addFrontStainedGlassBorder(&back)
        for var pane in back.panes {
            let isCornerTint = abs(pane.color.r - CathedralePalette.borderCorner.r) < 0.001
                && abs(pane.color.g - CathedralePalette.borderCorner.g) < 0.001
                && abs(pane.color.b - CathedralePalette.borderCorner.b) < 0.001
            pane.color = isCornerTint ? backBorderCorner : backBorderGlass
            art.panes.append(pane)
        }
    }

    /// Multi-color stained-glass bordure for the Rose Window card back.
    static func addBackBordure(_ art: inout CardArtwork, colors: [RGB], cornerColor: RGB) {
        let o: CGFloat = 20
        let t: CGFloat = 64
        let i0 = o + t
        for (cx, cy) in [(o, o), (designWidth - o - t, o), (o, designHeight - o - t), (designWidth - o - t, designHeight - o - t)] {
            art.panes.append(Pane(path: rect(cx, cy, t, t), color: cornerColor, kind: .goldGlass))
        }
        let spanW = designWidth - 2 * i0
        let nTop = 6
        let sw = spanW / CGFloat(nTop)
        for k in 0..<nTop {
            let c1 = colors[k % colors.count]
            let c2 = colors[(k + 1) % colors.count]
            art.panes.append(Pane(path: rect(i0 + CGFloat(k) * sw, o, sw, t), color: c1, kind: c1.luminance > 0.5 ? .goldGlass : .colored))
            art.panes.append(Pane(path: rect(i0 + CGFloat(k) * sw, designHeight - o - t, sw, t), color: c2, kind: c2.luminance > 0.5 ? .goldGlass : .colored))
        }
        let spanH = designHeight - 2 * i0
        let nSide = 8
        let sh = spanH / CGFloat(nSide)
        for k in 0..<nSide {
            let c1 = colors[(k + 1) % colors.count]
            let c2 = colors[(k + 2) % colors.count]
            art.panes.append(Pane(path: rect(o, i0 + CGFloat(k) * sh, t, sh), color: c1, kind: c1.luminance > 0.5 ? .goldGlass : .colored))
            art.panes.append(Pane(path: rect(designWidth - o - t, i0 + CGFloat(k) * sh, t, sh), color: c2, kind: c2.luminance > 0.5 ? .goldGlass : .colored))
        }
    }

    // MARK: - Face Art Dispatcher

    static func buildFaceArt(suit: Suit, rank: Rank, palette: CathedraleSuitPalette) -> CardArtwork {
        switch rank {
        case .ace:
            return buildAce(suit: suit, palette: palette)
        case .jack, .queen, .king:
            return buildCourtCard(suit: suit, rank: rank, palette: palette)
        default:
            return buildNumberCard(suit: suit, rank: rank, palette: palette)
        }
    }

    // MARK: - Aces (Monumental central stained-glass medallion)

    static func buildAce(suit: Suit, palette: CathedraleSuitPalette) -> CardArtwork {
        let colors = suitColors(for: suit, palette: palette)
        var art = CardArtwork()
        let inner = outerLeadOffset + frontBorderThickness
        art.panes.append(Pane(path: rect(inner, inner, designWidth - 2 * inner, designHeight - 2 * inner), color: colors.fieldNight))
        addFrontStainedGlassBorder(&art)

        let cx = designWidth / 2
        let cy = designHeight / 2

        // Outer Gothic pointed lancet arch framing the monumental medallion
        let archOuter = lancet(x0: 146, x1: 854, bottom: 1252, spring: 420, apex: 136)
        art.panes.append(Pane(path: archOuter, color: CathedralePalette.gold, kind: .goldGlass))
        let archInner = lancet(x0: 192, x1: 808, bottom: 1206, spring: 440, apex: 192)
        art.panes.append(Pane(path: archInner, color: colors.fieldDeep))

        // Top and bottom trefoil cathedral tracery inside the lancet
        art.panes.append(Pane(path: trefoil(cx: cx, cy: 294, radius: 52), color: colors.accent, layer: 1))
        art.panes.append(Pane(path: circle(cx, 294, 16), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 1))
        art.panes.append(Pane(path: trefoil(cx: cx, cy: 1104, radius: 52), color: colors.accent, layer: 1))
        art.panes.append(Pane(path: circle(cx, 1104, 16), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 1))

        // Radiant cathedral sunburst behind the monumental Ace emblem (8 alternating rays)
        let rOuter: CGFloat = 296
        let rInner: CGFloat = 216
        art.panes.append(Pane(path: circle(cx, cy, rOuter), color: colors.fieldMid, layer: 1))
        let rays = 12
        for k in 0..<rays {
            let a0 = CGFloat(k) / CGFloat(rays) * 2 * .pi - .pi / 2
            let a1 = CGFloat(k + 1) / CGFloat(rays) * 2 * .pi - .pi / 2
            let wedge = CGMutablePath()
            wedge.move(to: P(cx, cy))
            wedge.addArc(center: P(cx, cy), radius: rOuter, startAngle: a0, endAngle: a1, clockwise: false)
            wedge.closeSubpath()
            let rayColor = (k % 2 == 0) ? CathedralePalette.gold : colors.accent
            art.panes.append(Pane(path: wedge, color: rayColor, kind: k % 2 == 0 ? .goldGlass : .colored, layer: 1))
        }
        // Central jewel backing circle
        art.panes.append(Pane(path: circle(cx, cy, rInner), color: colors.fieldNight, layer: 1))

        // Monumental central suit emblem respecting red/black suit color, with a pale-glass rim on dark suits
        if colors.pipNeedsBrightRim {
            let rimEmblem = suitPath(suit: suit, cx: cx, cy: cy, size: 368, flip: false)
            art.panes.append(Pane(path: rimEmblem, color: CathedralePalette.medallionIvory, kind: .pale, lead: false, layer: 2))
        }
        let suitEmblem = suitPath(suit: suit, cx: cx, cy: cy, size: 320, flip: false)
        art.panes.append(Pane(path: suitEmblem, color: colors.pipFill, kind: .colored, lead: !colors.pipNeedsBrightRim, layer: 2))

        // Inner jewel heart inside the monumental Ace emblem
        let coreDot = circle(cx, cy + (suit == .hearts ? -10 : 12), 28)
        art.panes.append(Pane(path: coreDot, color: colors.accent, layer: 2))
        return art
    }

    // MARK: - Number Cards (2–10 with Gothic arch/trefoil tracery, replacing Phase 0 diamonds)

    static func buildNumberCard(suit: Suit, rank: Rank, palette: CathedraleSuitPalette) -> CardArtwork {
        let colors = suitColors(for: suit, palette: palette)
        var art = CardArtwork()
        let inner = outerLeadOffset + frontBorderThickness
        art.panes.append(Pane(path: rect(inner, inner, designWidth - 2 * inner, designHeight - 2 * inner), color: colors.fieldNight))
        addFrontStainedGlassBorder(&art)

        let cx = designWidth / 2

        // Subtle Gothic pointed lancet arch framing the pip field (tone-on-tone so pips count effortlessly)
        let archBand = lancet(x0: 152, x1: 848, bottom: 1248, spring: 360, apex: 118)
        art.panes.append(Pane(path: archBand, color: colors.fieldDeep))
        let archCore = lancet(x0: 214, x1: 786, bottom: 1196, spring: 392, apex: 184)
        art.panes.append(Pane(path: archCore, color: colors.fieldNight))

        // Top and bottom Gothic trefoil finials (replaces Phase 0's gold lozenges with authentic cathedral tracery)
        let topTrefoil = trefoil(cx: cx, cy: 170, radius: 44)
        art.panes.append(Pane(path: topTrefoil, color: colors.fieldMid, layer: 1))
        art.panes.append(Pane(path: circle(cx, 170, 14), color: colors.pipGold, kind: .goldGlass, layer: 1))

        let bottomTrefoil = rotate180(topTrefoil)
        art.panes.append(Pane(path: bottomTrefoil, color: colors.fieldMid, layer: 1))
        art.panes.append(Pane(path: circle(cx, designHeight - 170, 14), color: colors.pipGold, kind: .goldGlass, layer: 1))

        // Geometrically balanced pip layout for ranks 2..10 inside the Gothic lancet window
        // (y = 325..1075, optical center 700), clear of corner medallions and trefoil finials.
        let layout = pipLayout(for: rank)
        let pipSize: CGFloat = rank.rawValue >= 9 ? 146 : (rank.rawValue >= 7 ? 156 : 168)
        for pip in layout {
            if colors.pipNeedsBrightRim {
                let rimPath = suitPath(suit: suit, cx: pip.x, cy: pip.y, size: pipSize * 1.18, flip: pip.flip)
                art.panes.append(Pane(path: rimPath, color: CathedralePalette.medallionIvory, kind: .pale, lead: false, layer: 1))
            }
            let path = suitPath(suit: suit, cx: pip.x, cy: pip.y, size: pipSize, flip: pip.flip)
            art.panes.append(Pane(path: path, color: colors.pipFill, kind: .colored, lead: !colors.pipNeedsBrightRim, layer: 1))
        }
        return art
    }

    private struct PipPlacement {
        var x: CGFloat
        var y: CGFloat
        var flip: Bool
    }

    private static func pipLayout(for rank: Rank) -> [PipPlacement] {
        let cx: CGFloat = 500
        let xl: CGFloat = 342
        let xr: CGFloat = 658
        let yMid: CGFloat = 700

        switch rank {
        case .two:
            return [
                PipPlacement(x: cx, y: 380, flip: false),
                PipPlacement(x: cx, y: 1020, flip: true)
            ]
        case .three:
            return [
                PipPlacement(x: cx, y: 350, flip: false),
                PipPlacement(x: cx, y: yMid, flip: false),
                PipPlacement(x: cx, y: 1050, flip: true)
            ]
        case .four:
            return [
                PipPlacement(x: xl, y: 370, flip: false),
                PipPlacement(x: xr, y: 370, flip: false),
                PipPlacement(x: xl, y: 1030, flip: true),
                PipPlacement(x: xr, y: 1030, flip: true)
            ]
        case .five:
            return [
                PipPlacement(x: xl, y: 360, flip: false),
                PipPlacement(x: xr, y: 360, flip: false),
                PipPlacement(x: cx, y: yMid, flip: false),
                PipPlacement(x: xl, y: 1040, flip: true),
                PipPlacement(x: xr, y: 1040, flip: true)
            ]
        case .six:
            return [
                PipPlacement(x: xl, y: 350, flip: false),
                PipPlacement(x: xr, y: 350, flip: false),
                PipPlacement(x: xl, y: yMid, flip: false),
                PipPlacement(x: xr, y: yMid, flip: false),
                PipPlacement(x: xl, y: 1050, flip: true),
                PipPlacement(x: xr, y: 1050, flip: true)
            ]
        case .seven:
            // Optically balanced 7-pip layout (center of mass = 698.6, eliminating the lower-half void):
            // Row 1 (350) -> Row 2 center (560) -> Row 3 (775) -> Row 4 (1040).
            return [
                PipPlacement(x: xl, y: 350, flip: false),
                PipPlacement(x: xr, y: 350, flip: false),
                PipPlacement(x: cx, y: 560, flip: false),
                PipPlacement(x: xl, y: 775, flip: false),
                PipPlacement(x: xr, y: 775, flip: false),
                PipPlacement(x: xl, y: 1040, flip: true),
                PipPlacement(x: xr, y: 1040, flip: true)
            ]
        case .eight:
            // Exact symmetric 180-unit vertical rhythm around y = 700.
            return [
                PipPlacement(x: xl, y: 340, flip: false),
                PipPlacement(x: xr, y: 340, flip: false),
                PipPlacement(x: cx, y: 520, flip: false),
                PipPlacement(x: xl, y: yMid, flip: false),
                PipPlacement(x: xr, y: yMid, flip: false),
                PipPlacement(x: cx, y: 880, flip: true),
                PipPlacement(x: xl, y: 1060, flip: true),
                PipPlacement(x: xr, y: 1060, flip: true)
            ]
        case .nine:
            // Four evenly spaced side rows (step 250) + dead-center pip at y = 700.
            let y1: CGFloat = 325
            let y2: CGFloat = 575
            let y3: CGFloat = 825
            let y4: CGFloat = 1075
            return [
                PipPlacement(x: xl, y: y1, flip: false),
                PipPlacement(x: xr, y: y1, flip: false),
                PipPlacement(x: xl, y: y2, flip: false),
                PipPlacement(x: xr, y: y2, flip: false),
                PipPlacement(x: cx, y: yMid, flip: false),
                PipPlacement(x: xl, y: y3, flip: true),
                PipPlacement(x: xr, y: y3, flip: true),
                PipPlacement(x: xl, y: y4, flip: true),
                PipPlacement(x: xr, y: y4, flip: true)
            ]
        case .ten:
            // Four evenly spaced side rows (step 250) + symmetric upper/lower center pips (450, 950).
            let y1: CGFloat = 325
            let y2: CGFloat = 575
            let y3: CGFloat = 825
            let y4: CGFloat = 1075
            return [
                PipPlacement(x: xl, y: y1, flip: false),
                PipPlacement(x: xr, y: y1, flip: false),
                PipPlacement(x: cx, y: 450, flip: false),
                PipPlacement(x: xl, y: y2, flip: false),
                PipPlacement(x: xr, y: y2, flip: false),
                PipPlacement(x: xl, y: y3, flip: true),
                PipPlacement(x: xr, y: y3, flip: true),
                PipPlacement(x: cx, y: 950, flip: true),
                PipPlacement(x: xl, y: y4, flip: true),
                PipPlacement(x: xr, y: y4, flip: true)
            ]
        default:
            return []
        }
    }

    // MARK: - Card Back: Symmetric Gothic Rose Window (Rosácea)

    static func buildRoseWindowBack() -> CardArtwork {
        var art = CardArtwork(isBack: true)
        let inner = outerLeadOffset + frontBorderThickness
        art.panes.append(Pane(path: rect(inner, inner, designWidth - 2 * inner, designHeight - 2 * inner), color: backFieldMidnight))
        // Symmetric stained-glass outer border matching all front faces (same width, lead cames,
        // and Internal Light response so front & back read as one cohesive stained-glass slab).
        addBackStainedGlassBorder(&art)

        let cx = designWidth / 2
        let cy = designHeight / 2

        // Symmetric double-pointed cathedral arch frame around the Rose Window
        let frameOuter = lancet(x0: 152, x1: 848, bottom: 1244, spring: 420, apex: 132)
        art.panes.append(Pane(path: frameOuter, color: CathedralePalette.gold, kind: .goldGlass))
        let frameInner = lancet(x0: 196, x1: 804, bottom: 1198, spring: 440, apex: 186)
        art.panes.append(Pane(path: frameInner, color: RGB(0x12327F)))

        // Top and bottom trefoil spandrel accents inside the lancet frame
        art.panes.append(Pane(path: trefoil(cx: cx, cy: 292, radius: 48), color: CathedralePalette.ruby, layer: 1))
        art.panes.append(Pane(path: circle(cx, 292, 16), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 1))
        art.panes.append(Pane(path: trefoil(cx: cx, cy: 1102, radius: 48), color: CathedralePalette.ruby, layer: 1))
        art.panes.append(Pane(path: circle(cx, 1102, 16), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 1))

        // Rose Window (12-fold rotational symmetry): outer gold ring FIRST so petals sit cleanly on top.
        let n = 12
        func ringPoint(_ r: CGFloat, _ a: CGFloat) -> CGPoint { P(cx + cos(a) * r, cy + sin(a) * r) }
        let rCenter: CGFloat = 76
        let r1: CGFloat = 150
        let r2: CGFloat = 262
        let r3: CGFloat = 300

        art.panes.append(Pane(path: circle(cx, cy, r3), color: CathedralePalette.gold, kind: .goldGlass, layer: 1))

        // 12 outer jewel petals
        let petalColors: [RGB] = [CathedralePalette.ruby, CathedralePalette.cobalt, CathedralePalette.emerald, CathedralePalette.cobalt]
        for k in 0..<n {
            let a0 = CGFloat(k) / CGFloat(n) * 2 * .pi - .pi / 2
            let a1 = CGFloat(k + 1) / CGFloat(n) * 2 * .pi - .pi / 2
            let am = (a0 + a1) / 2
            let p = CGMutablePath()
            p.move(to: ringPoint(r1, a0))
            p.addQuadCurve(to: ringPoint(r2, am), control: ringPoint(r2 * 0.98, a0))
            p.addQuadCurve(to: ringPoint(r1, a1), control: ringPoint(r2 * 0.98, a1))
            p.addArc(center: P(cx, cy), radius: r1, startAngle: a1, endAngle: a0, clockwise: true)
            p.closeSubpath()
            art.panes.append(Pane(path: p, color: petalColors[k % 4], layer: 1))
        }

        // 12 inner alternating gold & ivory petals
        for k in 0..<n {
            let a0 = CGFloat(k) / CGFloat(n) * 2 * .pi - .pi / 2
            let a1 = CGFloat(k + 1) / CGFloat(n) * 2 * .pi - .pi / 2
            let p = CGMutablePath()
            p.move(to: ringPoint(rCenter, a0))
            p.addLine(to: ringPoint(r1, a0))
            p.addArc(center: P(cx, cy), radius: r1, startAngle: a0, endAngle: a1, clockwise: false)
            p.addLine(to: ringPoint(rCenter, a1))
            p.addArc(center: P(cx, cy), radius: rCenter, startAngle: a1, endAngle: a0, clockwise: true)
            p.closeSubpath()
            let isGold = (k % 2 == 0)
            art.panes.append(Pane(path: p, color: isGold ? CathedralePalette.goldBright : CathedralePalette.ivory, kind: isGold ? .goldGlass : .pale, layer: 2))
        }

        // Center ruby heart + tiny golden boss
        art.panes.append(Pane(path: circle(cx, cy, rCenter), color: CathedralePalette.ruby, layer: 2))
        art.panes.append(Pane(path: circle(cx, cy, 26), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 3))
        return art
    }

    // MARK: - CoreGraphics Renderer

    static func renderArt(
        _ art: CardArtwork,
        rankLabel: String?,
        suit: Suit?,
        palette: CathedraleSuitPalette,
        in ctx: CGContext,
        size: CGSize
    ) {
        let scaleX = size.width / designWidth
        let scaleY = size.height / designHeight
        ctx.saveGState()
        ctx.scaleBy(x: scaleX, y: scaleY)

        // Fill base lead background so no transparent seams ever appear between panes
        ctx.setFillColor(CathedralePalette.lead.cg())
        ctx.fill(CGRect(x: 0, y: 0, width: designWidth, height: designHeight))

        // Paint panes sorted by layer, drawing lead cames per layer so upper layers cleanly overlap lower lead.
        let layers = Set(art.panes.map(\.layer)).sorted()
        for layer in layers {
            let group = art.panes.filter { $0.layer == layer }
            for pane in group {
                drawGlass(ctx, pane)
            }
            let leadPaths = group.filter(\.lead).map(\.path)
            if !leadPaths.isEmpty {
                drawLead(ctx, leadPaths, width: leadWidth * (layer >= 2 ? 0.78 : 0.92))
            }
        }

        // Grisaille fine painted linework (court faces, eyebrows, eyes, nose, mouth)
        if !art.grisaille.isEmpty {
            ctx.saveGState()
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            for g in art.grisaille {
                ctx.addPath(g.path)
                if g.fill {
                    ctx.setFillColor(CathedralePalette.lead.cg(g.alpha))
                    ctx.fillPath()
                } else {
                    ctx.setStrokeColor(CathedralePalette.lead.cg(g.alpha))
                    ctx.setLineWidth(g.width)
                    ctx.strokePath()
                }
            }
            ctx.restoreGState()
        }

        // Outer lead frame
        let outerFrame = rect(outerLeadOffset * 0.5, outerLeadOffset * 0.5, designWidth - outerLeadOffset, designHeight - outerLeadOffset)
        drawLead(ctx, [outerFrame], width: leadWidth * 1.05)

        // Top-left and bottom-right corner index medallions
        if let rankLabel, let suit {
            drawIndices(ctx, rank: rankLabel, suit: suit, palette: palette)
        }

        ctx.restoreGState()
    }
}

