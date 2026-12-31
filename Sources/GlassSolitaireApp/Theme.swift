import SwiftUI
import simd

/// Procedural metallic surface pattern rendered in `feltFragment` (`CardTableShaders.metal`).
/// Raw values mirror the `patternKind` switch in Metal.
enum MetallicPatternKind: UInt32, Sendable, Equatable {
    /// Standing-wave / Chladni-inspired harmonic interference rings & smooth harmonic contours.
    case resonance = 1
    /// Flowing parallel metallic ripples & gentle fluid wave swells with directional sheen.
    case waves = 2
    /// Fine-brushed satin metallic weave with subtle organic contour flow.
    case lawn = 3
    /// Deep satin metallic silk swirls & subtle botanical curves with rich specular depth.
    case forbiddenFruit = 4
    /// Dark brushed titanium/obsidian finish with a subtle geometric eclipse specular arc.
    case obsidian = 5
    /// Coastal sunset anodized horizon with gentle brushed tide swells.
    case itanhaem = 6
    /// Deep black starry cosmos with subtle indigo-violet nebula depth.
    case universe = 7
    /// High-altitude sky with full cumulus clouds and a thin curved grass horizon at the bottom.
    case sky = 8
    /// Open sky over a calm sea that reflects the clouds. No land or grass.
    case seaSky = 9
}

/// Complete, data-driven specification for one procedural metallic table collection.
/// Adding a future collection is a single entry in `FeltTheme.spec`.
struct MetallicCollectionSpec: Sendable, Equatable {
    /// Deepest shadow / trough metallic tone (sRGB 0...1).
    var shadow: SIMD3<Float>
    /// Mid-tone satin metallic body (sRGB 0...1).
    var mid: SIMD3<Float>
    /// Brightest grazing specular accent tone (sRGB 0...1).
    var highlight: SIMD3<Float>
    /// Procedural pattern family evaluated in `CardTableShaders.metal`.
    var pattern: MetallicPatternKind
    /// Anisotropic brushed-grain intensity (0...1).
    var brushStrength: Float
    /// Fine micro-metallic flake shimmer intensity (0...1).
    var flakeStrength: Float
    /// Grazing studio specular sheen intensity (0...1).
    var sheenStrength: Float
    /// Pattern relief contrast (kept calm so cards remain effortlessly legible).
    var patternStrength: Float
    /// Complementary card-back color for classic vector backs (sRGB 0...1).
    var cardBack: SIMD3<Float>

    static func srgb(_ hex: UInt32) -> SIMD3<Float> {
        let r = Float((hex >> 16) & 0xFF) / 255.0
        let g = Float((hex >> 8) & 0xFF) / 255.0
        let b = Float(hex & 0xFF) / 255.0
        return SIMD3<Float>(r, g, b)
    }
}

enum FeltTheme: String, CaseIterable, Identifiable, Sendable {
    case lawn
    case resonance
    case waves
    case forbiddenFruit
    case obsidian
    case itanhaem
    case universe
    case sky
    case seaSky

    var id: String { rawValue }

    /// Decodes both current metallic collection raw values and legacy felt raw values
    /// so saved player profiles upgrade seamlessly.
    init?(persistedRawValue raw: String) {
        if let direct = FeltTheme(rawValue: raw) {
            self = direct
            return
        }
        switch raw {
        case "classicGreen": self = .lawn
        case "royalBlue": self = .resonance
        case "burgundy": self = .forbiddenFruit
        case "slate": self = .obsidian
        default: return nil
        }
    }

    var label: String {
        switch self {
        case .lawn: "Lawn"
        case .resonance: "Resonance"
        case .waves: "Waves"
        case .forbiddenFruit: "Forbidden Fruit"
        case .obsidian: "Obsidian"
        case .itanhaem: "Itanhaém"
        case .universe: "Universe"
        case .sky: "Sky"
        case .seaSky: "Sea Sky"
        }
    }

    var localizationKey: String {
        switch self {
        case .lawn: "felt.lawn"
        case .resonance: "felt.resonance"
        case .waves: "felt.waves"
        case .forbiddenFruit: "felt.forbiddenFruit"
        case .obsidian: "felt.obsidian"
        case .itanhaem: "felt.itanhaem"
        case .universe: "felt.universe"
        case .sky: "felt.sky"
        case .seaSky: "felt.seaSky"
        }
    }

    /// Data-driven metallic specification for each collection.
    var spec: MetallicCollectionSpec {
        switch self {
        case .lawn:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x288040),
                mid: MetallicCollectionSpec.srgb(0x009562),
                highlight: MetallicCollectionSpec.srgb(0x588317),
                pattern: .lawn,
                brushStrength: 0.44,
                flakeStrength: 0.24,
                sheenStrength: 0.36,
                patternStrength: 0.34,
                cardBack: SIMD3<Float>(0.08, 0.20, 0.40)
            )
        case .resonance:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x05308C),
                mid: MetallicCollectionSpec.srgb(0x005289),
                highlight: MetallicCollectionSpec.srgb(0x0A7497),
                pattern: .resonance,
                brushStrength: 0.34,
                flakeStrength: 0.30,
                sheenStrength: 0.46,
                patternStrength: 0.46,
                cardBack: SIMD3<Float>(0.42, 0.08, 0.14)
            )
        case .waves:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x00918A),
                mid: MetallicCollectionSpec.srgb(0x0099A6),
                highlight: MetallicCollectionSpec.srgb(0x00A282),
                pattern: .waves,
                brushStrength: 0.40,
                flakeStrength: 0.28,
                sheenStrength: 0.44,
                patternStrength: 0.44,
                cardBack: SIMD3<Float>(0.06, 0.18, 0.34)
            )
        case .forbiddenFruit:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x840016),
                mid: MetallicCollectionSpec.srgb(0x990011),
                highlight: MetallicCollectionSpec.srgb(0xB60017),
                pattern: .forbiddenFruit,
                brushStrength: 0.36,
                flakeStrength: 0.26,
                sheenStrength: 0.48,
                patternStrength: 0.44,
                cardBack: SIMD3<Float>(0.08, 0.22, 0.18)
            )
        case .obsidian:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x18181A),
                mid: MetallicCollectionSpec.srgb(0x262A2B),
                highlight: MetallicCollectionSpec.srgb(0x838681),
                pattern: .obsidian,
                brushStrength: 0.50,
                flakeStrength: 0.22,
                sheenStrength: 0.52,
                patternStrength: 0.48,
                cardBack: SIMD3<Float>(0.05, 0.28, 0.34)
            )
        case .itanhaem:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x0089B8),
                mid: MetallicCollectionSpec.srgb(0x604FA7),
                highlight: MetallicCollectionSpec.srgb(0xD94539),
                pattern: .itanhaem,
                brushStrength: 0.42,
                flakeStrength: 0.28,
                sheenStrength: 0.44,
                patternStrength: 0.42,
                cardBack: SIMD3<Float>(0.16, 0.14, 0.36)
            )
        case .universe:
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x2B2A32),
                mid: MetallicCollectionSpec.srgb(0x222C2F),
                highlight: MetallicCollectionSpec.srgb(0xF0F0EE),
                pattern: .universe,
                brushStrength: 0.12,
                flakeStrength: 0.38,
                sheenStrength: 0.22,
                patternStrength: 0.46,
                cardBack: SIMD3<Float>(0.17, 0.16, 0.20)
            )
        case .sky:
            // Reference palette (see CREDITS.md): Sky 20-0152 TPM (#97BBD8), Sky variation 20-0171 TPM (#0099A6),
            // Cloud 11-4201 TCX (#F0EEE9), Grass 20-0185 TPM (#588317).
            return MetallicCollectionSpec(
                // Han Blue 20-0152 TPM stays the palette anchor; the shader lifts and saturates it.
                shadow: MetallicCollectionSpec.srgb(0x97BBD8),
                mid: MetallicCollectionSpec.srgb(0x0099A6),
                highlight: MetallicCollectionSpec.srgb(0xF0EEE9),
                pattern: .sky,
                brushStrength: 0.0,
                flakeStrength: 0.0,
                sheenStrength: 0.0,
                patternStrength: 0.40,
                cardBack: SIMD3<Float>(0.08, 0.26, 0.44)
            )
        case .seaSky:
            // Same sky palette family as Sky (see CREDITS.md), without the grass horizon.
            return MetallicCollectionSpec(
                shadow: MetallicCollectionSpec.srgb(0x97BBD8),
                mid: MetallicCollectionSpec.srgb(0x0099A6),
                highlight: MetallicCollectionSpec.srgb(0xF0EEE9),
                pattern: .seaSky,
                brushStrength: 0.0,
                flakeStrength: 0.0,
                sheenStrength: 0.0,
                patternStrength: 0.40,
                cardBack: SIMD3<Float>(0.06, 0.22, 0.40)
            )
        }
    }

    var base: Color {
        let c = spec.shadow
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }

    var mid: Color {
        let c = spec.mid
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }

    var highlight: Color {
        let c = spec.highlight
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }

    var cardBack: Color {
        let c = spec.cardBack
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }

    var cardBackInk: Color {
        Color.white
    }
}

enum ClockFormat {
    private static let maxDisplaySeconds: Double = 1e9

    static func string(seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let clamped = min(max(0, seconds), maxDisplaySeconds)
        let total = Int(clamped.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
