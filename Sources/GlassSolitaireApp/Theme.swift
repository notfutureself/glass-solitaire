import SwiftUI

enum FeltTheme: String, CaseIterable, Identifiable, Sendable {
    case classicGreen
    case royalBlue
    case burgundy
    case slate

    var id: String { rawValue }

    var label: String {
        switch self {
        case .classicGreen: "Classic Green"
        case .royalBlue: "Royal Blue"
        case .burgundy: "Burgundy"
        case .slate: "Slate"
        }
    }

    var localizationKey: String {
        switch self {
        case .classicGreen: "felt.classicGreen"
        case .royalBlue: "felt.royalBlue"
        case .burgundy: "felt.burgundy"
        case .slate: "felt.slate"
        }
    }

    var base: Color {
        switch self {
        case .classicGreen: Color(red: 0.04, green: 0.33, blue: 0.22)
        case .royalBlue: Color(red: 0.06, green: 0.16, blue: 0.36)
        case .burgundy: Color(red: 0.36, green: 0.07, blue: 0.12)
        case .slate: Color(red: 0.16, green: 0.18, blue: 0.22)
        }
    }

    var highlight: Color {
        switch self {
        case .classicGreen: Color(red: 0.13, green: 0.48, blue: 0.32)
        case .royalBlue: Color(red: 0.16, green: 0.34, blue: 0.60)
        case .burgundy: Color(red: 0.52, green: 0.14, blue: 0.20)
        case .slate: Color(red: 0.30, green: 0.34, blue: 0.40)
        }
    }

    var cardBack: Color {
        switch self {
        case .classicGreen: Color(red: 0.08, green: 0.20, blue: 0.40)
        case .royalBlue: Color(red: 0.42, green: 0.08, blue: 0.14)
        case .burgundy: Color(red: 0.08, green: 0.22, blue: 0.18)
        case .slate: Color(red: 0.05, green: 0.28, blue: 0.34)
        }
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
