import Foundation
import Testing
@testable import GlassSolitaireEngine

@Test func olderProfilesKeepCanvasCardsClassicFeltAndSound() throws {
    let older = #"{"stats":{},"favorites":["golf"],"dealNumbers":{"golf":4}}"#
    let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(older.utf8))
    #expect(profile.cardsetID == AppearanceID.defaultCardset)
    #expect(PlayerProfile().cardsetID == AppearanceID.friscoClassic)
    #expect(profile.tableID == AppearanceID.previousDefaultTable)
    #expect(profile.soundEnabled)
    #expect(profile.soundSet == .deck)
    #expect(profile.language == .system)
    #expect(profile.automaticHints)
    #expect(profile.automaticSolver == false)
    #expect(profile.cardMotion == .overlap)

    var chosen = profile
    chosen.cardsetID = "neo"
    chosen.tableID = AppearanceID.tile("Baize.png")
    chosen.soundEnabled = false
    chosen.soundSet = .casino
    chosen.automaticHints = false
    chosen.cardMotion = .overlap
    let data = try JSONEncoder().encode(chosen)
    let again = try JSONDecoder().decode(PlayerProfile.self, from: data)
    #expect(again == chosen)
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.contains("\"cardsetID\""))
    #expect(text.contains("tile.Baize.png"))
    #expect(text.contains("\"soundEnabled\":false"))
    #expect(text.contains("\"soundSet\":\"casino\""))
    #expect(text.contains("\"automaticHints\":false"))
    #expect(text.contains("\"cardMotion\":\"overlap\""))
}

@Test func frenchCardsetFacesUsePySolFileNames() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-cardsets-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let sample = root.appendingPathComponent("cardsets/sample", isDirectory: true)
    let hanafuda = root.appendingPathComponent("cardsets/hanafuda", isDirectory: true)
    let incomplete = root.appendingPathComponent("cardsets/missing-face", isDirectory: true)
    let classic = root.appendingPathComponent("data/cardsets/classic-gif", isDirectory: true)
    try FileManager.default.createDirectory(at: sample, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: hanafuda, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: incomplete, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: classic, withIntermediateDirectories: true)

    try writeCardset(
        sample,
        config: """
        PySolFC cardset;7;.png;1;52;0
        sample; Sample Cards
        71 96
        1
        back01.png
        back01.png;back02.png
        """
    )
    FileManager.default.createFile(atPath: sample.appendingPathComponent("01c.png").path, contents: Data([0x89]))

    try writeCardset(
        hanafuda,
        config: """
        PySolFC cardset;7;.png;2;48;0
        hana; Hanafuda
        71 96
        0
        back.png
        back.png
        """
    )
    FileManager.default.createFile(atPath: hanafuda.appendingPathComponent("01c.png").path, contents: Data([0x89]))

    try writeCardset(
        incomplete,
        config: """
        PySolFC cardset;7;.png;1;52;0
        missing; Missing Face
        71 96
        0
        back.png
        back.png
        """
    )

    let longName = String(repeating: "N", count: 60)
    try writeCardset(
        classic,
        config: """
        PySol cardset;1
        old;\(longName)
        71 96
        0
        back.gif
        back.gif
        """
    )
    FileManager.default.createFile(atPath: classic.appendingPathComponent("01c.gif").path, contents: Data([0x47]))

    let library = AssetLibrary.discover(roots: [root])
    #expect(library.cardsets.map(\.id) == ["classic-gif", "sample"])
    let cardset = try #require(library.cardset(id: "sample"))
    #expect(cardset.name == "Sample Cards")
    #expect(cardset.fileExtension == ".png")
    #expect(cardset.faceURL(rank: .ace, suit: .clubs).lastPathComponent == "01c.png")
    #expect(cardset.faceURL(rank: .king, suit: .spades).lastPathComponent == "13s.png")
    #expect(cardset.faceURL(rank: .ace, suit: .hearts).lastPathComponent == "01h.png")
    #expect(cardset.faceURL(rank: .ten, suit: .diamonds).lastPathComponent == "10d.png")
    #expect(cardset.backURL.lastPathComponent == "back01.png")
    #expect(library.cardset(id: AppearanceID.builtinCardset) == nil)
    #expect(library.cardset(id: AppearanceID.classicCardset) == nil)
    #expect(library.cardset(id: "hanafuda") == nil)
    #expect(library.cardset(id: "missing-face") == nil)

    let gif = try #require(library.cardset(id: "classic-gif"))
    #expect(gif.fileExtension == ".gif")
    #expect(gif.name.count == 50)
    #expect(gif.faceURL(rank: .ace, suit: .clubs).lastPathComponent == "01c.gif")
}

@Test func tilesAndSoundsFollowTheDataTree() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-tiles-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let tiles = root.appendingPathComponent("data/tiles", isDirectory: true)
    let sounds = root.appendingPathComponent("data/sound", isDirectory: true)
    try FileManager.default.createDirectory(at: tiles.appendingPathComponent("stretch", isDirectory: true), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: tiles.appendingPathComponent("save-aspect", isDirectory: true), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: tiles.appendingPathComponent("save-aspect-4k", isDirectory: true), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: sounds, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("Baize.png").path, contents: Data([0x89]))
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("stretch/Sunset.png").path, contents: Data([0x89]))
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("save-aspect/Cosmos.jpg").path, contents: Data([0xFF]))
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("save-aspect-4k/Green.jpg").path, contents: Data([0xFF]))
    try Data("copyright".utf8).write(to: tiles.appendingPathComponent("COPYRIGHT"))
    FileManager.default.createFile(atPath: sounds.appendingPathComponent("move.wav").path, contents: Data([0x52]))
    FileManager.default.createFile(atPath: sounds.appendingPathComponent("gamewon.wav").path, contents: Data([0x52]))
    FileManager.default.createFile(atPath: sounds.appendingPathComponent("notes.txt").path, contents: Data([0x61]))

    let library = AssetLibrary.discover(roots: [root])
    #expect(library.tiles.first { $0.id == "Baize.png" }?.scale == .tile)
    #expect(library.tiles.first { $0.id == "stretch/Sunset.png" }?.scale == .stretch)
    #expect(library.tiles.first { $0.id == "save-aspect/Cosmos.jpg" }?.scale == .aspect)
    #expect(library.tiles.first { $0.id == "save-aspect-4k/Green.jpg" }?.scale == .aspect)
    #expect(library.tiles.contains { $0.id == "COPYRIGHT" } == false)
    #expect(library.sounds.url(named: "move")?.lastPathComponent == "move.wav")
    #expect(library.sounds.url(named: "gamewon") != nil)
    #expect(library.sounds.url(named: "notes") == nil)
    #expect(AppearanceID.feltRawValue(in: AppearanceID.felt("burgundy")) == "burgundy")
    #expect(AppearanceID.tileRelativePath(in: AppearanceID.tile("Baize.png")) == "Baize.png")
    #expect(library.tile(tableID: AppearanceID.tile("Baize.png"))?.name == "Baize")
}

@Test func installedDataTreeProvidesTilesAndSounds() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("GlassSolitaire-data-\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: root) }
    let data = root.appendingPathComponent("data", isDirectory: true)
    let tiles = data.appendingPathComponent("tiles", isDirectory: true)
    let stretch = tiles.appendingPathComponent("stretch", isDirectory: true)
    let aspect = tiles.appendingPathComponent("save-aspect", isDirectory: true)
    let sound = data.appendingPathComponent("sound", isDirectory: true)
    for dir in [tiles, stretch, aspect, sound] {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    try Data([0x89, 0x50, 0x4E, 0x47]).write(to: tiles.appendingPathComponent("Baize.png"))
    try Data([0x89, 0x50, 0x4E, 0x47]).write(to: stretch.appendingPathComponent("Sunset.png"))
    try Data([0xFF, 0xD8, 0xFF]).write(to: aspect.appendingPathComponent("Cosmos.jpg"))
    for name in ["deal01", "turnwaste", "undo"] {
        try Data("RIFF".utf8).write(to: sound.appendingPathComponent("\(name).wav"))
    }
    let library = AssetLibrary.discover(roots: [root])
    let baize = try #require(library.tiles.first { $0.id == "Baize.png" })
    #expect(baize.scale == .tile)
    let sunset = try #require(library.tiles.first { $0.id == "stretch/Sunset.png" })
    #expect(sunset.scale == .stretch)
    let cosmos = try #require(library.tiles.first { $0.id == "save-aspect/Cosmos.jpg" })
    #expect(cosmos.scale == .aspect)
    #expect(library.sounds.url(named: "deal01") != nil)
    #expect(library.sounds.url(named: "turnwaste") != nil)
    #expect(library.sounds.url(named: "undo") != nil)
}

@Test func classicDeckNamesEveryFrenchCard() throws {
    let rankTokens: [(Rank, String)] = [
        (.ace, "ace"), (.two, "2"), (.three, "3"), (.four, "4"), (.five, "5"),
        (.six, "6"), (.seven, "7"), (.eight, "8"), (.nine, "9"), (.ten, "10"),
        (.jack, "jack"), (.queen, "queen"), (.king, "king")
    ]
    let suitTokens: [(Suit, String)] = [
        (.clubs, "clubs"), (.diamonds, "diamonds"), (.hearts, "hearts"), (.spades, "spades")
    ]
    var expected: Set<String> = []
    for (suit, suitName) in suitTokens {
        for (rank, rankName) in rankTokens {
            let name = "\(rankName)_of_\(suitName).png"
            expected.insert(name)
            #expect(ClassicDeck.fileName(rank: rank, suit: suit) == name)
            #expect(ClassicDeck.faceURL(rank: rank, suit: suit, in: URL(fileURLWithPath: "/deck")).lastPathComponent == name)
        }
    }
    #expect(expected.count == 52)
    #expect(Set(ClassicDeck.allFileNames) == expected)
    #expect(ClassicDeck.allFileNames.count == 52)

    let directory = try #require(ClassicDeck.locate())
    let onDisk = try FileManager.default.contentsOfDirectory(atPath: directory.path)
    for name in expected {
        #expect(onDisk.contains(name))
        let url = directory.appendingPathComponent(name)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }
    for suit in Suit.allCases {
        for rank in Rank.allCases {
            let url = ClassicDeck.faceURL(rank: rank, suit: suit, in: directory)
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
    }

    let temp = FileManager.default.temporaryDirectory
        .appendingPathComponent("classic-bundle-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let planted = temp.appendingPathComponent(ClassicDeck.directoryName, isDirectory: true)
    try FileManager.default.createDirectory(at: planted, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: planted.appendingPathComponent("ace_of_clubs.png").path, contents: Data([0x89]))
    let preferred = try #require(ClassicDeck.locate(bundleResources: temp, searchStarts: [], includeSourceTree: true))
    #expect(preferred.standardizedFileURL.path == planted.standardizedFileURL.path)
    let missing = ClassicDeck.locate(
        bundleResources: URL(fileURLWithPath: "/tmp/pysol-no-such-bundle-\(UUID().uuidString)"),
        searchStarts: [],
        includeSourceTree: false
    )
    #expect(missing == nil)

    var profile = PlayerProfile()
    profile.cardsetID = AppearanceID.classicCardset
    let data = try JSONEncoder().encode(profile)
    let again = try JSONDecoder().decode(PlayerProfile.self, from: data)
    #expect(again.cardsetID == "classic")
    #expect(StringCatalog.text("settings.classicCards", .en) == "Classic")
    #expect(StringCatalog.text("settings.classicCards", .ptBR) == "Clássico")
}

private func writeCardset(_ folder: URL, config: String) throws {
    try config.write(to: folder.appendingPathComponent("config.txt"), atomically: true, encoding: .utf8)
}
