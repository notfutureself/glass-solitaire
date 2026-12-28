import Foundation

/// Deck and table appearance identifiers.
public enum AppearanceID {
    public static let builtinCardset = "builtin"
    /// Public-domain faces in `Resources/ClassicDeck`. Saved on the player profile.
    public static let classicCardset = "classic"
    /// Frisco Liquid Glass cardset variations (`Resources/FriscoDeck`).
    public static let friscoClassic = "frisco.classic"
    public static let friscoMonochrome = "frisco.monochrome"
    public static let friscoEtched = "frisco.etched"
    /// Procedural Gothic stained-glass deck ("Cathédrale").
    public static let cathedrale = "cathedrale"
    /// Legacy cardset ids from earlier builds, retained only for one-way profile migration.
    public static let legacySanFranciscoClassic = "sanFrancisco.classic"
    public static let legacySanFranciscoMonochrome = "sanFrancisco.monochrome"
    public static let legacySanFranciscoEtched = "sanFrancisco.etched"
    public static let legacySanFranciscoLayered = "sanFrancisco.layered"
    public static let friscoCardsets: [String] = [
        friscoClassic,
        friscoMonochrome,
        friscoEtched
    ]
    /// Default cardset for fresh installs and profiles without a saved choice.
    public static let defaultCardset = friscoClassic

    public static func isFriscoCardset(_ id: String) -> Bool {
        friscoCardsets.contains(id)
    }

    public static func isCathedraleCardset(_ id: String) -> Bool {
        id == cathedrale
    }

    /// True for any deck rendered through the Liquid Glass / Metal stained-glass pipeline
    /// (supports Internal Light and Metal Ray Tracing).
    public static func isLiquidGlassCardset(_ id: String) -> Bool {
        isFriscoCardset(id) || isCathedraleCardset(id)
    }

    /// Maps legacy cardset ids from earlier builds to their current Glass Solitaire equivalents.
    public static func migrateLegacyCardsetID(_ id: String) -> String {
        switch id {
        case builtinCardset, legacySanFranciscoClassic, legacySanFranciscoLayered:
            return friscoClassic
        case legacySanFranciscoMonochrome:
            return friscoMonochrome
        case legacySanFranciscoEtched:
            return friscoEtched
        default:
            return id
        }
    }
    /// Default table for fresh installs, reset, and "Erase Local Data…": the Itanhaém collection.
    public static let defaultTable = "felt.itanhaem"
    /// Table written as the default by earlier builds. A profile that still holds it may carry
    /// a felt chosen in the old UserDefaults keys, so the one-time legacy migration checks it.
    public static let previousDefaultTable = "felt.lawn"

    public static func felt(_ rawValue: String) -> String { "felt.\(rawValue)" }

    public static func tile(_ relativePath: String) -> String { "tile.\(relativePath)" }

    public static func feltRawValue(in tableID: String) -> String? {
        guard tableID.hasPrefix("felt.") else { return nil }
        let raw = String(tableID.dropFirst("felt.".count))
        return raw.isEmpty ? nil : raw
    }

    public static func tileRelativePath(in tableID: String) -> String? {
        guard tableID.hasPrefix("tile.") else { return nil }
        let raw = String(tableID.dropFirst("tile.".count))
        return raw.isEmpty ? nil : raw
    }
}

/// How a discovered table image should fill the window.
public enum TileScale: String, Codable, Sendable, Equatable {
    /// Repeat the image across the table.
    case tile
    /// Scale the image until it covers the window.
    case stretch
    /// Fit the image inside the window and leave the felt color around it.
    case aspect
}

/// One upstream French-deck cardset (`config.txt` plus `01c.png`-style faces).
public struct CardsetInfo: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var directory: String
    public var fileExtension: String
    public var cardWidth: Int
    public var cardHeight: Int
    public var backs: [String]
    public var defaultBack: String

    public init(
        id: String,
        name: String,
        directory: String,
        fileExtension: String,
        cardWidth: Int,
        cardHeight: Int,
        backs: [String],
        defaultBack: String
    ) {
        self.id = id
        self.name = name
        self.directory = directory
        self.fileExtension = fileExtension
        self.cardWidth = cardWidth
        self.cardHeight = cardHeight
        self.backs = backs
        self.defaultBack = defaultBack
    }

    public func faceURL(rank: Rank, suit: Suit) -> URL {
        URL(fileURLWithPath: directory).appendingPathComponent(CardsetNames.faceFile(rank: rank, suit: suit, ext: fileExtension))
    }

    public var backURL: URL {
        URL(fileURLWithPath: directory).appendingPathComponent(defaultBack)
    }

    /// A card back name from config.txt is usable only when it is a plain file name inside the
    /// cardset folder: no path separators, no "..", no leading dot, and no symlink that leaves the folder.
    public static func isSafeBackName(_ name: String, in directory: URL, fileManager: FileManager = .default) -> Bool {
        guard !name.isEmpty, name != ".", name != "..", !name.hasPrefix(".") else { return false }
        guard !name.contains("/"), !name.contains("\\"), !name.contains(":") else { return false }
        let folder = directory.standardizedFileURL.resolvingSymlinksInPath().path
        let file = directory.appendingPathComponent(name).standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = folder.hasSuffix("/") ? folder : folder + "/"
        return file.hasPrefix(prefix)
    }
}

/// One table background from `data/tiles`.
public struct TableTileInfo: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var path: String
    public var scale: TileScale

    public init(id: String, name: String, path: String, scale: TileScale) {
        self.id = id
        self.name = name
        self.path = path
        self.scale = scale
    }

    public var url: URL { URL(fileURLWithPath: path) }
}

/// Optional external samples from `data/sound`.
public struct SoundBank: Equatable, Sendable {
    public var files: [String: String]

    public init(files: [String: String]) {
        self.files = files
    }

    public func url(named name: String) -> URL? {
        files[name].map { URL(fileURLWithPath: $0) }
    }
}

/// Cardsets, tiles, and sounds found under one or more `data` directories.
public struct AssetLibrary: Equatable, Sendable {
    public var cardsets: [CardsetInfo]
    public var tiles: [TableTileInfo]
    public var sounds: SoundBank

    public init(cardsets: [CardsetInfo] = [], tiles: [TableTileInfo] = [], sounds: SoundBank = SoundBank(files: [:])) {
        self.cardsets = cardsets
        self.tiles = tiles
        self.sounds = sounds
    }

    public func cardset(id: String) -> CardsetInfo? {
        guard id != AppearanceID.builtinCardset, id != AppearanceID.classicCardset else { return nil }
        return cardsets.first { $0.id == id }
    }

    public func tile(tableID: String) -> TableTileInfo? {
        guard let relative = AppearanceID.tileRelativePath(in: tableID) else { return nil }
        return tiles.first { $0.id == relative }
    }

    /// Directories that may contain `data/`, starting at `start` and walking toward the root.
    /// A bundle resource directory is included when the app is packaged.
    public static func searchRoots(start: URL, bundleResources: URL? = nil) -> [URL] {
        var roots: [URL] = []
        if let bundleResources {
            roots.append(bundleResources)
        }
        var current = start.standardizedFileURL
        for _ in 0..<8 {
            roots.append(current)
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
        return roots
    }

    public static func discover(roots: [URL], fileManager: FileManager = .default) -> AssetLibrary {
        var cardsets: [CardsetInfo] = []
        var seenCardsets: Set<String> = []
        var tiles: [TableTileInfo] = []
        var seenTiles: Set<String> = []
        var sounds: [String: String] = [:]
        for root in roots {
            for data in dataDirectories(under: root, fileManager: fileManager) {
                for cardset in loadCardsets(data: data, fileManager: fileManager) where seenCardsets.insert(cardset.id).inserted {
                    cardsets.append(cardset)
                }
                for tile in loadTiles(data: data, fileManager: fileManager) where seenTiles.insert(tile.id).inserted {
                    tiles.append(tile)
                }
                for (name, path) in loadSounds(data: data, fileManager: fileManager) where sounds[name] == nil {
                    sounds[name] = path
                }
            }
            for cardset in loadCardsets(directory: root.appendingPathComponent("cardsets", isDirectory: true), fileManager: fileManager)
            where seenCardsets.insert(cardset.id).inserted {
                cardsets.append(cardset)
            }
        }
        cardsets.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        tiles.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return AssetLibrary(cardsets: cardsets, tiles: tiles, sounds: SoundBank(files: sounds))
    }

    /// True for development builds (swift run / swift test). Release builds read only bundled resources.
    public static var allowsDevelopmentSearch: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// The running app looks only inside its own bundle resources, never in parent folders.
    public static func discoverInstalled(fileManager: FileManager = .default) -> AssetLibrary {
        var roots: [URL] = []
        if let bundleResources = Bundle.main.resourceURL {
            roots.append(bundleResources)
        }
        return discover(roots: roots, fileManager: fileManager)
    }

    private static func dataDirectories(under root: URL, fileManager: FileManager) -> [URL] {
        let nested = root.appendingPathComponent("data", isDirectory: true)
        var found: [URL] = []
        if fileManager.fileExists(atPath: nested.path) {
            found.append(nested)
        }
        let marker = root.appendingPathComponent("tiles", isDirectory: true)
        if fileManager.fileExists(atPath: marker.path) {
            found.append(root)
        }
        return found
    }

    private static func loadCardsets(data: URL, fileManager: FileManager) -> [CardsetInfo] {
        loadCardsets(directory: data.appendingPathComponent("cardsets", isDirectory: true), fileManager: fileManager)
    }

    private static func loadCardsets(directory: URL, fileManager: FileManager) -> [CardsetInfo] {
        guard let names = try? fileManager.contentsOfDirectory(atPath: directory.path) else { return [] }
        var found: [CardsetInfo] = []
        for name in names where !name.hasPrefix(".") {
            let folder = directory.appendingPathComponent(name, isDirectory: true)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            let configURL = folder.appendingPathComponent("config.txt")
            guard let text = try? String(contentsOf: configURL, encoding: .utf8),
                  let parsed = CardsetParser.parse(text, directory: folder, folderName: name, fileManager: fileManager) else {
                continue
            }
            found.append(parsed)
        }
        return found
    }

    private static func loadTiles(data: URL, fileManager: FileManager) -> [TableTileInfo] {
        let root = data.appendingPathComponent("tiles", isDirectory: true)
        guard fileManager.fileExists(atPath: root.path) else { return [] }
        guard let enumerator = fileManager.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        var found: [TableTileInfo] = []
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            guard ["png", "gif", "jpg", "jpeg"].contains(ext) else { continue }
            let relative = relativePath(of: url, under: root)
            guard !relative.isEmpty, !relative.hasPrefix("/") else { continue }
            let scale = tileScale(relative)
            let stem = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
            found.append(TableTileInfo(id: relative, name: stem, path: url.path, scale: scale))
        }
        return found
    }

    /// Enumerator URLs and the directory URL can disagree about `/var` versus `/private/var`.
    private static func relativePath(of file: URL, under root: URL) -> String {
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        let filePath = file.standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard filePath.hasPrefix(prefix) else { return "" }
        return String(filePath.dropFirst(prefix.count))
    }

    private static func tileScale(_ relative: String) -> TileScale {
        let lower = relative.lowercased()
        if lower.hasPrefix("stretch/") || lower.contains("/stretch/") { return .stretch }
        if lower.hasPrefix("save-aspect") || lower.contains("/save-aspect") { return .aspect }
        return .tile
    }

    private static func loadSounds(data: URL, fileManager: FileManager) -> [String: String] {
        let folder = data.appendingPathComponent("sound", isDirectory: true)
        guard let names = try? fileManager.contentsOfDirectory(atPath: folder.path) else { return [:] }
        var files: [String: String] = [:]
        for name in names where name.lowercased().hasSuffix(".wav") {
            let stem = URL(fileURLWithPath: name).deletingPathExtension().lastPathComponent
            files[stem] = folder.appendingPathComponent(name).path
        }
        return files
    }
}

enum CardsetNames {
    static func suitLetter(_ suit: Suit) -> String {
        switch suit {
        case .clubs: "c"
        case .spades: "s"
        case .hearts: "h"
        case .diamonds: "d"
        }
    }

    static func faceFile(rank: Rank, suit: Suit, ext: String) -> String {
        String(format: "%02d%@%@", rank.rawValue, suitLetter(suit), ext)
    }
}

/// Parses an external cardset `config.txt`. Only French decks (52 faces, optional jokers) are loaded.
enum CardsetParser {
    static func parse(_ text: String, directory: URL, folderName: String, fileManager: FileManager) -> CardsetInfo? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.count >= 6, lines[0].hasPrefix("PySol") else { return nil }
        let header = lines[0].split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        var version = 1
        if header.count >= 2, let parsed = Int(header[1]) {
            version = parsed
        }
        var ext = ""
        var type = 1
        if version >= 3 {
            guard header.count >= 5, let parsedType = Int(header[3]) else { return nil }
            ext = header[2]
            type = parsedType
        }
        guard type == 1 else { return nil }
        guard ext.isEmpty || ext.hasPrefix(".") else { return nil }
        if ext.isEmpty {
            ext = inferredExtension(directory: directory, fileManager: fileManager) ?? ""
        }
        guard [".png", ".gif", ".jpg", ".jpeg", ".bmp"].contains(ext.lowercased()) else { return nil }
        let size = lines[2].split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        guard size.count >= 2 else { return nil }
        let name = displayName(lines[1], fallback: folderName)
        var backs = lines[5].split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let preferred = lines[4]
        if !preferred.isEmpty, !backs.contains(preferred) {
            backs.insert(preferred, at: 0)
        }
        // config.txt comes from disk, so drop any back name that would leave the cardset folder.
        backs = backs.filter { CardsetInfo.isSafeBackName($0, in: directory, fileManager: fileManager) }
        let back = backs.first ?? ""
        guard !back.isEmpty else { return nil }
        let sample = directory.appendingPathComponent(CardsetNames.faceFile(rank: .ace, suit: .clubs, ext: ext))
        guard fileManager.fileExists(atPath: sample.path) else { return nil }
        return CardsetInfo(
            id: folderName,
            name: name,
            directory: directory.path,
            fileExtension: ext,
            cardWidth: size[0],
            cardHeight: size[1],
            backs: backs,
            defaultBack: back
        )
    }

    private static func displayName(_ line: String, fallback: String) -> String {
        let parts = line.split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        let raw: String
        if parts.count >= 2, !parts[1].isEmpty {
            raw = parts[1]
        } else if let first = parts.first, !first.isEmpty {
            raw = first
        } else {
            raw = fallback
        }
        if raw.count > 50 {
            return String(raw.prefix(50))
        }
        return raw
    }

    private static func inferredExtension(directory: URL, fileManager: FileManager) -> String? {
        for ext in [".png", ".gif", ".jpg", ".jpeg"] {
            let sample = directory.appendingPathComponent("01c\(ext)")
            if fileManager.fileExists(atPath: sample.path) { return ext }
        }
        return nil
    }
}
