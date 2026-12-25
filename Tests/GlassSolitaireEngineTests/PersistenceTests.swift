import Foundation
import Testing
@testable import GlassSolitaireEngine

@Test func statsTrackBestsStreaksAndWinRate() {
    var stats = GameStats()
    stats.recordWin(moves: 100, seconds: 200)
    #expect(stats.played == 1)
    #expect(stats.won == 1)
    #expect(stats.currentStreak == 1)
    #expect(stats.bestStreak == 1)
    #expect(stats.fewestMoves == 100)
    #expect(stats.bestTimeSeconds == 200)

    stats.recordWin(moves: 140, seconds: 260)
    #expect(stats.currentStreak == 2)
    #expect(stats.fewestMoves == 100)
    #expect(stats.bestTimeSeconds == 200)

    stats.recordWin(moves: 80, seconds: 90)
    #expect(stats.fewestMoves == 80)
    #expect(stats.bestTimeSeconds == 90)
    #expect(stats.bestStreak == 3)

    stats.recordLoss()
    #expect(stats.played == 4)
    #expect(stats.won == 3)
    #expect(stats.currentStreak == 0)
    #expect(stats.bestStreak == 3)
    #expect(stats.winRate == 0.75)
}

@Test func favoritesKeepOrderAndDealNumbersRoundTrip() {
    var profile = PlayerProfile()
    profile.toggleFavorite("golf")
    profile.toggleFavorite("klondike")
    profile.toggleFavorite("freecell")
    profile.toggleFavorite("klondike")
    #expect(profile.favorites == ["golf", "freecell"])
    #expect(profile.isFavorite("golf"))
    #expect(!profile.isFavorite("klondike"))

    profile.noteDeal(42, for: "freecell")
    #expect(profile.dealNumber(for: "freecell") == 42)
    #expect(profile.dealNumber(for: "spider-4") == 1)
    let game = GameCatalog.make(id: "freecell", dealNumber: profile.dealNumber(for: "freecell"))
    #expect(game?.state.dealNumber == 42)
    #expect(game?.state.seed == 42)
}

@Test func bookkeepingCountsAFinishedDealOnce() {
    var profile = PlayerProfile()
    var session = SavedSession(
        gameID: "klondike",
        state: GameState(piles: [], moveCount: 3, dealNumber: 9),
        history: UndoRedoStack(),
        nextMoveID: 4,
        elapsedSeconds: 40,
        resultRecorded: false
    )
    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: true)
    #expect(session.resultRecorded)
    #expect(profile.stats(for: "klondike").played == 1)
    #expect(profile.stats(for: "klondike").won == 1)
    #expect(profile.dealNumber(for: "klondike") == 9)

    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: true)
    #expect(profile.stats(for: "klondike").played == 1)

    var browsing = SavedSession(
        gameID: "golf",
        state: GameState(piles: [], moveCount: 0),
        history: UndoRedoStack(),
        nextMoveID: 1,
        elapsedSeconds: 5,
        resultRecorded: false
    )
    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &browsing, won: false)
    #expect(!browsing.resultRecorded)
    #expect(profile.stats["golf"] == nil)

    browsing.state.moveCount = 2
    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &browsing, won: false)
    #expect(browsing.resultRecorded)
    #expect(profile.stats(for: "golf").played == 1)
    #expect(profile.stats(for: "golf").won == 0)
    #expect(profile.stats(for: "golf").currentStreak == 0)
}

@Test func savedSessionRestoresUndoThroughJSON() throws {
    var game = GameCatalog.make(id: "klondike", dealNumber: 4)!
    let opening = game.state
    let dealt = game.apply(Move(action: .stockDeal, label: "Deal"))
    #expect(dealt)
    #expect(game.state.moveCount == 1)
    let played = game.state

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-native-tests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)

    var session = SavedSession(game: game, elapsedSeconds: 12.5, resultRecorded: false)
    try store.saveSession(session)
    let raw = try String(contentsOf: directory.appendingPathComponent(GameStore.sessionFileName), encoding: .utf8)
    #expect(raw.contains("\n"))
    #expect(raw.contains("\"gameID\""))

    let loaded = try store.loadSession()
    // Saving stamps modifiedAt, so compare the saved content with that stamp copied over.
    var expectedSession = session
    expectedSession.modifiedAt = loaded?.modifiedAt
    #expect(loaded?.modifiedAt != nil)
    #expect(loaded == expectedSession)

    var fresh = GameCatalog.make(id: "klondike", dealNumber: 1)!
    #expect(loaded?.apply(to: &fresh) == true)
    let undone = fresh.undo()
    #expect(undone)
    #expect(fresh.state.piles == opening.piles)
    #expect(fresh.state.moveCount == 0)
    #expect(fresh.state.seed == opening.seed)
    #expect(fresh.state.dealNumber == opening.dealNumber)
    let redone = fresh.redo()
    #expect(redone)
    #expect(fresh.state.piles == played.piles)
    #expect(fresh.state.moveCount == 1)

    var profile = PlayerProfile()
    profile.toggleFavorite("pyramid")
    profile.noteDeal(15, for: "pyramid")
    profile.noteResult(gameID: "pyramid", won: true, moves: 60, seconds: 300)
    let writtenProfile = try store.saveProfile(profile)
    let loadedProfile = try store.loadProfile()
    #expect(loadedProfile == writtenProfile)
    #expect(loadedProfile.hasSameContent(as: profile))
    #expect(loadedProfile.favorites == profile.favorites)
    #expect(loadedProfile.stats == writtenProfile.stats)

    try store.clearSession()
    #expect(try store.loadSession() == nil)

    session.version = 99
    try store.saveSession(session)
    var rejected = false
    do {
        _ = try store.loadSession()
    } catch let error as GameStoreError {
        rejected = error == .unsupportedVersion(99)
    }
    #expect(rejected)
    #expect(GameStore.applicationSupportDirectory().lastPathComponent == GameStore.folderName)

    session.version = SavedSession.currentVersion
    try store.savePreviousSession(session)
    let loadedPrevious = try store.loadPreviousSession()
    var expectedPrevious = session
    expectedPrevious.modifiedAt = loadedPrevious?.modifiedAt
    #expect(loadedPrevious?.modifiedAt != nil)
    #expect(loadedPrevious == expectedPrevious)
    try store.clearPreviousSession()
    #expect(try store.loadPreviousSession() == nil)

    session.version = 99
    try store.savePreviousSession(session)
    var previousRejected = false
    do {
        _ = try store.loadPreviousSession()
    } catch let error as GameStoreError {
        previousRejected = error == .unsupportedVersion(99)
    }
    #expect(previousRejected)
}


@Test func corruptedSessionPileCountsAndCheckpointsAreRejected() {
    var acesUp = GameCatalog.make(id: "aces-up", dealNumber: 1)!
    let emptyPiles = SavedSession(
        gameID: "aces-up",
        state: GameState(piles: [], moveCount: 0, dealNumber: 1),
        history: UndoRedoStack(),
        nextMoveID: 1,
        elapsedSeconds: 10,
        resultRecorded: false
    )
    #expect(emptyPiles.apply(to: &acesUp) == false)
    #expect(!acesUp.state.piles.isEmpty)
    _ = acesUp.canDealStock()

    var klondike = GameCatalog.make(id: "klondike", dealNumber: 4)!
    var badHistory = UndoRedoStack<Move>()
    let badCheckpoint = StateCheckpoint(piles: [], moveCount: 0, score: 0, round: 0, baseRank: nil, won: false, sequence: 0)
    badHistory.push(Move(id: 1, action: .stockDeal, label: "Deal", checkpointBefore: badCheckpoint, checkpointAfter: nil))
    let badUndoSession = SavedSession(
        gameID: "klondike",
        state: klondike.state,
        history: badHistory,
        nextMoveID: 2,
        elapsedSeconds: 5,
        resultRecorded: false
    )
    #expect(badUndoSession.apply(to: &klondike) == false)
}

@Test func invalidElapsedAndBestTimeSecondsAreRejectedOrSanitized() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-invalid-time-(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)

    var game = GameCatalog.make(id: "klondike", dealNumber: 7)!
    for badTime in [-1.0, Double.nan, Double.infinity, 1e300] {
        let session = SavedSession(game: game, elapsedSeconds: badTime, resultRecorded: false)
        #expect(session.apply(to: &game) == false)
    }

    let extreme = SavedSession(game: game, elapsedSeconds: 1e300, resultRecorded: false)
    try store.saveSession(extreme)
    var threwInvalid = false
    do {
        _ = try store.loadSession()
    } catch let error as GameStoreError {
        threwInvalid = (error == .invalidDocument)
    }
    #expect(threwInvalid)

    let rawStats = #"{"played":2,"won":1,"bestTimeSeconds":1e300,"fewestMoves":50,"currentStreak":1,"bestStreak":1}"#
    let decoded = try JSONDecoder().decode(GameStats.self, from: Data(rawStats.utf8))
    #expect(decoded.bestTimeSeconds == nil)
}

@Test func savedSessionWithRepeatedCardIDsIsRejected() {
    var klondike = GameCatalog.make(id: "klondike", dealNumber: 3)!
    let original = klondike.state
    let donor = original.piles.flatMap(\.cards)[0]

    // Same card id placed in a second pile.
    var duplicated = original
    let emptyOrOther = duplicated.piles.indices.first { $0 != duplicated.piles.firstIndex { $0.cards.contains(donor) } }!
    duplicated.piles[emptyOrOther].cards.append(donor)
    let badState = SavedSession(
        gameID: "klondike",
        state: duplicated,
        history: UndoRedoStack(),
        nextMoveID: 1,
        elapsedSeconds: 3,
        resultRecorded: false
    )
    #expect(badState.apply(to: &klondike) == false)
    #expect(klondike.state == original)

    // Repeated id hidden in an undo checkpoint.
    var badHistory = UndoRedoStack<Move>()
    let badCheckpoint = StateCheckpoint(
        piles: duplicated.piles,
        moveCount: 0,
        score: 0,
        round: 1,
        baseRank: nil,
        won: false,
        sequence: 0
    )
    badHistory.push(Move(id: 1, action: .stockDeal, label: "Deal", checkpointBefore: badCheckpoint, checkpointAfter: nil))
    let badUndo = SavedSession(
        gameID: "klondike",
        state: original,
        history: badHistory,
        nextMoveID: 2,
        elapsedSeconds: 3,
        resultRecorded: false
    )
    #expect(badUndo.apply(to: &klondike) == false)
    #expect(klondike.state == original)

    // The untouched deal still restores.
    let good = SavedSession(game: klondike, elapsedSeconds: 3)
    #expect(good.apply(to: &klondike) == true)
}

@Test func oversizedOrNonRegularSavedFilesAreTreatedAsUnreadable() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("glass-saved-file-guards-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)

    // A valid session saved normally still loads.
    let game = GameCatalog.make(id: "klondike", dealNumber: 2)!
    try store.saveSession(SavedSession(game: game, elapsedSeconds: 1))
    #expect(try store.loadSession() != nil)

    // A session file larger than the limit is refused before it is read.
    let sessionURL = directory.appendingPathComponent(GameStore.sessionFileName)
    let handle = try FileHandle(forWritingTo: sessionURL)
    try handle.truncate(atOffset: UInt64(GameStore.maxSavedFileBytes + 1))
    try handle.close()
    var sessionRejected = false
    do { _ = try store.loadSession() } catch let error as GameStoreError { sessionRejected = error == .invalidDocument }
    #expect(sessionRejected)

    // A profile that is a symlink is refused, even when it points at valid JSON.
    let realProfile = directory.appendingPathComponent("elsewhere.json")
    try JSONEncoder().encode(PlayerProfile()).write(to: realProfile)
    let profileURL = directory.appendingPathComponent(GameStore.profileFileName)
    try FileManager.default.createSymbolicLink(at: profileURL, withDestinationURL: realProfile)
    var profileRejected = false
    do { _ = try store.loadProfile() } catch let error as GameStoreError { profileRejected = error == .invalidDocument }
    #expect(profileRejected)

    // A profile that is a folder is refused too.
    try FileManager.default.removeItem(at: profileURL)
    try FileManager.default.createDirectory(at: profileURL, withIntermediateDirectories: true)
    var folderRejected = false
    do { _ = try store.loadProfile() } catch { folderRejected = true }
    #expect(folderRejected)
}

@Test func customBackgroundNameRejectsPathsAndHiddenNames() throws {
    func decoded(_ name: String) throws -> String? {
        let json = try JSONSerialization.data(withJSONObject: ["customTableBackground": name])
        return try JSONDecoder().decode(PlayerProfile.self, from: json).customTableBackground
    }
    #expect(try decoded("custom-table-background.heic") == "custom-table-background.heic")
    #expect(try decoded("../outside.jpg") == nil)
    #expect(try decoded(".hidden.jpg") == nil)
    #expect(try decoded("folder\\file.jpg") == nil)
    #expect(try decoded("a:b.jpg") == nil)
}
