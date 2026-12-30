import AppKit
import Foundation
import Testing
import GlassSolitaireEngine
@testable import GlassSolitaireApp

private func tempDir(_ label: String) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-cc0-sound-\(label)-\(UUID().uuidString)", isDirectory: true)
}

@MainActor private func makeBoard() -> SoundBoard {
    let board = SoundBoard()
    board.allowPlaybackForTesting()
    board.useDeck(DeckSounds.locate())
    board.useCasino(CasinoSounds.locate())
    board.useVictory(VictorySoundBank.locate())
    return board
}

private func samples(_ data: Data) -> [Int16] {
    guard let format = WAVFile.parse(data) else { return [] }
    let start = data.startIndex + format.dataRange.lowerBound
    let frames = format.dataRange.count / format.blockAlign
    var out: [Int16] = []
    for frame in 0..<frames {
        for channel in 0..<format.channels {
            let i = start + frame * format.blockAlign + channel * 2
            out.append(Int16(bitPattern: UInt16(data[i]) | (UInt16(data[i + 1]) << 8)))
        }
    }
    return out
}

@Suite struct CC0SoundEngineTests {
    @Test func reversedStereoWAVKeepsHeaderFramesAndChannels() throws {
        let url = try #require(DeckSounds.locate()).appendingPathComponent("move-1-card-slide.wav")
        let original = try Data(contentsOf: url)
        let format = try #require(WAVFile.parse(original))
        #expect(format.channels == 2)
        #expect(format.bitsPerSample == 16)
        #expect(format.sampleRate == 44100)
        let reversed = try #require(WAVFile.reversed(original))
        #expect(String(decoding: reversed[0..<4], as: UTF8.self) == "RIFF")
        #expect(String(decoding: reversed[8..<12], as: UTF8.self) == "WAVE")
        let reversedFormat = try #require(WAVFile.parse(reversed))
        #expect(reversedFormat.channels == 2)
        #expect(reversedFormat.sampleRate == 44100)
        let frames = try #require(WAVFile.frameCount(original))
        #expect(WAVFile.frameCount(reversed) == frames)
        let a = samples(original)
        let b = samples(reversed)
        #expect(a.count == b.count)
        // First reversed frame is the original last frame, both channels in order.
        #expect(b[0] == a[(frames - 1) * 2])
        #expect(b[1] == a[(frames - 1) * 2 + 1])
        #expect(b[(frames - 1) * 2] == a[0])
        #expect(b[(frames - 1) * 2 + 1] == a[1])
        for frame in 0..<frames {
            #expect(b[frame * 2] == a[(frames - 1 - frame) * 2])
            #expect(b[frame * 2 + 1] == a[(frames - 1 - frame) * 2 + 1])
        }
        // Reversing twice gives the original samples back.
        let twice = samples(try #require(WAVFile.reversed(reversed)))
        #expect(twice == a)
    }

    @Test func everyBundledClipIsReversiblePCM() throws {
        let deck = try #require(DeckSounds.locate())
        let victory = try #require(VictorySoundBank.locate())
        let casino = try #require(CasinoSounds.locate())
        for folder in [deck, victory, casino] {
            let wavs = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "wav" }
            #expect(!wavs.isEmpty)
            for wav in wavs {
                let data = try Data(contentsOf: wav)
                #expect(WAVFile.reversed(data) != nil, "\(wav.lastPathComponent)")
            }
        }
    }

    @Test func legacyClassicPackReadsAsDeck() throws {
        let legacy = #"{"soundSet":"classic","soundEnabled":true}"#
        let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(legacy.utf8))
        #expect(profile.soundSet == .deck)
        let unknown = #"{"soundSet":"something-else"}"#
        #expect(try JSONDecoder().decode(PlayerProfile.self, from: Data(unknown.utf8)).soundSet == .deck)
        let casino = #"{"soundSet":"casino"}"#
        #expect(try JSONDecoder().decode(PlayerProfile.self, from: Data(casino.utf8)).soundSet == .casino)
        // A profile saved before sound settings existed gets the defaults.
        #expect(profile.soundSettings == SoundSettings())
        #expect(profile.soundSettings.reversedUndoEnabled)
        #expect(profile.soundSettings.masterVolume == 1)
    }

    @MainActor
    @Test func legacyClassicProfileLoadsAndPlaysDeckClips() throws {
        let directory = tempDir("legacy")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"soundSet":"classic"}"#.utf8).write(to: directory.appendingPathComponent("profile.json"))
        let model = AppModel(storeDirectory: directory)
        #expect(model.profile.soundSet == .deck)
        #expect(model.playbackURL(for: "move")?.path.contains("DeckSounds") == true)
    }

    @Test func perEventConfigurationRoundTripsAndMultipliesVolume() throws {
        var settings = SoundSettings()
        settings.masterVolume = 0.5
        settings.reversedUndoEnabled = false
        settings.set(SoundEventSettings(enabled: false, selection: "move-2-card-slide", volume: 0.4), for: .move)
        settings.set(SoundEventSettings(selection: "03-fanfarra-classica", volume: 0.8), for: .victory)
        var profile = PlayerProfile()
        profile.soundSettings = settings
        let data = try JSONEncoder().encode(profile)
        let again = try JSONDecoder().decode(PlayerProfile.self, from: data)
        #expect(again.soundSettings == settings)
        #expect(again.soundSettings.settings(for: .move).enabled == false)
        #expect(again.soundSettings.settings(for: .move).selection == "move-2-card-slide")
        #expect(abs(again.soundSettings.effectiveVolume(for: .move) - 0.2) < 0.0001)
        #expect(abs(again.soundSettings.effectiveVolume(for: .victory) - 0.4) < 0.0001)
        #expect(abs(again.soundSettings.effectiveVolume(for: .drop) - 0.5) < 0.0001)
        #expect(again.soundSettings.reversedUndoEnabled == false)
        // Defaults: see deckDefaultsMatchTheChosenClips.
        #expect(SoundSettings().settings(for: .move).selection == "random")
        #expect(SoundSettings().settings(for: .victory).selection == "06-steeldrum-subindo")
        #expect(SoundSettings().settings(for: .specialVictory).selection == "03-fanfarra-classica")
        #expect(SoundEvent.forClipName("droppair") == .drop)
        #expect(SoundEvent.forClipName("gamewonSpecial") == .specialVictory)
    }

    @MainActor
    @Test func fixedSelectionAndPacksResolveToTheChosenClip() throws {
        let board = makeBoard()
        #expect(board.choices(for: .deal01).count == 3)
        #expect(board.choices(for: .dealwaste).count == 5)
        #expect(board.choices(for: .dealwaste).first?.lastPathComponent == "dealwaste-5-draw-from-stock.wav")
        #expect(!board.choices(for: .deal01).contains { $0.lastPathComponent.hasPrefix("dealwaste") })
        #expect(board.choices(for: .move).count == 2)
        #expect(board.choices(for: .drop).count == 3)
        #expect(board.choices(for: .victory).count == 6)
        board.settings.set(SoundEventSettings(selection: "move-2-card-slide"), for: .move)
        #expect(board.url(for: "move")?.lastPathComponent == "move-2-card-slide.wav")
        #expect(board.url(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
        #expect(board.url(for: "gamewonSpecial")?.lastPathComponent == "03-fanfarra-classica.wav")
        board.settings.set(SoundEventSettings(selection: "random"), for: .victory)
        let picks = Set((0..<30).compactMap { _ in board.url(for: "gamewon")?.lastPathComponent })
        #expect(picks.count > 1)
        board.select(pack: .casino)
        #expect(board.url(for: "move")?.path.contains("CasinoSounds") == true)
        #expect(board.choices(for: .drop).count == 3)
    }

    @MainActor
    @Test func disabledEventsAndMutedSoundStaySilent() throws {
        let board = makeBoard()
        board.settings.set(SoundEventSettings(enabled: false), for: .move)
        #expect(board.play("move") == nil)
        #expect(board.play("drop") != nil)
        board.enabled = false
        #expect(board.play("drop") == nil)
    }

    @MainActor
    @Test func reversedUndoCachesTheReversedClip() throws {
        let board = makeBoard()
        let clip = try #require(board.play("move"))
        #expect(!board.hasReversedCopy(of: clip.url))
        board.playReversed(clip)
        #expect(board.hasReversedCopy(of: clip.url))
        let reversed = try #require(board.reversedCopy(of: clip.url))
        #expect(WAVFile.frameCount(reversed) == WAVFile.frameCount(try Data(contentsOf: clip.url)))
        board.playForward(clip)
    }
}

@Suite struct SpecialVictoryTests {
    @Test func firstWinOfAGameTypeIsSpecial() {
        let stats = GameStats()
        #expect(stats.isSpecialWin(moves: 120, seconds: 300))
    }

    @Test func fewerMovesThanThePreviousWinIsSpecial() {
        var stats = GameStats()
        stats.recordWin(moves: 120, seconds: 300)
        #expect(stats.isSpecialWin(moves: 100, seconds: 300))
        #expect(stats.isSpecialWin(moves: 100, seconds: 400))
    }

    @Test func lessTimeThanThePreviousWinIsSpecial() {
        var stats = GameStats()
        stats.recordWin(moves: 120, seconds: 300)
        #expect(stats.isSpecialWin(moves: 120, seconds: 250))
        #expect(stats.isSpecialWin(moves: 150, seconds: 250))
    }

    @Test func noImprovementPlaysTheNormalWinSound() {
        var stats = GameStats()
        stats.recordWin(moves: 120, seconds: 300)
        #expect(!stats.isSpecialWin(moves: 120, seconds: 300))
        #expect(!stats.isSpecialWin(moves: 130, seconds: 310))
    }

    @Test func previousWinIsTheLastOneNotTheBest() {
        var stats = GameStats()
        stats.recordWin(moves: 100, seconds: 200)
        stats.recordWin(moves: 140, seconds: 320)
        #expect(stats.lastWinMoves == 140)
        #expect(stats.lastWinSeconds == 320)
        // Worse than the best, better than the previous win.
        #expect(stats.isSpecialWin(moves: 130, seconds: 330))
    }

    @Test func olderStatsWithoutLastWinStillDecode() throws {
        let old = #"{"played":5,"won":3,"bestTimeSeconds":200,"fewestMoves":90,"currentStreak":1,"bestStreak":2}"#
        let stats = try JSONDecoder().decode(GameStats.self, from: Data(old.utf8))
        #expect(stats.won == 3)
        #expect(stats.lastWinMoves == nil)
        // Not the first win, and no previous win recorded to beat.
        #expect(!stats.isSpecialWin(moves: 80, seconds: 100))
        var updated = stats
        updated.recordWin(moves: 110, seconds: 250)
        let again = try JSONDecoder().decode(GameStats.self, from: JSONEncoder().encode(updated))
        #expect(again.lastWinMoves == 110)
        #expect(again.lastWinSeconds == 250)
    }
}

@Suite struct DeckDefaultSoundTests {
    @Test func deckDefaultsMatchTheChosenClips() {
        let settings = SoundSettings()
        #expect(settings.settings(for: .deal01, pack: .deck).selection == "deal01-4-full-deal")
        #expect(settings.settings(for: .dealwaste, pack: .deck).selection == "dealwaste-5-draw-from-stock")
        #expect(settings.settings(for: .turnwaste, pack: .deck).selection == "turnwaste-4-card-tap")
        #expect(settings.settings(for: .move, pack: .deck).selection == "random")
        #expect(settings.settings(for: .drop, pack: .deck).selection == "drop-2-card-slap")
        #expect(settings.settings(for: .victory, pack: .deck).selection == "06-steeldrum-subindo")
        #expect(settings.settings(for: .specialVictory, pack: .deck).selection == "03-fanfarra-classica")
        for event in SoundEvent.allCases {
            #expect(settings.settings(for: event, pack: .deck).enabled)
            #expect(settings.settings(for: event, pack: .deck).volume == 1)
        }
    }

    @Test func casinoDefaultsStayRandomWithTheSameWinSounds() {
        let settings = SoundSettings()
        for event in SoundEvent.allCases where !event.isVictory {
            #expect(settings.settings(for: event, pack: .casino).selection == "random")
        }
        #expect(settings.settings(for: .victory, pack: .casino).selection == "06-steeldrum-subindo")
        #expect(settings.settings(for: .specialVictory, pack: .casino).selection == "03-fanfarra-classica")
    }

    @Test func eachPackKeepsItsOwnPerEventChoices() throws {
        var settings = SoundSettings()
        settings.set(SoundEventSettings(selection: "move-1-card-slide"), for: .move, pack: .deck)
        settings.set(SoundEventSettings(enabled: false, selection: "card-slide-7"), for: .move, pack: .casino)
        let again = try JSONDecoder().decode(SoundSettings.self, from: JSONEncoder().encode(settings))
        #expect(again.settings(for: .move, pack: .deck).selection == "move-1-card-slide")
        #expect(again.settings(for: .move, pack: .casino).selection == "card-slide-7")
        #expect(again.settings(for: .move, pack: .casino).enabled == false)
        var reset = again
        reset.resetEvents()
        #expect(reset.settings(for: .move, pack: .deck) == SoundSettings.defaultSettings(for: .move, pack: .deck))
        #expect(reset.settings(for: .deal01, pack: .deck).selection == "deal01-4-full-deal")
        #expect(reset.settings(for: .dealwaste, pack: .casino).selection == "random")
    }

    @Test func choicesSavedBeforePerPackSettingsStillLoadForDeck() throws {
        let old = #"{"masterVolume":0.7,"reversedUndoEnabled":true,"events":{"dealwaste":{"enabled":true,"selection":"dealwaste-2-card-deal","volume":0.5}}}"#
        let settings = try JSONDecoder().decode(SoundSettings.self, from: Data(old.utf8))
        #expect(settings.settings(for: .dealwaste, pack: .deck).selection == "dealwaste-2-card-deal")
        #expect(settings.settings(for: .dealwaste, pack: .casino).selection == "random")
    }

    @MainActor
    @Test func deckDefaultsPlayTheChosenClips() throws {
        let board = SoundBoard()
        board.useDeck(DeckSounds.locate())
        board.useCasino(CasinoSounds.locate())
        board.useVictory(VictorySoundBank.locate())
        #expect(board.url(for: "deal01")?.lastPathComponent == "deal01-4-full-deal.wav")
        #expect(board.url(for: "dealwaste")?.lastPathComponent == "dealwaste-5-draw-from-stock.wav")
        #expect(board.url(for: "turnwaste")?.lastPathComponent == "turnwaste-4-card-tap.wav")
        #expect(board.url(for: "drop")?.lastPathComponent == "drop-2-card-slap.wav")
        #expect(board.url(for: "droppair")?.lastPathComponent == "drop-2-card-slap.wav")
        #expect(board.url(for: "gamewon")?.lastPathComponent == "06-steeldrum-subindo.wav")
        #expect(board.url(for: "gamewonSpecial")?.lastPathComponent == "03-fanfarra-classica.wav")
        let moves = Set((0..<30).compactMap { _ in board.url(for: "move")?.lastPathComponent })
        #expect(moves.count == 2)
    }

    @MainActor
    @Test func resetAndFreshProfilesShowTheDeckDefaults() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-deck-defaults-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        #expect(model.profile.soundSet == .deck)
        #expect(model.soundEventSelectionForDisplay(.deal01) == "deal01-4-full-deal")
        #expect(model.soundEventSelectionForDisplay(.dealwaste) == "dealwaste-5-draw-from-stock")
        #expect(model.soundEventSelectionForDisplay(.turnwaste) == "turnwaste-4-card-tap")
        #expect(model.soundEventSelectionForDisplay(.move) == "random")
        #expect(model.soundEventSelectionForDisplay(.drop) == "drop-2-card-slap")
        model.setSoundEventSelection(.deal01, "deal01-1-card-deal")
        model.resetSoundEvents()
        #expect(model.soundEventSelectionForDisplay(.deal01) == "deal01-4-full-deal")
        model.setSoundSet(.casino)
        #expect(model.soundEventSelectionForDisplay(.dealwaste) == "random")
        #expect(model.playbackURL(for: "dealwaste")?.path.contains("CasinoSounds") == true)
    }
}

@Suite struct DragVersusAutomaticMoveSoundTests {
    /// A Klondike deal where a face-up tableau card can move onto another tableau pile.
    
    @MainActor
    static func findTableauTransfer(_ model: AppModel, area: CGSize) -> (card: CardFrame, destination: CGRect)? {
        let geometry = model.layout(in: area)
        for card in geometry.cards where model.game.state.piles[card.pile].cards[card.index].faceUp {
            let selection = CardSelection(pile: card.pile, index: card.index, count: card.count)
            for other in geometry.cards where other.pile != card.pile && model.game.state.piles[other.pile].cards[other.index].faceUp {
                guard let move = model.accessibilityMove(from: selection, to: .card(other)),
                      move.action.isTransfer, model.game.isLegal(move) else { continue }
                // Prefer a single card so the drop point is unambiguous.
                if card.count == 1 { return (card, other.rect) }
            }
        }
        return nil
    }

    @MainActor
    static func makeKlondike() -> (AppModel, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassSolitaire-drag-sound-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(storeDirectory: directory)
        model.allowSoundPlaybackForTesting()
        model.performSelectGame("klondike")
        // Selecting Klondike while it is already on the table restores its saved deal, which
        // is silent since v2.1.1; New Deal plays the deal sound.
        if model.lastStartedSoundClip == nil { model.newDeal() }
        return (model, directory)
    }

    @MainActor
    @Test func manualDragAndDropPlaysTheDropSlapAndUndoReversesIt() throws {
        let area = CGSize(width: 1200, height: 800)
        var found = false
        for _ in 1...40 where !found {
            let (model, directory) = Self.makeKlondike()
            defer { try? FileManager.default.removeItem(at: directory) }
            model.stepDeal(by: 1)
            model.updateTableArea(area)
            guard let target = Self.findTableauTransfer(model, area: area) else { continue }
            found = true
            model.updateDrag(frame: target.card, translation: CGSize(width: 12, height: 8))
            model.endDrag(at: CGPoint(x: target.destination.midX, y: target.destination.midY), area: area)
            let clip = try #require(model.lastStartedSoundClip)
            #expect(clip.event == "drop")
            #expect(clip.url.path.contains("DeckSounds"))
            #expect(model.recordedSoundClip(atDepth: 1) == clip)
            model.undo()
            // Undo reverses the recorded clip; the board still knows that clip.
            #expect(model.recordedSoundClip(atDepth: 1) == clip)
            #expect(model.game.history.undoCount == 0)
        }
        #expect(found)
    }

    @MainActor
    @Test func doubleClickTransferPlaysTheMoveSlideAndUndoReversesIt() throws {
        let area = CGSize(width: 1200, height: 800)
        var found = false
        for _ in 1...60 where !found {
            let (model, directory) = Self.makeKlondike()
            defer { try? FileManager.default.removeItem(at: directory) }
            model.stepDeal(by: 1)
            model.updateTableArea(area)
            let geometry = model.layout(in: area)
            for card in geometry.cards where card.count == 1 && model.game.state.piles[card.pile].cards[card.index].faceUp {
                guard let move = model.accessibilityPreferredDoubleClick(.card(card)),
                      move.action.isTransfer, model.game.isLegal(move) else { continue }
                found = true
                model.doubleClick(.card(card))
                let clip = try #require(model.lastStartedSoundClip)
                #expect(clip.event == "move")
                #expect(model.recordedSoundClip(atDepth: 1) == clip)
                model.undo()
                #expect(model.game.history.undoCount == 0)
                break
            }
        }
        #expect(found)
    }
}

private extension MoveAction {
    var isTransfer: Bool {
        if case .transfer = self { return true }
        return false
    }
}


@Suite(.serialized) @MainActor struct SingleVoiceSoundTests {
    /// Gives the audio hardware a moment so isPlaying reflects what started.
    static func settle() async {
        try? await Task.sleep(for: .milliseconds(60))
    }

    @Test func boardKeepsAtMostOnePlayerSoundingAcrossEveryPath() async throws {
        let board = makeBoard()
        let started = board.play("deal01")
        try #require(started != nil)
        await Self.settle()
        #expect(board.playingPlayerCount <= 1)

        for name in ["drop", "move", "dealwaste", "turnwaste", "droppair", "undo", "redo"] {
            board.play(name)
            await Self.settle()
            #expect(board.playingPlayerCount <= 1, Comment(rawValue: name))
        }
        // Same clip retriggered.
        board.play("drop")
        board.play("drop")
        await Self.settle()
        #expect(board.playingPlayerCount <= 1)

        // Undo reversed, redo forward.
        let move = board.play("move")
        board.playReversed(move)
        await Self.settle()
        #expect(board.playingPlayerCount <= 1)
        board.playForward(move)
        await Self.settle()
        #expect(board.playingPlayerCount <= 1)

        // Victory, then rapid previews across rows.
        board.play("gamewon")
        await Self.settle()
        #expect(board.playingPlayerCount <= 1)
        board.play("gamewonSpecial")
        for event in SoundEvent.allCases {
            board.preview(event)
            board.preview(event)
        }
        await Self.settle()
        #expect(board.playingPlayerCount <= 1)

        board.stopPlayback()
        #expect(board.playingPlayerCount == 0)
        // Audio really started during the run, so the count checks above were not vacuous.
        #expect(board.peakPlayingPlayerCount == 1)
    }

    @Test func dealAnimationCuesPlayNoDropOverTheNewDealSound() async throws {
        let (model, directory) = DragVersusAutomaticMoveSoundTests.makeKlondike()
        defer { try? FileManager.default.removeItem(at: directory) }
        let deal = try #require(model.lastStartedSoundClip)
        #expect(deal.event == "deal01")
        for _ in 0..<12 {
            model.receiveDealMotionCuesForTesting([.departure, .landing])
            try? await Task.sleep(for: .milliseconds(120))
            #expect(model.lastStartedSoundClip == deal)
        }
    }

    @Test func newDealStopsAPlayingVictoryFanfare() async throws {
        let (model, directory) = DragVersusAutomaticMoveSoundTests.makeKlondike()
        defer { try? FileManager.default.removeItem(at: directory) }
        model.previewSound(.specialVictory)
        await SingleVoiceSoundTests.settle()
        model.newDeal()
        let clip = try #require(model.lastStartedSoundClip)
        #expect(clip.event == "deal01")
    }
}


@Suite(.serialized) @MainActor struct WinningMoveSoundTests {
    /// Klondike with every card but the three black kings on the foundations.
    static func kingsLeft() -> PlayableGame {
        var game = TableauGame(variant: .klondike, dealNumber: 4)
        for index in game.state.piles.indices {
            game.state.piles[index].cards = []
        }
        let foundations = game.layout.foundations
        let columns = game.layout.tableau
        let suits: [Suit] = [.clubs, .diamonds, .hearts, .spades]
        var nextID = 1
        for (offset, suit) in suits.enumerated() {
            var cards: [Card] = []
            let last: Rank = suit == .diamonds ? .king : .queen
            for rank in Rank.allCases where rank <= last {
                cards.append(Card(id: nextID, suit: suit, rank: rank, faceUp: true))
                nextID += 1
            }
            game.state.piles[foundations[offset]].cards = cards
            game.state.piles[foundations[offset]].suit = suit
        }
        game.state.piles[columns[0]].cards = [Card(id: 100, suit: .clubs, rank: .king, faceUp: true)]
        game.state.piles[columns[1]].cards = [Card(id: 101, suit: .hearts, rank: .king, faceUp: true)]
        game.state.piles[columns[2]].cards = [Card(id: 102, suit: .spades, rank: .king, faceUp: true)]
        game.state.won = false
        game.state.moveCount = 12
        return PlayableGame(game: game)
    }

    static func kingFrames(_ model: AppModel, area: CGSize) -> [CardFrame] {
        model.layout(in: area).cards.filter { frame in
            model.game.state.piles[frame.pile].kind == .tableau
                && model.game.state.piles[frame.pile].cards.last?.rank == .king
        }
    }

    @Test func winningMovePlaysOnlyTheVictorySound() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let directory = tempDir("winning-move")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        model.allowSoundPlaybackForTesting()
        model.installGame(Self.kingsLeft())
        let area = CGSize(width: 1200, height: 800)
        model.updateTableArea(area)
        var kings = Self.kingFrames(model, area: area)
        #expect(kings.count == 3)
        // The first two kings are ordinary moves and play a card sound.
        for king in kings.prefix(2) {
            model.doubleClick(.card(king))
            // Past the board's 55 ms repeat throttle, so each move really starts its clip.
            try? await Task.sleep(for: .milliseconds(80))
            let clip = try #require(model.lastStartedSoundClip)
            #expect(clip.event == "move" || clip.event == "drop")
        }
        #expect(!model.game.state.won)
        kings = Self.kingFrames(model, area: area)
        let last = try #require(kings.first)
        model.doubleClick(.card(last))
        #expect(model.game.state.won)
        // The celebration may wait for the flight; give it time.
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, !(model.lastStartedSoundClip?.event.hasPrefix("gamewon") ?? false) {
            try? await Task.sleep(for: .milliseconds(50))
        }
        let clip = try #require(model.lastStartedSoundClip)
        #expect(clip.event == "gamewon" || clip.event == "gamewonSpecial")
    }
}


@Suite(.serialized) @MainActor struct DynamicDealAudioTests {
    @Test func consecutiveRapidDealsNeverDropAudioAndTakePriority() async throws {
        let board = makeBoard()
        // Interrupting an active victory fanfare gives deal top priority without ever exceeding one voice.
        board.preview(.specialVictory)
        await SingleVoiceSoundTests.settle()
        let first = board.playDeal(duration: 2.4)
        #expect(first?.event == "deal01")
        #expect(board.dealPlayCount == 1)
        #expect(board.playingPlayerCount <= 1)

        // Rapid consecutive deals (< 55 ms apart) must never be throttled or dropped.
        for i in 2...8 {
            let clip = board.playDeal(duration: 1.5 + Double(i) * 0.25)
            #expect(clip?.event == "deal01", "Deal \(i) should never be dropped")
            #expect(board.dealPlayCount == i)
            #expect(board.playingPlayerCount <= 1)
        }
        await SingleVoiceSoundTests.settle()
        #expect(board.playingPlayerCount <= 1)
        #expect(board.peakPlayingPlayerCount <= 1)
        board.stopPlayback()
        #expect(board.playingPlayerCount == 0)
    }

    @Test func dealAudioSynthesizerAdaptsShortMediumAndLongDealsCleanly() throws {
        let deck = try #require(DeckSounds.locate())
        let casino = try #require(CasinoSounds.locate())
        let urls = [
            deck.appendingPathComponent("deal01-4-full-deal.wav"),
            deck.appendingPathComponent("deal01-3-dealing-long.wav"),
            deck.appendingPathComponent("deal01-1-card-deal.wav"),
            casino.appendingPathComponent("card-fan-1.wav"),
            casino.appendingPathComponent("cards-pack-take-out-1.wav"),
            casino.appendingPathComponent("cards-pack-take-out-2.wav"),
        ]
        // Short (~1.0 s / ~12 cards), medium (~2.3 s / ~28 cards), long (4.0 s / 52 cards), very long (6.0 s / 104 cards).
        let targets: [TimeInterval] = [1.0, 2.3, 4.0, 6.0]

        for url in urls {
            let source = try Data(contentsOf: url)
            let segments = try #require(DealAudioSynthesizer.analyze(source), "\(url.lastPathComponent)")
            #expect(segments.loopEndFrame > segments.loopStartFrame)
            #expect(segments.tailStartFrame < segments.totalFrames)

            for target in targets {
                let rendered = try #require(
                    DealAudioSynthesizer.synthesize(from: source, targetDuration: target, segments: segments),
                    "\(url.lastPathComponent) @ \(target)s"
                )
                let format = try #require(WAVFile.parse(rendered))
                #expect(format.channels == 2)
                #expect(format.bitsPerSample == 16)
                #expect(format.sampleRate == 44100)

                let actualDuration = try #require(WAVFile.duration(rendered))
                #expect(abs(actualDuration - target) <= 0.05, "\(url.lastPathComponent) @ \(target)s got \(actualDuration)s")

                let pcm = samples(rendered)
                #expect(!pcm.isEmpty)
                // Edge fades ensure the start and end sit right at zero (no start/stop clicks).
                #expect(abs(Int(pcm[0])) <= 16)
                #expect(abs(Int(pcm[pcm.count - 1])) <= 16)
                // Output must contain real audio energy (never silent).
                let peak = pcm.reduce(0) { max($0, abs(Int($1))) }
                #expect(peak > 500, "\(url.lastPathComponent) @ \(target)s was unexpectedly quiet")
            }
        }
    }

    @Test func appModelSyncsDealAudioDurationToShortMediumAndLongGames() async throws {
        await AppKitTurnstile.enter()
        defer { AppKitTurnstile.leave() }
        let directory = tempDir("synced-deal-duration")
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = AppModel(storeDirectory: directory)
        model.allowSoundPlaybackForTesting()
        model.updateTableArea(CGSize(width: 1200, height: 800))

        // Medium deal: Klondike (28 dealt cards, initial game)
        model.newDeal()
        let medAnim = model.estimatedDealAnimationDuration()
        let medAudio = try #require(model.lastDealAudioDuration)
        #expect(abs(medAudio - medAnim) <= 0.06)

        // Short deal: Aces Up (4 dealt cards)
        model.selectGame("aces-up")
        let shortAnim = model.estimatedDealAnimationDuration()
        let shortAudio = try #require(model.lastDealAudioDuration)
        #expect(abs(shortAudio - shortAnim) <= 0.06)

        // Full-deck deal: Baker's Dozen (52 dealt cards)
        model.selectGame("bakers-dozen")
        let longAnim = model.estimatedDealAnimationDuration()
        let longAudio = try #require(model.lastDealAudioDuration)
        #expect(abs(longAudio - longAnim) <= 0.06)

        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            #expect(shortAudio < medAudio)
            #expect(medAudio < longAudio)
        }
    }

    @Test func stoppingPlaybackDuringDealFadeCancelsPendingStart() async throws {
        let board = makeBoard()
        board.preview(.specialVictory)
        await SingleVoiceSoundTests.settle()
        _ = board.playDeal(duration: 2.5)
        // Immediately stop while the 25 ms fade-out handoff is in flight.
        board.stopPlayback()
        #expect(board.playingPlayerCount == 0)
        await SingleVoiceSoundTests.settle()
        #expect(board.playingPlayerCount == 0)
    }
}
