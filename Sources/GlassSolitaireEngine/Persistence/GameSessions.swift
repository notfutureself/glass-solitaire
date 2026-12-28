import Foundation

/// In-progress deals saved per game, so leaving a game and coming back later
/// (even after opening other games) resumes exactly where that game stopped.
public struct GameSessionsArchive: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    /// Keyed by game id. Won boards are never stored here.
    public var sessions: [String: SavedSession]

    public init(version: Int = GameSessionsArchive.currentVersion, sessions: [String: SavedSession] = [:]) {
        self.version = version
        self.sessions = sessions
    }
}

/// Storage for the per-game in-progress deals.
public protocol GameSessionsStoring: Sendable {
    /// Nil when no per-game archive exists yet (saves from before v2.1.1).
    func loadGameSessions() throws -> [String: SavedSession]?
    func saveGameSessions(_ sessions: [String: SavedSession]) throws
    func clearGameSessions() throws
}

extension GameStore: GameSessionsStoring {
    public static let gameSessionsFileName = "game-sessions.json"

    public func loadGameSessions() throws -> [String: SavedSession]? {
        let url = directory.appendingPathComponent(Self.gameSessionsFileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Self.readBounded(url)
        guard let archive = try? Self.decoder.decode(GameSessionsArchive.self, from: data),
              archive.version == GameSessionsArchive.currentVersion else {
            throw GameStoreError.invalidDocument
        }
        var valid: [String: SavedSession] = [:]
        for (id, session) in archive.sessions
        where session.gameID == id
            && session.version == SavedSession.currentVersion
            && SavedSession.isValidDuration(session.elapsedSeconds)
            && !session.state.won {
            valid[id] = session
        }
        return valid
    }

    public func saveGameSessions(_ sessions: [String: SavedSession]) throws {
        let kept = sessions.filter { !$0.value.state.won }
        try write(GameSessionsArchive(sessions: kept), to: directory.appendingPathComponent(Self.gameSessionsFileName))
    }

    public func clearGameSessions() throws {
        try remove(Self.gameSessionsFileName)
    }

    /// Builds the per-game archive from the single current deal and the parked previous deal
    /// saved by earlier builds. Won boards are left out.
    public func migratedGameSessions() -> [String: SavedSession] {
        var sessions: [String: SavedSession] = [:]
        for session in [(try? loadPreviousSession()) ?? nil, (try? loadSession()) ?? nil] {
            guard let session, !session.state.won else { continue }
            sessions[session.gameID] = session
        }
        return sessions
    }
}
