import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

/// The test host never opens audible audio. Clips may still start at volume 0 so audio
/// tests keep the same clip, duration and single-voice checks.
@Suite(.serialized) @MainActor struct TestHostSoundMuteTests {
    private func makeBoard() -> SoundBoard {
        let board = SoundBoard()
        board.useDeck(DeckSounds.locate())
        board.useCasino(CasinoSounds.locate())
        board.useVictory(VictorySoundBank.locate())
        return board
    }

    private func makeDirectory(soundEnabled: Bool = true) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-test-mute-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"soundEnabled":\#(soundEnabled ? "true" : "false")}"#.utf8)
            .write(to: directory.appendingPathComponent("profile.json"))
        return directory
    }

    @Test func testHostForcesZeroVolumeOnEveryStartPath() async throws {
        try #require(WhatsNewRelease.isRunningTests)
        SoundBoard.resetAudibleVolumeViolationsUnderTest()
        let board = makeBoard()
        defer { board.stopPlayback() }
        board.enabled = true
        board.settings.masterVolume = 1
        for event in SoundEvent.allCases {
            board.settings.set(SoundEventSettings(enabled: true, volume: 1), for: event, pack: .deck)
        }

        let move = try #require(board.play("move"))
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0)
        #expect(board.audibleVolumeViolations == 0)

        #expect(board.playDeal(duration: 1.5)?.event == "deal01")
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0)

        board.preview(.victory)
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0)

        board.playReversed(move)
        await Task.yield()
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0)

        board.playForward(move)
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0)

        // A victory then a deal exercises the priority fade path at volume 0.
        board.preview(.specialVictory)
        try? await Task.sleep(for: .milliseconds(60))
        #expect(board.playDeal(duration: 2.0)?.event == "deal01")
        try? await Task.sleep(for: .milliseconds(40))
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0 || board.currentPlayerVolume == nil)
        #expect(board.audibleVolumeViolations == 0)
        #expect(SoundBoard.audibleVolumeViolationsUnderTest == 0)
    }

    @Test func audibleVolumeAboveZeroUnderTestIsAFailure() throws {
        try #require(WhatsNewRelease.isRunningTests)
        SoundBoard.resetAudibleVolumeViolationsUnderTest()
        let board = makeBoard()
        defer { board.stopPlayback() }
        board.settings.masterVolume = 1
        _ = board.play("drop")
        // Any non-zero volume left on a player under the test host fails this suite.
        #expect(board.currentPlayerVolume == 0)
        #expect(board.lastAppliedVolume == 0)
        #expect(board.audibleVolumeViolations == 0)
        #expect(SoundBoard.audibleVolumeViolationsUnderTest == 0)
    }

    @Test func modelKeepsClipTrackingWithSoundOnAndZeroVolume() throws {
        let directory = try makeDirectory(soundEnabled: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        #expect(model.profile.soundEnabled)
        model.performSelectGame("klondike")
        model.newDeal()
        #expect(model.dealAnimationEnabled)
        #expect(model.lastStartedSoundClip?.event == "deal01")
        #expect(model.lastDealAudioDuration != nil)
        model.dealStock()
        #expect(model.recordedSoundClip(atDepth: 1)?.event == "dealwaste")
        // Muting the hardware never rewrites the saved preference.
        #expect(try GameStore(directory: directory).loadProfile().soundEnabled)
        #expect(SoundBoard.audibleVolumeViolationsUnderTest == 0)
    }

    @Test func disabledSoundStillStaysSilent() throws {
        let board = makeBoard()
        board.enabled = false
        #expect(board.play("move") == nil)
        #expect(board.playDeal(duration: 1.0) == nil)
        #expect(board.lastStartedClip == nil)
    }

    @Test func fullRequestedVolumeStillStaysAtZeroUnderTheTestHost() throws {
        try #require(WhatsNewRelease.isRunningTests)
        SoundBoard.resetAudibleVolumeViolationsUnderTest()
        let board = makeBoard()
        defer { board.stopPlayback() }
        board.settings.masterVolume = 1
        let clip = try #require(board.play("move"))
        #expect(board.lastStartedClip == clip)
        #expect(board.lastAppliedVolume == 0)
        #expect(board.currentPlayerVolume == 0)
        #expect(board.audibleVolumeViolations == 0)
        #expect(SoundBoard.audibleVolumeViolationsUnderTest == 0)
        board.stopPlayback()
    }
}
