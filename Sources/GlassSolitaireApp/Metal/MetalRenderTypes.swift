import Foundation
import simd
import GlassSolitaireEngine

/// How the table image is laid over the felt. Mirrors TileScale and FeltBackground.
enum FeltTileMode: UInt32, Sendable, Equatable {
    case none = 0
    /// Repeat the image at its point size (TileScale.tile).
    case tile = 1
    /// Stretch the image to the viewport (TileScale.stretch).
    case stretch = 2
    /// Aspect-fill, centered (TileScale.aspect, TableTileFrame.cover).
    case aspectFill = 3
}

/// Mirror of FeltUniforms in Shaders/CardTableShaders.metal. Size 128, 16-byte aligned.
struct FeltUniforms: Equatable, Sendable {
    var viewportSize: SIMD2<Float> = .zero
    var tilePixelSize: SIMD2<Float> = .zero
    var tilePointSize: SIMD2<Float> = .zero
    var pad0: SIMD2<Float> = .zero
    var highlight: SIMD4<Float> = SIMD4(0, 0, 0, 1)
    var base: SIMD4<Float> = SIMD4(0, 0, 0, 1)
    var midColor: SIMD4<Float> = SIMD4(0, 0, 0, 1)
    /// (brushStrength, flakeStrength, sheenStrength, patternStrength)
    var metallicParams: SIMD4<Float> = .zero
    var gradientStart: Float = 40
    var gradientEnd: Float = 980
    var tileMode: UInt32 = 0
    var patternKind: UInt32 = 0
    var grainStrength: Float = 0.018
    var vignetteStrength: Float = 0.10
    var pixelsPerPoint: Float = 2
    var maxCardZ: Float = 0
}

/// Mirror of MetallicReflectionUniforms in Shaders/CardTableShaders.metal. Size 32, 16-byte aligned.
/// Drives the soft satin card sheen on the procedural metallic tables. It has no time field:
/// the sheen depends only on where the cards are, so drawing stays on demand.
struct MetallicReflectionUniforms: Equatable, Sendable {
    /// Linear RGB of the Frisco internal light; w = strength (0 disables the reflection).
    var tint: SIMD4<Float> = .zero
    var canvasOrigin: SIMD2<Float> = .zero
    var cardCount: UInt32 = 0
    var pad0: UInt32 = 0

    /// Peak sheen strength on the metallic surface (calibrated to stay subtle and organic).
    static let strength: Float = 0.145
    /// Upper bound on cards evaluated per pixel (covers every variant, including Spider).
    static let maxCards = 256
}

/// Mirror of TableTransform in Shaders/CardTableShaders.metal. Size 16, 16-byte aligned.
struct TableTransform: Equatable, Sendable {
    var viewportSize: SIMD2<Float> = .zero
    var canvasOrigin: SIMD2<Float> = .zero
}

/// Mirror of SlotInstance in Shaders/CardTableShaders.metal. Size 48, 16-byte aligned.
struct SlotInstance: Equatable, Sendable {
    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    var cornerRadius: Float = 0
    var lineWidth: Float = 1.2
    /// Matches EmptySlot: black at 16 %.
    var fillAlpha: Float = 0.16
    /// Matches EmptySlot: white at 38 %.
    var strokeAlpha: Float = 0.38
    /// Optional highlight ring (sRGB RGBA). Alpha == 0 uses the default white outline.
    var ringColor: SIMD4<Float> = .zero
}

/// Mirror of DecoratorInstance in Shaders/CardTableShaders.metal. Stride 40, 8-byte aligned.
/// One textured quad for a table decorator drawn inside the Metal pass: an empty-slot glyph
/// (foundation suit, stock recycle arrow, free-cell dot) or a pile count badge.
struct DecoratorInstance: Equatable, Sendable {
    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    /// Slice in the decorator texture2d_array.
    var sliceIndex: UInt32 = 0
    /// UV of the quad's bottom-right corner inside its slice (slices share one size).
    var uvMax: SIMD2<Float> = SIMD2(1, 1)
    var pad0: Float = 0
}

/// A decorator before rasterization. The renderer turns it into a DecoratorInstance and a
/// texture slice, cached per text, size, and Retina backing scale.
enum TableDecoratorStyle: UInt8, Sendable, Hashable {
    /// Empty-slot glyph: semibold serif, white at 62 %, like the SwiftUI slot symbol.
    case slotSymbol
    /// Pile count: semibold system font, white on a black capsule at 50 %.
    case pileBadge
}

struct TableDecorator: Equatable, Sendable, Hashable {
    var style: TableDecoratorStyle
    var text: String
    /// Canvas points, top-left origin.
    var center: SIMD2<Float>
    /// Card scale (metrics.scale).
    var scale: Float
    /// Pile index this badge belongs to (-1 for empty-slot glyphs or anonymous badges).
    var pileIndex: Int = -1
}

/// Mirror of CardInstance in Shaders/CardTableShaders.metal. Stride 112, 16-byte aligned.
struct CardInstance: Equatable, Sendable {
    static let noOverlay: UInt32 = 0xFFFF_FFFF
    static let flagDimmed: UInt32 = 1 << 0
    /// Dragged (held) or flying card: drawn after the pile count badges so no stationary
    /// decorator ever covers it or its shadow.
    static let flagMoving: UInt32 = 1 << 1
    /// Card in the hand (drag). The motion engine follows the pointer with it.
    static let flagHeld: UInt32 = 1 << 2
    /// Procedural paper-edge slice drawn beneath a multi-card stack (Stock, Waste, Foundations,
    /// Reserve) for physical deck thickness. Always stationary (never moving or held).
    static let flagStackEdge: UInt32 = 1 << 4
    /// Frisco only: the real face of the card directly beneath the top card of a face-up
    /// single-rect pile (waste, foundations). Drawn behind the top card so it refracts it.
    /// Never interactive; hidden while the victory cascade replaces that pile.
    static let flagUnderStackFace: UInt32 = 1 << 5
    /// Frisco stack-edge slice drawn as a translucent glass rim instead of a paper slab.
    static let flagGlassEdge: UInt32 = 1 << 6
    /// Landed card of a cascade whose parent cards are still flying: it has settled (not moving,
    /// so lighting and shadows stay at rest) but must be drawn in the moving pass, in cascade
    /// order, so a parent still in flight never paints over its already-landed children.
    static let flagDrawWithMoving: UInt32 = 1 << 7
    /// Cards drawn after the pile count badges: flying / held cards and landed cascade children.
    static let movingPassMask: UInt32 = flagMoving | flagDrawWithMoving
    /// Bits 8...12: resting card count of the pile this card tops (0 = unknown / single).
    static let stackCountMask: UInt32 = 0x1F << 8
    /// No card identity (tests, anonymous instances). The motion engine draws these as given.
    static let noCardID: Int32 = -1

    var center: SIMD2<Float> = .zero
    var size: SIMD2<Float> = .zero
    /// 0 = resting on the table, 1 = lifted in the hand.
    var elevation: Float = 0
    /// Rotation around the card center in radians (positive = clockwise in flipped coords).
    var rotationZ: Float = 0
    /// Horizontal scale factor (used for lift scale and stock-deal flip).
    var scaleX: Float = 1
    /// Vertical scale factor (used for lift scale).
    var scaleY: Float = 1
    var cornerRadius: Float = 8
    /// Texture array slice index: 0..51 faces, 52 card back.
    var sliceIndex: UInt32 = 0
    /// Optional overlay slice (53..56 for ClassicDeck covered suit mark), or noOverlay.
    var overlaySlice: UInt32 = CardInstance.noOverlay
    /// Highlight ring stroke width in points (0 disables the ring).
    var ringWidth: Float = 0
    /// Selection / destination / hint ring color (sRGB RGBA).
    var highlightColor: SIMD4<Float> = .zero
    var opacity: Float = 1
    /// Subtle dark border inside the rounded card edge (0.28 for built-in/classic paper cards).
    var borderAlpha: Float = 0
    /// Card scale relative to CardMetrics.design.width (86 pt).
    var cardScale: Float = 1
    var flags: UInt32 = 0
    // Phase 3 motion fields.
    /// Stable card identity for the motion engine, or noCardID.
    var cardID: Int32 = CardInstance.noCardID
    /// Slice of this card's face (used by the 3D flip; sliceIndex stays the resting side).
    var faceSlice: UInt32 = 0
    /// 3D flip around the vertical axis in radians: 0 = face, pi = back.
    var flipAngle: Float = 0
    /// 3D tilt around the horizontal axis (pitch), radians.
    var tiltX: Float = 0
    /// 3D tilt around the vertical axis (roll), radians.
    var tiltY: Float = 0
    /// Position inside a dragged stack: 0 = grabbed card, 1... = trailing cards. -1 = not held.
    var stackIndex: Int32 = -1
    var motionPad: Float = 0
}

/// Cache key for the active cardset's MTLTextureType.type2DArray.
struct CardAtlasKey: Equatable, Hashable, Sendable {
    var cardsetID: String
    /// Only affects the texture array when the cardset uses the built-in themed card back.
    var backTheme: FeltTheme
    /// Rounded backing scale (1, 2, or 3) so Retina displays get crisp mipmapped textures.
    var backingScale: Int
}

/// Initial pose for a card entering the scene mid-transition (e.g. a card dealt from a
/// face-down stock or returning from waste to stock on Draw-3 undo / recycle).
struct CardSpawnTransition: Equatable, Sendable {
    var origin: SIMD2<Float>
    var faceDown: Bool
}

/// Physical thickness parameters for squarely stacked card piles (Stock, Waste, Foundations, Reserve).
enum PileStackVolume {
    /// Per-layer offset in design points (down-right, matching the table's top-left lighting).
    static let stepX: Float = 0.70
    static let stepY: Float = 0.90

    /// Visible under-deck paper-edge slices for a pile with restingCardCount cards.
    /// 0-1 cards = flat single card; 2 cards = 1 slice (tangible 2-card thickness); caps at 5.
    static func layerCount(for restingCardCount: Int) -> Int {
        switch restingCardCount {
        case ...1: return 0
        case 2: return 1
        case 3...5: return 2
        case 6...10: return 3
        case 11...16: return 4
        default: return 5
        }
    }

    /// Vertical protrusion in design points below the top card's bottom edge.
    static func bottomThickness(for restingCardCount: Int) -> Float {
        Float(layerCount(for: restingCardCount)) * stepY
    }

    /// Generates the crisp ivory paper-edge slices beneath a multi-card stack, ordered back-to-front.
    static func makeEdgeSlices(
        slotCenter: SIMD2<Float>,
        cardSize: SIMD2<Float>,
        cornerRadius: Float,
        cardScale: Float,
        restingCount: Int,
        pileIndex: Int = -1
    ) -> [CardInstance] {
        let layers = layerCount(for: restingCount)
        guard layers > 0 else { return [] }
        var slices: [CardInstance] = []
        slices.reserveCapacity(layers)
        for layer in (1...layers).reversed() {
            let t: Float = layers > 1 ? Float(layer - 1) / Float(layers - 1) : 0
            let paperColor = SIMD4<Float>(
                0.95 - 0.12 * t,
                0.94 - 0.13 * t,
                0.90 - 0.14 * t,
                1.0
            )
            let offset = SIMD2<Float>(
                Float(layer) * stepX * cardScale,
                Float(layer) * stepY * cardScale
            )
            let slice = CardInstance(
                center: slotCenter + offset,
                size: cardSize,
                elevation: layer == layers ? 0.05 : 0,
                rotationZ: 0,
                scaleX: 1,
                scaleY: 1,
                cornerRadius: cornerRadius,
                sliceIndex: CardSliceLayout.backSlice,
                overlaySlice: CardInstance.noOverlay,
                ringWidth: 0,
                highlightColor: paperColor,
                opacity: 1,
                borderAlpha: 0.44,
                cardScale: cardScale,
                flags: CardInstance.flagStackEdge,
                cardID: CardInstance.noCardID,
                stackIndex: Int32(pileIndex)
            )
            slices.append(slice)
        }
        return slices
    }
}

/// One pile participating in the victory cascade, ordered bottom-to-top (index 0 = bottom / Ace,
/// last = top / King). As cards launch top-down, the motion engine reveals the next unlaunched
/// card underneath, shrinks the pile's stack-edge volume and count badge, and leaves the slot
/// completely empty once the last card launches.
struct VictoryPile: Equatable, Sendable {
    var pileIndex: Int
    /// Cards in this pile ordered bottom-to-top (last launches first).
    var cards: [CardInstance]
    /// Slot center in canvas points (for stack-edge slices).
    var slotCenter: SIMD2<Float>
    var cardSize: SIMD2<Float>
    var cornerRadius: Float
    var cardScale: Float
    /// True for squarely stacked piles (foundations, stock, waste, reserve); false for fanned columns.
    var isSingleRectStack: Bool
    /// Base Y coordinate of the pile's count badge (without stackBottom protrusion).
    var badgeBaseY: Float
}

/// Explicit stage and within-stage order for a card in an initial deal animation.
/// Stage 0: face-down non-waste cards.
/// Stage 1: face-up non-waste cards (flip 3D face-down -> face-up as they fly).
/// Stage 2: waste / initial stock-turn cards, dealt last.
struct DealCardPlan: Equatable, Sendable {
    var stage: UInt8
    var order: Int
}

/// Snapshot of the table's instanced Metal geometry, in canvas coordinates (top-left origin).
/// Frisco Liquid Glass look for one frame: internal light colors (linear RGB) and ray tracing.
struct GlassAppearance: Equatable, Sendable {
    var glowCoreLinear: SIMD3<Float> = GlassAppearance.linear(FriscoGlowColor.fogCity.coreSRGB)
    var glowHighlightLinear: SIMD3<Float> = GlassAppearance.linear(FriscoGlowColor.fogCity.highlightSRGB)
    var rayTracing: Bool = true
    /// True for Frisco Classic & Monochrome: suits, numbers and artwork sit ON TOP
    /// of the frosted glass in glossy onyx / colored Liquid Glass. False for 3 (Etched / Gravado),
    /// where the center design stays embedded inside the glass (corner indices stay on top).
    var foregroundOnTop: Bool = true
    /// True for the procedural Cathédrale Gothic stained-glass deck (full-bleed leaded glass +
    /// luminous outer stained-glass border reacting to Internal Light).
    var stainedGlass: Bool = false

    init() {}

    init(glow: FriscoGlowColor, customGlowHex: String = FriscoGlowColor.defaultCustomHex, rayTracing: Bool) {
        glowCoreLinear = Self.linear(glow.coreSRGB(customHex: customGlowHex))
        glowHighlightLinear = Self.linear(glow.highlightSRGB(customHex: customGlowHex))
        self.rayTracing = rayTracing
        self.foregroundOnTop = true
        self.stainedGlass = false
    }

    init(glow: FriscoGlowColor, customGlowHex: String = FriscoGlowColor.defaultCustomHex, variation: FriscoVariation?, rayTracing: Bool) {
        glowCoreLinear = Self.linear(glow.coreSRGB(customHex: customGlowHex))
        glowHighlightLinear = Self.linear(glow.highlightSRGB(customHex: customGlowHex))
        self.rayTracing = rayTracing
        self.foregroundOnTop = variation != .etched
        self.stainedGlass = false
    }

    init(glow: FriscoGlowColor, customGlowHex: String = FriscoGlowColor.defaultCustomHex, cardsetID: String, rayTracing: Bool) {
        glowCoreLinear = Self.linear(glow.coreSRGB(customHex: customGlowHex))
        glowHighlightLinear = Self.linear(glow.highlightSRGB(customHex: customGlowHex))
        self.rayTracing = rayTracing
        self.stainedGlass = AppearanceID.isCathedraleCardset(cardsetID)
        self.foregroundOnTop = FriscoVariation.from(cardsetID: cardsetID) != .etched
    }

    static func linear(_ c: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3(lin(c.x), lin(c.y), lin(c.z))
    }

    private static func lin(_ c: Float) -> Float {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
}

/// GPU mirror of the glass look plus per-frame ray tracing state. Keep in sync with the shader.
struct GlassUniforms {
    var glowCore: SIMD3<Float>
    var rayTracing: Float
    var glowHighlight: SIMD3<Float>
    var pixelsPerPoint: Float
    var canvasOrigin: SIMD2<Float>
    var viewportPoints: SIMD2<Float>
    var time: Float
    var instanceCount: Float
    var foregroundOnTop: Float = 1
    var maxCardZ: Float = 0
    var movingInfoRange: SIMD2<Float> = .zero
    /// Canvas points (minX, minY, maxX, maxY) outside which no card can cast shadow or AO on the felt.
    var rtShadowBounds: SIMD4<Float> = SIMD4(-1e9, -1e9, 1e9, 1e9)
}

struct MetalTableScene: Equatable, Sendable {
    var glassAppearance = GlassAppearance()
    var slots: [SlotInstance] = []
    /// Logical pile index for each slot in `slots` (parallel array). Used by the motion engine
    /// so empty slots (including foundations) glide in lockstep with cards on sidebar toggle/resize.
    var slotPileIndices: [Int] = []
    /// Empty-slot glyphs, drawn right after the slot outlines and before every card.
    var slotGlyphs: [TableDecorator] = []
    /// All visible cards in draw order. Stationary cards come first, then cards flagged
    /// `flagMoving` (dragged and flying cards).
    var cards: [CardInstance] = []
    /// Logical pile index for each cardID in `cards`. Used by the motion engine so cascade
    /// z-ordering only couples cards that belong to the same logical pile.
    var cardPiles: [Int32: Int] = [:]
    /// Logical card index within its pile (0 = bottom of pile) for each cardID in `cards`.
    var cardPileIndices: [Int32: Int] = [:]
    /// Resting vertical center (canvas points, without presentation/settle offsets) for each cardID.
    var cardRestingY: [Int32: Float] = [:]
    /// Cards currently held at their pre-flight or drop position by `settleOffsets` before
    /// springing to their destination; they must stay in the moving pass during that hold.
    var pendingFlightCardIDs: Set<Int32> = []
    /// Pile count badges, drawn after stationary cards and before moving cards.
    var pileBadges: [TableDecorator] = []
    /// The game is won: the motion engine runs the bouncing-card victory cascade.
    var won: Bool = false
    /// Changes whenever a new deal, replay, or game starts, so motion resets cleanly.
    var dealSerial: Int = 0
    /// False when a change of dealSerial shows a restored saved game, which is drawn
    /// already laid out instead of being dealt in from the stock.
    var dealAnimationEnabled: Bool = true
    /// Canvas size in points (cascade floor and walls).
    var canvasSize: SIMD2<Float> = .zero
    /// Foundation cards that launch the victory cascade (face slices and positions), in launch order.
    var victoryCards: [CardInstance] = []
    /// Piles participating in the victory cascade so cards peel off top-down and empty each pile.
    var victoryPiles: [VictoryPile] = []
    /// Corner radius and border for cascade cards follow the cardset.
    var cardMetricsScale: Float = 1
    /// Starting origin and face side for newly visible cards that need a flight and/or 3D flip.
    var spawnTransitions: [Int32: CardSpawnTransition] = [:]
    /// Cards of a multi-card stock-row deal (Spider deals one card onto each column), including
    /// the previously visible stock top. Empty for draws that land on a single pile.
    var stockRowDeal: Set<Int32> = []
    /// Where the initial deal flies from (the stock / talon slot center), if the game has one.
    var dealOrigin: SIMD2<Float>? = nil
    /// Staged deal plan keyed by cardID. Empty for synthetic test scenes (auto-classified by faceDown).
    var dealPlan: [Int32: DealCardPlan] = [:]
    /// Squarely stacked reserve piles (pile index -> card ids, bottom to top). Their buried cards
    /// are included in the scene cards, and during the opening deal the pile's stack edges and
    /// count badge follow how many of these cards have landed.
    var dealStackedPiles: [Int: [Int32]] = [:]
    /// Stock pile of a game that shows a stock, or -1 when the game has no visible stock.
    /// During the opening deal its count badge also counts the dealt cards still waiting on it.
    var stockPileIndex: Int = -1
    /// Where the stock count badge sits when the stock ends the deal empty (no badge is built
    /// for an empty stock), so the countdown can still be shown while dealt cards wait there.
    var emptyStockBadge: TableDecorator? = nil
    /// Waste pile of a game that shows a waste, or -1. During the opening deal its count badge
    /// shows only the waste cards that have landed.
    var wastePileIndex: Int = -1
}

/// Decides when the display link runs. The table is static most of the time, so the link stays
/// paused until something asks for a frame; after the frame is drawn it pauses again unless
/// continuous animation was requested (Phase 3 motion).
struct MetalFrameScheduler: Equatable, Sendable {
    private(set) var isPaused = true
    private(set) var needsFrame = false
    private(set) var continuous = false
    /// Frames actually drawn since creation. Tests read this.
    private(set) var drawnFrames = 0

    /// Ask for one more frame.
    mutating func requestFrame() {
        needsFrame = true
        isPaused = false
    }

    /// Keep drawing every refresh (animations). false returns to on-demand drawing.
    mutating func setContinuous(_ on: Bool) {
        let wasContinuous = continuous
        continuous = on
        if on {
            isPaused = false
        } else if wasContinuous {
            requestFrame()
        }
    }

    /// Called by the display link. Returns true when this tick should draw.
    mutating func shouldDraw() -> Bool {
        if continuous || needsFrame {
            needsFrame = false
            drawnFrames += 1
            return true
        }
        isPaused = true
        return false
    }

    /// Called after drawing. Pauses the link when nothing else is pending.
    mutating func didDraw() {
        if !continuous && !needsFrame {
            isPaused = true
        }
    }
}

