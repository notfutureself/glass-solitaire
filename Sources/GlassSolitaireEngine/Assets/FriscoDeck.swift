import CoreGraphics
import Foundation

/// Locates the bundled Frisco Liquid Glass deck (`Resources/FriscoDeck`).
///
/// The foreground artwork layers are derived from Byron Knoll's public-domain (CC0 1.0)
/// vector playing cards, pre-baked with 3D Liquid Glass bevels on transparent alpha so the
/// Metal renderer can composite them over live refracted frosted glass.
public enum FriscoVariation: String, CaseIterable, Sendable, Equatable {
    case classic
    case monochrome
    case etched

    public var cardsetID: String {
        switch self {
        case .classic: AppearanceID.friscoClassic
        case .monochrome: AppearanceID.friscoMonochrome
        case .etched: AppearanceID.friscoEtched
        }
    }

    public var localizationKey: String {
        switch self {
        case .classic: "settings.friscoClassic"
        case .monochrome: "settings.friscoMonochrome"
        case .etched: "settings.friscoEtched"
        }
    }

    public var courtDirectoryName: String {
        "court_\(rawValue)"
    }

    public static func from(cardsetID: String) -> FriscoVariation? {
        allCases.first { $0.cardsetID == cardsetID }
    }
}

public enum FriscoDeck {
    public static let directoryName = "FriscoDeck"

    /// Frisco faces are drawn centered at this fraction of the card slice, so the corner
    /// indices, pips and court art keep the same breathing room from the card edge as the
    /// Classic deck (whose faces are fitted inside a paper margin). The card back is unchanged.
    public static let faceContentScale: CGFloat = 0.936

    /// Destination rectangle for a Frisco face inside a card slice of `size`, centered.
    public static func faceContentRect(in size: CGSize) -> CGRect {
        let w = size.width * faceContentScale
        let h = size.height * faceContentScale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
    public static let expectedFileCount = 129

    /// Searches the app bundle first, then paths beside the executable, then the source tree in debug builds.
    public static func locate(
        fileManager: FileManager = .default,
        bundle: Bundle = .main,
        searchRoots: [URL]? = nil
    ) -> URL? {
        if let resourceURL = bundle.resourceURL {
            let bundled = resourceURL.appendingPathComponent(directoryName, isDirectory: true)
            if let found = accept(bundled, fileManager: fileManager) {
                return found
            }
        }
        for root in searchRoots ?? defaultRoots(fileManager: fileManager) {
            if let found = directory(near: root, fileManager: fileManager) {
                return found
            }
        }
        if searchRoots == nil, let sourceTree = sourceTreeDirectory(fileManager: fileManager) {
            return sourceTree
        }
        return nil
    }

    public static func faceURL(rank: Rank, suit: Suit, variation: FriscoVariation, in directory: URL) -> URL {
        let filename = "\(rankToken(rank))_of_\(suitToken(suit)).png"
        let folder = isCourt(rank) ? variation.courtDirectoryName : "faces"
        return directory
            .appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent(filename)
    }

    /// Grayscale masks (white = old corner rank glyph) used to clear the printed corner ranks
    /// before the runtime-drawn New York Bold indices replace them. Derived from the CC0 artwork.
    public static func rankMaskURL(rank: Rank, suit: Suit, in directory: URL) -> URL {
        directory
            .appendingPathComponent("rank_masks", isDirectory: true)
            .appendingPathComponent("\(rankToken(rank))_of_\(suitToken(suit)).png")
    }

    public static func backURL(in directory: URL) -> URL {
        directory.appendingPathComponent("back.png")
    }

    public static func isCourt(_ rank: Rank) -> Bool {
        rank == .jack || rank == .queen || rank == .king
    }

    private static func defaultRoots(fileManager: FileManager) -> [URL] {
        var starts = [URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)]
        if let executable = Bundle.main.executableURL {
            starts.append(executable.deletingLastPathComponent())
        }
        return starts
    }

    private static func sourceTreeDirectory(fileManager: FileManager) -> URL? {
        // Development-only fallback. Release builds leave #filePath out so the build
        // machine path never ends up in the binary.
        #if DEBUG
        var current = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            if let found = directory(near: current, fileManager: fileManager) {
                return found
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
        return nil
        #else
        return nil
        #endif
    }

    private static func directory(near root: URL, fileManager: FileManager) -> URL? {
        let candidates = [
            root.appendingPathComponent("Resources").appendingPathComponent(directoryName, isDirectory: true),
            root.appendingPathComponent("macos-native").appendingPathComponent("Resources").appendingPathComponent(directoryName, isDirectory: true),
            root.appendingPathComponent(directoryName, isDirectory: true)
        ]
        for candidate in candidates {
            if let found = accept(candidate, fileManager: fileManager) {
                return found
            }
        }
        return nil
    }

    private static func accept(_ url: URL, fileManager: FileManager) -> URL? {
        let sampleFace = faceURL(rank: .ace, suit: .spades, variation: .classic, in: url)
        let sampleCourt = faceURL(rank: .queen, suit: .hearts, variation: .etched, in: url)
        let sampleBack = backURL(in: url)
        guard fileManager.fileExists(atPath: sampleFace.path),
              fileManager.fileExists(atPath: sampleCourt.path),
              fileManager.fileExists(atPath: sampleBack.path) else {
            return nil
        }
        return url
    }

    private static func rankToken(_ rank: Rank) -> String {
        switch rank {
        case .ace: "ace"
        case .jack: "jack"
        case .queen: "queen"
        case .king: "king"
        default: String(rank.rawValue)
        }
    }

    private static func suitToken(_ suit: Suit) -> String {
        switch suit {
        case .clubs: "clubs"
        case .diamonds: "diamonds"
        case .hearts: "hearts"
        case .spades: "spades"
        }
    }
}

