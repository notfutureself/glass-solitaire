import AppKit
import Foundation
import Testing
@testable import GlassSolitaireEngine
@testable import GlassSolitaireApp

private func p2TempDir(_ tag: String) throws -> URL {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("GlassSolitaire-p2-" + tag + "-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@Suite struct P2ProfileQuarantineTests {
    @Test func unreadableProfileIsMovedAsideBeforeDefaultsAreSaved() throws {
        let dir = try p2TempDir("profile")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = GameStore(directory: dir)
        let broken = Data("{ not json".utf8)
        try broken.write(to: dir.appendingPathComponent(GameStore.profileFileName))

        #expect(throws: GameStoreError.self) { try store.loadProfile() }
        store.quarantineProfile()

        let quarantined = dir.appendingPathComponent(GameStore.invalidProfileFileName)
        #expect(FileManager.default.fileExists(atPath: quarantined.path))
        #expect(try Data(contentsOf: quarantined) == broken)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent(GameStore.profileFileName).path))
        let fresh = try store.loadProfile()
        #expect(fresh == PlayerProfile())
    }

    @Test @MainActor func appModelQuarantinesACorruptProfileOnLaunch() throws {
        let dir = try p2TempDir("profile-model")
        defer { try? FileManager.default.removeItem(at: dir) }
        let broken = Data("[1, 2, 3]".utf8)
        try broken.write(to: dir.appendingPathComponent(GameStore.profileFileName))
        let model = AppModel(storeDirectory: dir)
        _ = model
        let quarantined = dir.appendingPathComponent(GameStore.invalidProfileFileName)
        #expect(FileManager.default.fileExists(atPath: quarantined.path))
        #expect(try Data(contentsOf: quarantined) == broken)
    }

    @Test func applicationSupportNeverFallsBackToTheTemporaryFolder() {
        let url = GameStore.applicationSupportDirectory()
        #expect(url.lastPathComponent == GameStore.folderName)
        let temp = FileManager.default.temporaryDirectory.standardizedFileURL.path
        #expect(!url.standardizedFileURL.path.hasPrefix(temp))
        #expect(url.path.contains("Application Support"))
    }
}

@Suite struct P2CardBackPathTests {
    private func makeCardset(_ root: URL, name: String, backs: String, preferred: String) throws -> URL {
        let folder = root.appendingPathComponent("data/cardsets/" + name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let config = """
        PySolFC cardset;7;.png;1;52;0
        \(name); \(name)
        71 96
        1
        \(preferred)
        \(backs)
        """
        try config.write(to: folder.appendingPathComponent("config.txt"), atomically: true, encoding: .utf8)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("01c.png").path, contents: Data([0x89]))
        return folder
    }

    @Test func traversalBackNamesAreRejected() throws {
        let root = try p2TempDir("backs")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try makeCardset(root, name: "ok", backs: "back01.png", preferred: "back01.png")
        #expect(CardsetInfo.isSafeBackName("back01.png", in: folder))
        #expect(!CardsetInfo.isSafeBackName("../secret.png", in: folder))
        #expect(!CardsetInfo.isSafeBackName("../../secret.png", in: folder))
        #expect(!CardsetInfo.isSafeBackName("..", in: folder))
        #expect(!CardsetInfo.isSafeBackName("/etc/passwd", in: folder))
        #expect(!CardsetInfo.isSafeBackName("sub/back.png", in: folder))
        #expect(!CardsetInfo.isSafeBackName(".hidden.png", in: folder))
    }

    @Test func cardsetWithOnlyTraversalBacksIsDroppedAndMixedListKeepsSafeBack() throws {
        let root = try p2TempDir("backs-discover")
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try makeCardset(root, name: "evil", backs: "../../outside.png", preferred: "../../outside.png")
        let mixed = try makeCardset(root, name: "mixed", backs: "../escape.png;good.png", preferred: "../escape.png")
        FileManager.default.createFile(atPath: mixed.appendingPathComponent("good.png").path, contents: Data([0x89]))
        let library = AssetLibrary.discover(roots: [root])
        #expect(library.cardset(id: "evil") == nil)
        let kept = try #require(library.cardset(id: "mixed"))
        #expect(kept.defaultBack == "good.png")
        #expect(!kept.backs.contains("../escape.png"))
        #expect(kept.backURL.deletingLastPathComponent().standardizedFileURL.path == mixed.standardizedFileURL.path)
    }

    @Test func symlinkBackLeavingTheCardsetIsRejected() throws {
        let root = try p2TempDir("backs-link")
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try makeCardset(root, name: "linked", backs: "link.png", preferred: "link.png")
        let outside = root.appendingPathComponent("outside.png")
        FileManager.default.createFile(atPath: outside.path, contents: Data([0x89]))
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("link.png"), withDestinationURL: outside)
        #expect(!CardsetInfo.isSafeBackName("link.png", in: folder))
    }
}

@Suite struct P2DealNumberLimitTests {
    @Test func limitsClampAndAddWithoutOverflow() {
        #expect(DealNumberLimits.clamp(Int.max) == DealNumberLimits.maximum)
        #expect(DealNumberLimits.clamp(Int.min) == 0)
        #expect(DealNumberLimits.clamp(42) == 42)
        #expect(DealNumberLimits.adding(Int.max, 1) == nil)
        #expect(DealNumberLimits.adding(DealNumberLimits.maximum, 1) == nil)
        #expect(DealNumberLimits.adding(0, -1) == nil)
        #expect(DealNumberLimits.adding(5, 1) == 6)
        #expect(DealNumberLimits.incremented(Int.max) == Int.max)
        #expect(DealNumberLimits.incremented(3) == 4)
    }

    @Test func profileDealNumbersAreClamped() throws {
        var profile = PlayerProfile()
        profile.dealNumbers = ["klondike": Int.max, "spider-4": -7, "golf": 12]
        #expect(profile.dealNumber(for: "klondike") == DealNumberLimits.maximum)
        profile.clampDealNumbers()
        #expect(profile.dealNumbers["klondike"] == DealNumberLimits.maximum)
        #expect(profile.dealNumbers["spider-4"] == 0)
        #expect(profile.dealNumbers["golf"] == 12)
        profile.noteDeal(Int.max, for: "golf")
        #expect(profile.dealNumbers["golf"] == DealNumberLimits.maximum)

        let json = #"{"dealNumbers":{"klondike":9223372036854775807}}"#
        var decoded = try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
        decoded.clampDealNumbers()
        #expect(decoded.dealNumber(for: "klondike") == DealNumberLimits.maximum)
    }

    @Test func restoredSessionClampsExtremeDealNumberAndMoveID() throws {
        var game = try #require(GameCatalog.make(id: "klondike", dealNumber: 1))
        var state = game.state
        state.dealNumber = Int.max
        let session = SavedSession(
            gameID: "klondike",
            state: state,
            history: game.history,
            nextMoveID: Int.max,
            elapsedSeconds: 0,
            resultRecorded: false
        )
        #expect(session.apply(to: &game))
        #expect(game.state.dealNumber == DealNumberLimits.maximum)
    }

    @Test func countersSaturateInsteadOfTrapping() throws {
        var stats = GameStats(played: Int.max, won: Int.max, currentStreak: Int.max, bestStreak: 0)
        stats.recordWin(moves: 10, seconds: 10)
        #expect(stats.played == Int.max)
        #expect(stats.won == Int.max)
        var loss = GameStats(played: Int.max)
        loss.recordLoss()
        #expect(loss.played == Int.max)

        var list = SolvableDealList(gameID: "klondike")
        list.advance(past: Int.max)
        #expect(list.nextDeal >= 1)
    }

    @Test @MainActor func dealFieldRejectsIntMaxAndNextDealDoesNotTrap() throws {
        let dir = try p2TempDir("deal")
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(storeDirectory: dir)
        model.selectGame("klondike")
        model.dealField = String(Int.max)
        model.commitDealField()
        #expect(model.game.state.dealNumber <= DealNumberLimits.maximum)

        model.dealField = String(DealNumberLimits.maximum)
        model.commitDealField()
        #expect(model.game.state.dealNumber == DealNumberLimits.maximum)
        #expect(!model.canStepDeal(by: 1))
        model.newDeal()
        #expect(model.game.state.dealNumber == DealNumberLimits.maximum)
    }
}

@Suite struct P2AssetGuardTests {
    @Test @MainActor func oversizedOrHugeImagesAreRejected() throws {
        let dir = try p2TempDir("images")
        defer { try? FileManager.default.removeItem(at: dir) }
        // A normal small PNG passes.
        let small = dir.appendingPathComponent("small.png")
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )
        let png = try #require(rep?.representation(using: .png, properties: [:]))
        try png.write(to: small)
        #expect(CardArt.isAcceptableImage(at: small))
        let art = CardArt()
        #expect(art.image(at: small) != nil)

        // A file larger than the byte limit is refused before decoding.
        let big = dir.appendingPathComponent("big.png")
        try png.write(to: big)
        let handle = try FileHandle(forWritingTo: big)
        try handle.truncate(atOffset: UInt64(CardArt.maxImageFileBytes + 1))
        try handle.close()
        #expect(!CardArt.isAcceptableImage(at: big))
        #expect(CardArt().image(at: big) == nil)

        // Not an image at all.
        let junk = dir.appendingPathComponent("junk.png")
        try Data("hello".utf8).write(to: junk)
        #expect(!CardArt.isAcceptableImage(at: junk))
    }

    @Test @MainActor func oversizedSoundsAreRejected() throws {
        let dir = try p2TempDir("sounds")
        defer { try? FileManager.default.removeItem(at: dir) }
        let wav = dir.appendingPathComponent("move.wav")
        try Data(repeating: 0, count: 64).write(to: wav)
        #expect(SoundBoard.isAcceptableSound(at: wav))
        let handle = try FileHandle(forWritingTo: wav)
        try handle.truncate(atOffset: UInt64(SoundBoard.maxSoundFileBytes + 1))
        try handle.close()
        #expect(!SoundBoard.isAcceptableSound(at: wav))
    }

    @Test func developmentAssetSearchFollowsTheBuildConfiguration() {
        #if DEBUG
        #expect(AssetLibrary.allowsDevelopmentSearch)
        #else
        #expect(!AssetLibrary.allowsDevelopmentSearch)
        #endif
    }
}

@Suite struct P2HelpShortcutTests {
    @Test func rulesNoLongerUseTheStandardHelpShortcut() {
        let rules = MenuCatalog.shortcut(for: .rules)
        #expect(rules?.signature == "opt-cmd-r")
        let signatures = MenuAction.allCases.compactMap { MenuCatalog.shortcut(for: $0)?.signature }
        #expect(!signatures.contains("shift-cmd-/"))
    }
}
