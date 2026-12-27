import Foundation

public enum GameStoreError: Error, Equatable {
    case unsupportedVersion(Int)
    case invalidDocument
}

/// JSON files for the current deal and the player profile.
/// The directory is injected so tests never write to Application Support.
public struct GameStore: Sendable {
    public static let profileFileName = "profile.json"
    public static let sessionFileName = "current-game.json"
    public static let invalidSessionFileName = "current-game.invalid.json"
    /// Where an unreadable profile is moved so the next autosave cannot overwrite it.
    public static let invalidProfileFileName = "profile.invalid.json"
    /// The deal that was left so the player can return to it.
    public static let previousSessionFileName = "previous-game.json"
    public static let folderName = "Glass Solitaire"

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Application Support / Glass Solitaire, resolved when the app runs.
    /// If the system URL list is empty, the user's own Library/Application Support is used.
    /// The temporary folder is avoided: the system may clear it and another process of the
    /// same user could plant a symlink there before the app writes.
    public static func applicationSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return base.appendingPathComponent(folderName, isDirectory: true)
    }

    public func loadProfile() throws -> PlayerProfile {
        let url = directory.appendingPathComponent(Self.profileFileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return PlayerProfile()
        }
        let data = try Self.readBounded(url)
        do {
            return try Self.decoder.decode(PlayerProfile.self, from: data)
        } catch {
            throw GameStoreError.invalidDocument
        }
    }

    /// Writes the profile with its sync metadata brought up to date (schema version, installation
    /// identifier, change dates) by comparing it with the profile already on disk.
    /// Returns the profile as written.
    @discardableResult
    public func saveProfile(_ profile: PlayerProfile) throws -> PlayerProfile {
        var prepared = profile
        let url = directory.appendingPathComponent(Self.profileFileName)
        var previous: PlayerProfile?
        if FileManager.default.fileExists(atPath: url.path), let data = try? Self.readBounded(url) {
            previous = try? Self.decoder.decode(PlayerProfile.self, from: data)
        }
        prepared.prepareForSave(previous: previous)
        try write(prepared, to: url)
        return prepared
    }

    public func loadSession() throws -> SavedSession? {
        try readSession(Self.sessionFileName)
    }

    public func saveSession(_ session: SavedSession) throws {
        try write(Self.stamped(session), to: directory.appendingPathComponent(Self.sessionFileName))
    }

    public func clearSession() throws {
        try remove(Self.sessionFileName)
    }

    /// Moves an unreadable profile aside so the next autosave cannot overwrite the player's
    /// statistics and favorites with the defaults.
    public func quarantineProfile() {
        let source = directory.appendingPathComponent(Self.profileFileName)
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        let dest = directory.appendingPathComponent(Self.invalidProfileFileName)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.moveItem(at: source, to: dest)
    }

    /// Moves a rejected or corrupted session file aside so it cannot loop on the next launch.
    public func quarantineSession() {
        let source = directory.appendingPathComponent(Self.sessionFileName)
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        let dest = directory.appendingPathComponent(Self.invalidSessionFileName)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.moveItem(at: source, to: dest)
    }

    public func loadPreviousSession() throws -> SavedSession? {
        try readSession(Self.previousSessionFileName)
    }

    public func savePreviousSession(_ session: SavedSession) throws {
        try write(Self.stamped(session), to: directory.appendingPathComponent(Self.previousSessionFileName))
    }

    public func clearPreviousSession() throws {
        try remove(Self.previousSessionFileName)
    }

    private func readSession(_ fileName: String) throws -> SavedSession? {
        let url = directory.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data = try Self.readBounded(url)
        let session: SavedSession
        do {
            session = try Self.decoder.decode(SavedSession.self, from: data)
        } catch {
            throw GameStoreError.invalidDocument
        }
        guard session.version == SavedSession.currentVersion else {
            throw GameStoreError.unsupportedVersion(session.version)
        }
        guard SavedSession.isValidDuration(session.elapsedSeconds) else {
            throw GameStoreError.invalidDocument
        }
        return session
    }

    /// Largest saved profile or session the app reads. Real files are a few hundred kilobytes
    /// even with a long undo history; anything bigger is treated as unreadable and quarantined.
    public static let maxSavedFileBytes = 64 * 1024 * 1024

    /// Reads a saved file only when it is a regular file (not a folder, device, or symlink)
    /// no larger than the limit, so a planted or damaged file cannot exhaust memory
    /// or make the app read somewhere else.
    static func readBounded(_ url: URL, limit: Int = GameStore.maxSavedFileBytes) throws -> Data {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard (attributes[.type] as? FileAttributeType) == .typeRegular else {
            throw GameStoreError.invalidDocument
        }
        if let size = (attributes[.size] as? NSNumber)?.int64Value, size > Int64(limit) {
            throw GameStoreError.invalidDocument
        }
        let data = try Data(contentsOf: url)
        guard data.count <= limit else { throw GameStoreError.invalidDocument }
        return data
    }

    private static func stamped(_ session: SavedSession, at now: Date = Date()) -> SavedSession {
        var copy = session
        copy.modifiedAt = now
        return copy
    }

    /// File names of the player's own table background image.
    public static let customBackgroundFileNames = ["heic", "jpg", "jpeg"].map { "custom-table-background.\($0)" }
    /// Folder of solvable-deal lists found by the player's own searches.
    public static let localSolvableDealsFolderName = "solvable-deals"

    /// Removes every file this app saved in its folder: profile (with statistics, favorites,
    /// removal records, preferences, and installation identifier), quarantined copies, the current
    /// and previous saved deals, the player's table background image, and locally found solvable deals.
    /// Bundled resources are outside this folder and are not touched.
    public func eraseAllLocalData(fileManager: FileManager = .default) throws {
        let names = [
            Self.profileFileName, Self.invalidProfileFileName,
            Self.sessionFileName, Self.invalidSessionFileName,
            Self.previousSessionFileName, Self.localSolvableDealsFolderName
        ] + SolverDealDatabase.sidecarNames() + Self.customBackgroundFileNames
        for name in names {
            let url = directory.appendingPathComponent(name)
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
        }
    }

    private func remove(_ fileName: String) throws {
        let url = directory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(value)
        try data.write(to: url, options: .atomic)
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


extension GameStore {
    /// Legacy Application Support folders inside this app's accessible Application Support
    /// directory, checked for one-way migration (for example in non-sandboxed runs).
    /// Sandboxed builds under `io.glasssolitaire.mac` cannot silently read another app's
    /// sandbox container, so cross-container paths are intentionally not queried.
    public static func legacyDirectories(fileManager: FileManager = .default) -> [URL] {
        var dirs: [URL] = []
        if let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            dirs.append(base.appendingPathComponent("PySolNative", isDirectory: true))
            dirs.append(base.appendingPathComponent("PySol", isDirectory: true))
        }
        return dirs
    }

    /// Performs a one-way migration of saved profile, sessions (`current-game.json`,
    /// `previous-game.json`), and custom background image from an earlier build's folder
    /// when the Glass Solitaire folder has no profile yet.
    /// Returns `true` if a legacy profile was migrated.
    @discardableResult
    public static func migrateLegacyStoreIfNeeded(
        to target: URL,
        legacyDirectories: [URL],
        fileManager: FileManager = .default
    ) -> Bool {
        let targetProfileURL = target.appendingPathComponent(Self.profileFileName)
        guard !fileManager.fileExists(atPath: targetProfileURL.path) else { return false }

        for legacy in legacyDirectories {
            let legacyProfileURL = legacy.appendingPathComponent(Self.profileFileName)
            guard fileManager.fileExists(atPath: legacyProfileURL.path),
                  let data = try? Self.readBounded(legacyProfileURL),
                  let migratedProfile = try? JSONDecoder().decode(PlayerProfile.self, from: data) else {
                continue
            }
            let targetStore = GameStore(directory: target)
            do {
                try targetStore.saveProfile(migratedProfile)
                for fileName in [Self.sessionFileName, Self.previousSessionFileName] {
                    let src = legacy.appendingPathComponent(fileName)
                    let dst = target.appendingPathComponent(fileName)
                    if fileManager.fileExists(atPath: src.path),
                       !fileManager.fileExists(atPath: dst.path) {
                        try? fileManager.copyItem(at: src, to: dst)
                    }
                }
                if let bgName = migratedProfile.customTableBackground {
                    let legacyBG = legacy.appendingPathComponent(bgName)
                    let targetBG = target.appendingPathComponent(bgName)
                    if fileManager.fileExists(atPath: legacyBG.path),
                       !fileManager.fileExists(atPath: targetBG.path) {
                        try? fileManager.copyItem(at: legacyBG, to: targetBG)
                    }
                }
                return true
            } catch {
                continue
            }
        }
        return false
    }
}

/// Player profile storage, separate from the app and engine state.
/// The file store is the only implementation in v1.1.0; a later sync layer can wrap it
/// or observe its writes without changing how the app reads and saves.
public protocol ProfileStoring: Sendable {
    func loadProfile() throws -> PlayerProfile
    @discardableResult
    func saveProfile(_ profile: PlayerProfile) throws -> PlayerProfile
    func quarantineProfile()
}

/// Saved-deal storage for the current deal and the deal left behind.
public protocol SessionStoring: Sendable {
    func loadSession() throws -> SavedSession?
    func saveSession(_ session: SavedSession) throws
    func clearSession() throws
    func quarantineSession()
    func loadPreviousSession() throws -> SavedSession?
    func savePreviousSession(_ session: SavedSession) throws
    func clearPreviousSession() throws
}

/// All local game data in one place, including erasing it.
public protocol LocalGameStoring: ProfileStoring, SessionStoring {
    var directory: URL { get }
    func eraseAllLocalData(fileManager: FileManager) throws
}

extension GameStore: LocalGameStoring {}

/// Theme keys that older builds (v1.0.x and earlier names) kept in UserDefaults.
/// The profile is now the only place the table choice is saved; these keys are read once,
/// copied into the profile, and removed.
public enum LegacyThemeDefaults {
    public static let themeKey = "GlassSolitaire.felt"
    public static let legacyThemeKey = "PySolNative.felt"

    /// The felt saved by an older build, if either key is present.
    public static func storedFeltRawValue(in defaults: UserDefaults) -> String? {
        let raw = defaults.string(forKey: themeKey) ?? defaults.string(forKey: legacyThemeKey)
        guard let raw, !raw.isEmpty else { return nil }
        return raw
    }

    public static func hasStoredTheme(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: themeKey) != nil || defaults.object(forKey: legacyThemeKey) != nil
    }

    public static func removeStoredTheme(from defaults: UserDefaults) {
        defaults.removeObject(forKey: themeKey)
        defaults.removeObject(forKey: legacyThemeKey)
    }
}
