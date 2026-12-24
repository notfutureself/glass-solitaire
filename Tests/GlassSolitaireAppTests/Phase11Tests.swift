import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

@MainActor
@Test func deckIsTheDefaultSoundSetAndCasinoPlaysTheKenneyClips() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-sound-set-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    #expect(model.profile.soundSet == .deck)
    #expect(PlayerProfile().soundSet == .deck)
    #expect(model.playbackURL(for: "move")?.path.contains("DeckSounds") == true)
    #expect(model.playbackURL(for: "drop")?.lastPathComponent.hasPrefix("drop-") == true)
    #expect(model.playbackURL(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")

    model.setSoundSet(.casino)
    #expect(model.profile.soundSet == .casino)
    #expect(model.playbackURL(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(model.playbackURL(for: "drop")?.lastPathComponent.hasPrefix("card-place") == true)
    #expect(model.playbackURL(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")

    model.setSoundEnabled(false)
    #expect(model.profile.soundEnabled == false)
    model.setSoundSet(.deck)
    #expect(model.profile.soundEnabled == false)
    #expect(model.playbackURL(for: "move")?.path.contains("DeckSounds") == true)
    #expect(model.playbackURL(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
}

@MainActor
@Test func theSoundSetChoiceIsRememberedBetweenLaunches() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-sound-set-remember-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let first = AppModel(storeDirectory: directory)
    #expect(first.profile.soundSet == .deck)
    first.setSoundSet(.casino)
    first.setSoundEnabled(false)
    #expect(try GameStore(directory: directory).loadProfile().soundSet == .casino)
    #expect(try GameStore(directory: directory).loadProfile().soundEnabled == false)

    let again = AppModel(storeDirectory: directory)
    #expect(again.profile.soundSet == .casino)
    #expect(again.profile.soundEnabled == false)
    #expect(again.playbackURL(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(again.playbackURL(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")

    again.setSoundSet(.deck)
    let deckAgain = AppModel(storeDirectory: directory)
    #expect(deckAgain.profile.soundSet == .deck)
    #expect(deckAgain.playbackURL(for: "move")?.path.contains("DeckSounds") == true)
    #expect(deckAgain.playbackURL(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
}

@MainActor
@Test func bothSoundPacksUseTheCC0WinClips() throws {
    let directory = try #require(CasinoSounds.locate())
    let board = SoundBoard()
    let start = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let library = AssetLibrary.discover(roots: AssetLibrary.searchRoots(start: start))
    board.use(library.sounds)
    board.useCasino(directory)
    board.useDeck(DeckSounds.locate())
    board.useVictory(VictorySoundBank.locate())
    board.usesCasino = false
    #expect(board.url(for: "move")?.path.contains("DeckSounds") == true)
    #expect(board.url(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
    board.usesCasino = true
    #expect(board.url(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(board.url(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
    #expect(CasinoSounds.variations(in: directory)["gamewon"] == nil)
}
