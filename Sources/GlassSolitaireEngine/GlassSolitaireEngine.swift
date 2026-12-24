import Foundation

/// Native Apple Silicon engine for Glass Solitaire (220 solitaire games).
/// Rules follow the standard published rules of each solitaire game. Numbered deals use this package's own generator.
public enum GlassSolitaireEngineInfo {
    public static let engineVersion = "1.0.0"
    public static let targetTriple = "arm64-apple-macos27.0"
}
