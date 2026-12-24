import Foundation

/// Deal numbers this app has proved winnable for one game.
/// Only a `winnable` verdict is stored. Undetermined and unwinnable deals stay out.
public struct SolvableDealList: Codable, Equatable, Sendable {
    public var version: Int
    public var gameID: String
    /// Sorted unique deal numbers the solver proved winnable.
    public var deals: [Int]
    /// Next deal number a resumed search should try. Deals below this were already checked.
    public var nextDeal: Int

    public static let currentVersion = 1

    public init(gameID: String, deals: [Int] = [], nextDeal: Int = 1) {
        self.version = Self.currentVersion
        self.gameID = gameID
        self.deals = Self.normalized(deals)
        self.nextDeal = max(0, nextDeal)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        gameID = try container.decode(String.self, forKey: .gameID)
        deals = Self.normalized(try container.decodeIfPresent([Int].self, forKey: .deals) ?? [])
        nextDeal = max(0, try container.decodeIfPresent(Int.self, forKey: .nextDeal) ?? 1)
    }

    public func contains(_ dealNumber: Int) -> Bool {
        deals.contains(dealNumber)
    }

    /// Records a deal only when the solver proved it winnable.
    @discardableResult
    public mutating func record(dealNumber: Int, verdict: SolverVerdict) -> Bool {
        guard verdict == .winnable, dealNumber >= 0 else { return false }
        if deals.contains(dealNumber) { return false }
        deals.append(dealNumber)
        deals.sort()
        return true
    }

    public mutating func advance(past dealNumber: Int) {
        let following = dealNumber == .max ? Int.max : dealNumber + 1
        nextDeal = max(nextDeal, following)
    }

    public static func merged(_ lists: [SolvableDealList], gameID: String) -> SolvableDealList {
        var deals: [Int] = []
        var nextDeal = 1
        for list in lists where list.gameID == gameID {
            deals.append(contentsOf: list.deals)
            nextDeal = max(nextDeal, list.nextDeal)
        }
        return SolvableDealList(gameID: gameID, deals: deals, nextDeal: nextDeal)
    }

    public static func normalized(_ deals: [Int]) -> [Int] {
        Array(Set(deals.filter { $0 >= 0 })).sorted()
    }
}

/// Favorites this round offers known-solvable deals for.
public enum SolvableDealGames {
    public static let ids = [
        "klondike",
        "freecell",
        "spider-1",
        "spider-2",
        "spider-4",
        "yukon",
        "russian-solitaire",
        "tripeaks",
        "pyramid",
        "golf"
    ]

    public static func includes(_ gameID: String) -> Bool {
        ids.contains(gameID)
    }
}

/// Reads and writes the bundled lists and the lists grown on this Mac.
public enum SolvableDealStore {
    public static let directoryName = "SolvableDeals"
    public static let localFolderName = "solvable-deals"

    public static func fileName(for gameID: String) -> String {
        "\(gameID).json"
    }

    public static func bundledDirectory(
        bundleResources: URL? = Bundle.main.resourceURL,
        searchStarts: [URL]? = nil,
        includeSourceTree: Bool = true,
        fileManager: FileManager = .default
    ) -> URL? {
        if let bundleResources {
            let bundled = bundleResources.appendingPathComponent(directoryName, isDirectory: true)
            if fileManager.fileExists(atPath: bundled.path) {
                return bundled
            }
        }
        // Release builds use the bundled lists only; the upward and source-tree searches are for development.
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

    public static func localDirectory(in storeDirectory: URL) -> URL {
        storeDirectory.appendingPathComponent(localFolderName, isDirectory: true)
    }

    public static func load(from directory: URL, gameID: String) -> SolvableDealList {
        let url = directory.appendingPathComponent(fileName(for: gameID))
        guard let data = try? Data(contentsOf: url),
              let list = try? decoder.decode(SolvableDealList.self, from: data),
              list.gameID == gameID else {
            return SolvableDealList(gameID: gameID)
        }
        return list
    }

    public static func save(_ list: SolvableDealList, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try encoder.encode(list)
        try data.write(to: directory.appendingPathComponent(fileName(for: list.gameID)), options: .atomic)
    }

    public static func loadBundled(
        gameID: String,
        bundleResources: URL? = Bundle.main.resourceURL,
        searchStarts: [URL]? = nil,
        includeSourceTree: Bool = true
    ) -> SolvableDealList {
        guard let directory = bundledDirectory(
            bundleResources: bundleResources,
            searchStarts: searchStarts,
            includeSourceTree: includeSourceTree
        ) else {
            return SolvableDealList(gameID: gameID)
        }
        return load(from: directory, gameID: gameID)
    }

    public static func loadLocal(gameID: String, storeDirectory: URL) -> SolvableDealList {
        load(from: localDirectory(in: storeDirectory), gameID: gameID)
    }

    public static func saveLocal(_ list: SolvableDealList, storeDirectory: URL) throws {
        try save(list, to: localDirectory(in: storeDirectory))
    }

    /// Bundled deals plus deals found on this Mac. Nothing is uploaded.
    public static func merged(
        gameID: String,
        storeDirectory: URL,
        bundleResources: URL? = Bundle.main.resourceURL,
        searchStarts: [URL]? = nil,
        includeSourceTree: Bool = true
    ) -> SolvableDealList {
        let bundled = loadBundled(
            gameID: gameID,
            bundleResources: bundleResources,
            searchStarts: searchStarts,
            includeSourceTree: includeSourceTree
        )
        let local = loadLocal(gameID: gameID, storeDirectory: storeDirectory)
        return SolvableDealList.merged([bundled, local], gameID: gameID)
    }

    public static func isKnownSolvable(
        gameID: String,
        dealNumber: Int,
        storeDirectory: URL,
        bundleResources: URL? = Bundle.main.resourceURL,
        searchStarts: [URL]? = nil,
        includeSourceTree: Bool = true
    ) -> Bool {
        merged(
            gameID: gameID,
            storeDirectory: storeDirectory,
            bundleResources: bundleResources,
            searchStarts: searchStarts,
            includeSourceTree: includeSourceTree
        ).contains(dealNumber)
    }

    /// Next stored deal after `current`, wrapping to the first. Nil when the list is empty.
    public static func nextDeal(after current: Int, in deals: [Int]) -> Int? {
        let ordered = SolvableDealList.normalized(deals)
        guard !ordered.isEmpty else { return nil }
        return ordered.first(where: { $0 > current }) ?? ordered[0]
    }

    private static func inferredStarts(fileManager: FileManager) -> [URL] {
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
        for candidate in candidates where fileManager.fileExists(atPath: candidate.path) {
            return candidate
        }
        return nil
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        JSONDecoder()
    }
}
