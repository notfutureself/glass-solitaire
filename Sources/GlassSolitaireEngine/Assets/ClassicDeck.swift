import Foundation

/// Public-domain classic faces (`ace_of_clubs.png` through `king_of_spades.png`).
/// The app bundle is checked first. Development runs then look beside the sources.
public enum ClassicDeck {
    public static let directoryName = "ClassicDeck"

    public static func fileName(rank: Rank, suit: Suit) -> String {
        "\(rankToken(rank))_of_\(suitToken(suit)).png"
    }

    /// All 52 faces, clubs through spades, ace through king within each suit.
    public static var allFileNames: [String] {
        Suit.allCases.flatMap { suit in
            Rank.allCases.map { rank in fileName(rank: rank, suit: suit) }
        }
    }

    public static func faceURL(rank: Rank, suit: Suit, in directory: URL) -> URL {
        directory.appendingPathComponent(fileName(rank: rank, suit: suit))
    }

    /// `bundleResources` is `Bundle.main.resourceURL` for the packaged app.
    /// A nil `searchStarts` walks the working directory and the executable.
    /// The source-tree walk finds `macos-native/Resources/ClassicDeck` for `swift run`.
    public static func locate(
        bundleResources: URL? = Bundle.main.resourceURL,
        searchStarts: [URL]? = nil,
        includeSourceTree: Bool = true,
        fileManager: FileManager = .default
    ) -> URL? {
        if let bundleResources,
           let bundled = accept(bundleResources.appendingPathComponent(directoryName, isDirectory: true), fileManager: fileManager) {
            return bundled
        }
        // Release builds use the bundled deck only; the upward and source-tree searches are for development.
        guard AssetLibrary.allowsDevelopmentSearch else { return nil }
        let starts = searchStarts ?? inferredStarts(fileManager: fileManager)
        for start in starts {
            for root in AssetLibrary.searchRoots(start: start) {
                if let found = directory(near: root, fileManager: fileManager) {
                    return found
                }
            }
        }
        if includeSourceTree {
            return sourceTreeDirectory(fileManager: fileManager)
        }
        return nil
    }

    private static func inferredStarts(fileManager: FileManager) -> [URL] {
        var starts = [URL(fileURLWithPath: fileManager.currentDirectoryPath, isDirectory: true)]
        if let executable = Bundle.main.executableURL {
            starts.append(executable.deletingLastPathComponent())
        }
        return starts
    }

    /// Walks parents of this file until `Resources/ClassicDeck` appears.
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
        let sample = faceURL(rank: .ace, suit: .clubs, in: url)
        guard fileManager.fileExists(atPath: sample.path) else { return nil }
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
