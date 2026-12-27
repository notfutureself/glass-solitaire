import Foundation
import SQLite3

/// One deal a solver proved winnable.
public struct SolverDealRecord: Equatable, Sendable {
    public var gameID: String
    public var dealNumber: Int
    /// The search that proved it: "exact" or "heuristic".
    public var solverMode: String
    public var moveCount: Int?
    public var verified: Bool
    /// ISO 8601, UTC.
    public var discoveredAt: String
    public var appVersion: String

    public init(
        gameID: String,
        dealNumber: Int,
        solverMode: String,
        moveCount: Int?,
        verified: Bool = true,
        discoveredAt: String,
        appVersion: String
    ) {
        self.gameID = gameID
        self.dealNumber = dealNumber
        self.solverMode = solverMode
        self.moveCount = moveCount
        self.verified = verified
        self.discoveredAt = discoveredAt
        self.appVersion = appVersion
    }
}

public struct ReconciliationSummary: Equatable, Sendable {
    public var added: Int
    public var updated: Int
    public var unchanged: Int
    public var total: Int

    public init(added: Int, updated: Int, unchanged: Int, total: Int) {
        self.added = added
        self.updated = updated
        self.unchanged = unchanged
        self.total = total
    }
}

public enum SolverDealStoreError: Error, Equatable, Sendable {
    /// The file is not a SQLite database, or SQLite cannot read it.
    case notADatabase
    /// A SQLite database, but not a Glass Solitaire solver-deal export.
    case notSolverDeals
    /// A solver-deal export written by a newer schema.
    case unsupportedSchema(String)
    case cannotWrite
}

/// Local SQLite database of deals a solver proved winnable, and the export and import around it.
/// Uses the system `libsqlite3`. The file holds no personal or device data.
public final class SolverDealDatabase: @unchecked Sendable {
    public static let fileName = "solver-deals.sqlite"
    public static let formatIdentifier = "glass-solitaire-solver-deals"
    public static let schemaVersion = "1"

    public let url: URL
    private let lock = NSLock()
    private var handle: OpaquePointer?

    public init(directory: URL) {
        self.url = directory.appendingPathComponent(Self.fileName)
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    /// Closes the open connection, so the file can be removed.
    public func close() {
        lock.lock()
        defer { lock.unlock() }
        if let handle { sqlite3_close(handle) }
        handle = nil
    }

    public static func sidecarNames() -> [String] {
        [fileName, fileName + "-wal", fileName + "-shm", fileName + "-journal"]
    }

    public static func timestamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }

    // MARK: Recording

    /// Records a proven deal. An existing record is kept unless the new one is better
    /// (verified beats unverified, then a shorter move count).
    @discardableResult
    public func record(_ record: SolverDealRecord) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let db = try openLocal()
        return try Self.merge(record, into: db) != .unchanged
    }

    public func count() -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: url.path) || handle != nil else { return 0 }
        guard let db = try? openLocal() else { return 0 }
        return Self.scalarInt(db, "SELECT COUNT(*) FROM solvable_deals") ?? 0
    }

    public func records() -> [SolverDealRecord] {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: url.path) || handle != nil else { return [] }
        guard let db = try? openLocal() else { return [] }
        return (try? Self.readRecords(db)) ?? []
    }

    public func lastImportSummary() -> ReconciliationSummary? {
        lock.lock()
        defer { lock.unlock() }
        guard FileManager.default.fileExists(atPath: url.path) || handle != nil else { return nil }
        guard let db = try? openLocal(),
              let text = Self.meta(db, "last_import"),
              let parts = Optional(text.split(separator: ",").compactMap { Int($0) }),
              parts.count == 4 else { return nil }
        return ReconciliationSummary(added: parts[0], updated: parts[1], unchanged: parts[2], total: parts[3])
    }

    // MARK: Export

    /// Writes a standalone copy with `VACUUM INTO`, so the copy needs no WAL file.
    ///
    /// The vacuum runs in this app's own temporary directory. Under the App Sandbox a save panel
    /// grants access only to the chosen file, not to sibling journal files SQLite would create
    /// beside it in Downloads. The finished bytes are then written straight into the destination.
    /// The destination is left untouched if anything fails before that write, and the write is
    /// not atomic, because an atomic write also creates a sibling temporary file.
    public func export(to destination: URL) throws {
        lock.lock()
        defer { lock.unlock() }
        let db = try openLocal()
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("glass-solitaire-export-\(UUID().uuidString).sqlite")
        defer { Self.removeDatabaseFiles(at: temp) }
        let escaped = temp.path.replacingOccurrences(of: "'", with: "''")
        guard sqlite3_exec(db, "VACUUM INTO '\(escaped)'", nil, nil, nil) == SQLITE_OK else {
            throw SolverDealStoreError.cannotWrite
        }
        // The copy is for sharing: drop this Mac's own last-import note from it.
        var copy: OpaquePointer?
        if sqlite3_open_v2(temp.path, &copy, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let copy {
            sqlite3_exec(copy, "DELETE FROM meta WHERE key = 'last_import'", nil, nil, nil)
            sqlite3_exec(copy, "PRAGMA journal_mode = DELETE", nil, nil, nil)
            sqlite3_close(copy)
        } else {
            if let copy { sqlite3_close(copy) }
            throw SolverDealStoreError.cannotWrite
        }
        let data: Data
        do {
            data = try Data(contentsOf: temp)
        } catch {
            throw SolverDealStoreError.cannotWrite
        }
        guard data.count >= 16, data.prefix(15).elementsEqual(Array("SQLite format 3".utf8)) else {
            throw SolverDealStoreError.cannotWrite
        }
        let scoped = destination.startAccessingSecurityScopedResource()
        defer { if scoped { destination.stopAccessingSecurityScopedResource() } }
        do {
            try data.write(to: destination, options: [])
        } catch {
            throw SolverDealStoreError.cannotWrite
        }
    }

    /// Largest solver-deal export the app imports. Real exports are a few hundred kilobytes.
    public static let maxImportBytes = 64 * 1024 * 1024

    /// Copies `source` into this app's temporary directory and reads that copy.
    /// SQLite then never looks for `-wal` or `-shm` siblings beside the file the player chose.
    public static func readExportCopyingIntoTemporaryDirectory(_ source: URL) throws -> [SolverDealRecord] {
        let fm = FileManager.default
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        // Refuse an oversized file before reading it into memory. A real export is well
        // under a megabyte; attributesOfItem does not follow symlinks, so measure the target.
        let measured = source.resolvingSymlinksInPath()
        guard let attributes = try? fm.attributesOfItem(atPath: measured.path),
              (attributes[.type] as? FileAttributeType) == .typeRegular,
              let size = (attributes[.size] as? NSNumber)?.int64Value,
              size <= Int64(maxImportBytes) else {
            throw SolverDealStoreError.notADatabase
        }
        let data: Data
        do {
            data = try Data(contentsOf: source)
        } catch {
            throw SolverDealStoreError.notADatabase
        }
        guard data.count <= maxImportBytes else {
            throw SolverDealStoreError.notADatabase
        }
        let temp = fm.temporaryDirectory.appendingPathComponent("glass-solitaire-import-\(UUID().uuidString).sqlite")
        defer { removeDatabaseFiles(at: temp) }
        do {
            try data.write(to: temp, options: [])
        } catch {
            throw SolverDealStoreError.cannotWrite
        }
        return try readExport(temp)
    }

    private static func removeDatabaseFiles(at url: URL) {
        let fm = FileManager.default
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? fm.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    // MARK: Import

    /// Reads `source` read-only, checks it is a solver-deal export, and merges it.
    @discardableResult
    public func importAndReconcile(from source: URL) throws -> ReconciliationSummary {
        let incoming = try Self.readExportCopyingIntoTemporaryDirectory(source)
        lock.lock()
        defer { lock.unlock() }
        let db = try openLocal()
        var added = 0
        var updated = 0
        var unchanged = 0
        guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else {
            throw SolverDealStoreError.cannotWrite
        }
        do {
            for record in incoming {
                switch try Self.merge(record, into: db) {
                case .added: added += 1
                case .updated: updated += 1
                case .unchanged: unchanged += 1
                }
            }
        } catch {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw error
        }
        guard sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK else {
            sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
            throw SolverDealStoreError.cannotWrite
        }
        let total = Self.scalarInt(db, "SELECT COUNT(*) FROM solvable_deals") ?? 0
        let summary = ReconciliationSummary(added: added, updated: updated, unchanged: unchanged, total: total)
        Self.setMeta(db, "last_import", "\(added),\(updated),\(unchanged),\(total)")
        return summary
    }

    /// Opens an export read-only and returns its records, or throws a descriptive error.
    public static func readExport(_ source: URL) throws -> [SolverDealRecord] {
        guard let data = try? Data(contentsOf: source, options: .mappedIfSafe), data.count >= 16,
              data.prefix(15).elementsEqual(Array("SQLite format 3".utf8)) else {
            throw SolverDealStoreError.notADatabase
        }
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY
        guard sqlite3_open_v2(source.path, &db, flags, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw SolverDealStoreError.notADatabase
        }
        defer { sqlite3_close(db) }
        guard integrityOK(db) else {
            throw SolverDealStoreError.notADatabase
        }
        let tables = Set(column(db, "SELECT name FROM sqlite_master WHERE type = 'table'"))
        guard tables.contains("meta"), tables.contains("solvable_deals") else {
            throw SolverDealStoreError.notSolverDeals
        }
        guard meta(db, "format") == formatIdentifier else {
            throw SolverDealStoreError.notSolverDeals
        }
        let version = meta(db, "schema_version") ?? ""
        guard version == schemaVersion else {
            throw SolverDealStoreError.unsupportedSchema(version)
        }
        do {
            return try readRecords(db)
        } catch {
            throw SolverDealStoreError.notSolverDeals
        }
    }

    // MARK: Internals

    private func openLocal() throws -> OpaquePointer {
        if let handle { return handle }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            throw SolverDealStoreError.cannotWrite
        }
        sqlite3_busy_timeout(db, 2_000)
        let schema = """
        PRAGMA journal_mode = WAL;
        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS solvable_deals(
            game_id TEXT NOT NULL,
            deal_number INTEGER NOT NULL,
            solver_mode TEXT NOT NULL,
            move_count INTEGER,
            verified INTEGER NOT NULL DEFAULT 1,
            discovered_at TEXT NOT NULL,
            app_version TEXT NOT NULL,
            PRIMARY KEY (game_id, deal_number)
        );
        INSERT OR IGNORE INTO meta(key, value) VALUES ('schema_version', '\(Self.schemaVersion)');
        INSERT OR IGNORE INTO meta(key, value) VALUES ('format', '\(Self.formatIdentifier)');
        """
        guard sqlite3_exec(db, schema, nil, nil, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw SolverDealStoreError.cannotWrite
        }
        handle = db
        return db
    }

    private enum MergeOutcome { case added, updated, unchanged }

    private static func merge(_ record: SolverDealRecord, into db: OpaquePointer) throws -> MergeOutcome {
        guard !record.gameID.isEmpty, record.dealNumber >= 0 else { return .unchanged }
        if let existing = lookup(db, gameID: record.gameID, dealNumber: record.dealNumber) {
            guard isBetter(record, than: existing) else { return .unchanged }
            try write(record, into: db, sql: """
            UPDATE solvable_deals SET solver_mode = ?, move_count = ?, verified = ?, discovered_at = ?, app_version = ?
            WHERE game_id = ? AND deal_number = ?
            """, update: true)
            return .updated
        }
        try write(record, into: db, sql: """
        INSERT INTO solvable_deals(solver_mode, move_count, verified, discovered_at, app_version, game_id, deal_number)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        """, update: false)
        return .added
    }

    /// Verified beats unverified. With the same verification, a known shorter move count wins.
    static func isBetter(_ candidate: SolverDealRecord, than existing: SolverDealRecord) -> Bool {
        if candidate.verified != existing.verified { return candidate.verified }
        guard let new = candidate.moveCount else { return false }
        guard let old = existing.moveCount else { return true }
        return new < old
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private static func write(_ record: SolverDealRecord, into db: OpaquePointer, sql: String, update _: Bool) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw SolverDealStoreError.cannotWrite
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, record.solverMode, -1, transient)
        if let moves = record.moveCount {
            sqlite3_bind_int64(statement, 2, Int64(moves))
        } else {
            sqlite3_bind_null(statement, 2)
        }
        sqlite3_bind_int(statement, 3, record.verified ? 1 : 0)
        sqlite3_bind_text(statement, 4, record.discoveredAt, -1, transient)
        sqlite3_bind_text(statement, 5, record.appVersion, -1, transient)
        sqlite3_bind_text(statement, 6, record.gameID, -1, transient)
        sqlite3_bind_int64(statement, 7, Int64(record.dealNumber))
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw SolverDealStoreError.cannotWrite
        }
    }

    private static func lookup(_ db: OpaquePointer, gameID: String, dealNumber: Int) -> SolverDealRecord? {
        var statement: OpaquePointer?
        let sql = "SELECT solver_mode, move_count, verified, discovered_at, app_version FROM solvable_deals WHERE game_id = ? AND deal_number = ?"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, gameID, -1, transient)
        sqlite3_bind_int64(statement, 2, Int64(dealNumber))
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return SolverDealRecord(
            gameID: gameID,
            dealNumber: dealNumber,
            solverMode: text(statement, 0) ?? "",
            moveCount: sqlite3_column_type(statement, 1) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(statement, 1)),
            verified: sqlite3_column_int(statement, 2) != 0,
            discoveredAt: text(statement, 3) ?? "",
            appVersion: text(statement, 4) ?? ""
        )
    }

    private static func readRecords(_ db: OpaquePointer) throws -> [SolverDealRecord] {
        var statement: OpaquePointer?
        let sql = "SELECT game_id, deal_number, solver_mode, move_count, verified, discovered_at, app_version FROM solvable_deals"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw SolverDealStoreError.notSolverDeals
        }
        defer { sqlite3_finalize(statement) }
        var records: [SolverDealRecord] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw SolverDealStoreError.notSolverDeals }
            guard let gameID = text(statement, 0), !gameID.isEmpty, gameID.count <= 80 else { continue }
            let deal = Int(sqlite3_column_int64(statement, 1))
            guard deal >= 0, deal <= 999_999_999 else { continue }
            records.append(SolverDealRecord(
                gameID: gameID,
                dealNumber: deal,
                solverMode: text(statement, 2) ?? "exact",
                moveCount: sqlite3_column_type(statement, 3) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(statement, 3)),
                verified: sqlite3_column_int(statement, 4) != 0,
                discoveredAt: text(statement, 5) ?? "",
                appVersion: text(statement, 6) ?? ""
            ))
        }
        return records
    }

    private static func integrityOK(_ db: OpaquePointer) -> Bool {
        column(db, "PRAGMA quick_check").first == "ok"
    }

    private static func meta(_ db: OpaquePointer, _ key: String) -> String? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT value FROM meta WHERE key = ?", -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, key, -1, transient)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return text(statement, 0)
    }

    private static func setMeta(_ db: OpaquePointer, _ key: String, _ value: String) {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO meta(key, value) VALUES (?, ?)", -1, &statement, nil) == SQLITE_OK, let statement else { return }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_text(statement, 1, key, -1, transient)
        sqlite3_bind_text(statement, 2, value, -1, transient)
        sqlite3_step(statement)
    }

    private static func scalarInt(_ db: OpaquePointer, _ sql: String) -> Int? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return Int(sqlite3_column_int64(statement, 0))
    }

    private static func column(_ db: OpaquePointer, _ sql: String) -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return [] }
        defer { sqlite3_finalize(statement) }
        var values: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = text(statement, 0) { values.append(value) }
        }
        return values
    }

    private static func text(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }
}
