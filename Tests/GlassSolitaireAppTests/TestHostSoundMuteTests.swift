import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// The test host is silent by default. Only a board or model that opts in plays sounds.
@Suite(.serialized) @MainActor struct TestHostSoundMuteTests {
    private func makeBoard(runningTests: Bool? = nil) -> SoundBoard {
        let board = SoundBoard(runningTests: runningTests)
        board.useDeck(DeckSounds.locate())
        board.useCasino(CasinoSounds.locate())
        board.useVictory(VictorySoundBank.locate())
        return board
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-test-mute-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"soundEnabled":true}"#.utf8).write(to: directory.appendingPathComponent("profile.json"))
        return directory
    }

    @Test func everyPlaybackPathStaysSilentInTheTestHost() throws {
        try #require(WhatsNewRelease.isRunningTests)
        let board = makeBoard()
        board.enabled = true
        let clip = PlayedClip(event: "move", url: try #require(board.url(for: "move")))

        for name in ["deal01", "dealwaste", "turnwaste", "move", "drop", "droppair", "undo", "redo", "gamewon", "gamewonSpecial"] {
            #expect(board.play(name) == nil, "\(name) played in the test host")
        }
        #expect(board.playDeal(duration: 1.5) == nil)
        board.preview(.victory)
        board.playReversed(clip)
        board.playReversed(nil)
        board.playForward(clip)
        board.playForward(nil)

        #expect(board.enabled)
        #expect(board.lastStartedClip == nil)
        #expect(board.lastDealAudioDuration == nil)
        #expect(board.dealPlayCount == 0)
        #expect(!board.hasReversedCopy(of: clip.url))
        #expect(board.playingPlayerCount == 0)
        #expect(board.peakPlayingPlayerCount == 0)
    }

    @Test func modelStaysSilentWithSoundOnInTheProfile() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        #expect(model.profile.soundEnabled)
        model.performSelectGame("klondike")
        model.newDeal()
        #expect(model.dealAnimationEnabled)
        #expect(model.lastStartedSoundClip == nil)
        #expect(model.lastDealAudioDuration == nil)

        model.setSoundEnabled(true)
        model.dealStock()
        #expect(model.game.history.undoCount == 1)
        #expect(model.recordedSoundClip(atDepth: 1) == nil)
        #expect(model.lastStartedSoundClip == nil)
        model.undo()
        model.redo()
        #expect(model.lastStartedSoundClip == nil)
        // Muting the test host never rewrites the saved preference.
        #expect(try GameStore(directory: directory).loadProfile().soundEnabled)
    }

    @Test func optInPlaysOnlyOnThatBoardAndKeepsTheSoundSwitch() throws {
        let board = makeBoard()
        let other = makeBoard()
        defer { board.stopPlayback() }
        board.allowPlaybackForTesting()

        let clip = try #require(board.play("move"))
        #expect(board.lastStartedClip == clip)
        #expect(other.play("move") == nil)
        board.enabled = false
        #expect(board.play("drop") == nil)
    }

    @Test func optInLetsTheModelPlayAndKeepsTheSoundSwitch() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        model.allowSoundPlaybackForTesting()
        defer { model.setSoundEnabled(false) }
        model.performSelectGame("klondike")
        model.newDeal()
        #expect(model.lastStartedSoundClip?.event == "deal01")
        model.dealStock()
        #expect(model.recordedSoundClip(atDepth: 1)?.event == "dealwaste")

        model.setSoundEnabled(false)
        model.newDeal()
        #expect(model.lastStartedSoundClip == nil)
    }

    @Test func boardOutsideTheTestHostPlaysWithoutOptIn() throws {
        let board = makeBoard(runningTests: false)
        defer { board.stopPlayback() }
        let clip = try #require(board.play("move"))
        #expect(board.lastStartedClip == clip)
    }
}
