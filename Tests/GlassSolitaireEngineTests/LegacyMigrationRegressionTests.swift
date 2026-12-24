
import Foundation
import Testing
import GlassSolitaireEngine

@Suite("Persistence, Settings & Legacy Migration Regression")
struct LegacyMigrationRegressionTests {
    @Test("Legacy PySol/SanFrancisco JSON profile migrates cleanly to Frisco and new glow presets")
    func legacyProfileJSONMigration() throws {
        let cases: [(legacyCardset: String, expectedCardset: String, legacyGlow: String, expectedGlow: FriscoGlowColor)] = [
            ("builtin", AppearanceID.friscoClassic, "solar", .goldenGate),
            ("sanFrancisco.classic", AppearanceID.friscoClassic, "seaGlass", .theBay),
            ("sanFrancisco.monochrome", AppearanceID.friscoMonochrome, "aqua", .theBay),
            ("sanFrancisco.etched", AppearanceID.friscoEtched, "cloud", .fogCity),
            ("sanFrancisco.layered", AppearanceID.friscoClassic, "custom", .custom),
        ]

        for c in cases {
            let json = """
            {
              "cardsetID": "\(c.legacyCardset)",
              "sanFranciscoGlow": "\(c.legacyGlow)",
              "sanFranciscoCustomGlowHex": "  #aa11bb ",
              "sanFranciscoRayTracing": false,
              "favorites": ["klondike"]
            }
            """
            let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
            #expect(profile.cardsetID == c.expectedCardset)
            #expect(profile.friscoGlow == c.expectedGlow)
            #expect(profile.friscoCustomGlowHex == "#AA11BB")
            #expect(profile.friscoRayTracing == false)
            #expect(profile.favorites == ["klondike"])
        }
    }

    @Test("GameStore.migrateLegacyStoreIfNeeded migrates once and never overwrites an existing Glass Solitaire profile")
    func legacyDirectoryMigration() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("GlassSolitaire-mig-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let legacyDir = root.appendingPathComponent("PySolNative", isDirectory: true)
        let targetDir = root.appendingPathComponent("Glass Solitaire", isDirectory: true)
        try fm.createDirectory(at: legacyDir, withIntermediateDirectories: true)

        let legacyJSON = """
        {
          "cardsetID": "sanFrancisco.monochrome",
          "sanFranciscoGlow": "seaGlass",
          "customTableBackground": "custom-table-background.jpg",
          "favorites": ["spider-1"]
        }
        """
        try Data(legacyJSON.utf8).write(to: legacyDir.appendingPathComponent("profile.json"))
        try Data([0xFF, 0xD8, 0xFF, 0xD9]).write(to: legacyDir.appendingPathComponent("custom-table-background.jpg"))
        let legacyStore = GameStore(directory: legacyDir)
        let sampleGame = try #require(GameCatalog.make(id: "klondike", dealNumber: 7))
        let currentSession = SavedSession(game: sampleGame, elapsedSeconds: 42)
        let prevGame = try #require(GameCatalog.make(id: "freecell", dealNumber: 3))
        let previousSession = SavedSession(game: prevGame, elapsedSeconds: 18)
        try legacyStore.saveSession(currentSession)
        try legacyStore.savePreviousSession(previousSession)

        let migrated = GameStore.migrateLegacyStoreIfNeeded(to: targetDir, legacyDirectories: [legacyDir], fileManager: fm)
        #expect(migrated == true)

        let store = GameStore(directory: targetDir)
        let loaded = try store.loadProfile()
        #expect(loaded.cardsetID == AppearanceID.friscoMonochrome)
        #expect(loaded.friscoGlow == .theBay)
        #expect(loaded.favorites == ["spider-1"])
        #expect(fm.fileExists(atPath: targetDir.appendingPathComponent("custom-table-background.jpg").path))
        #expect((try store.loadSession())?.gameID == "klondike")
        #expect((try store.loadSession())?.elapsedSeconds == 42)
        #expect((try store.loadPreviousSession())?.gameID == "freecell")
        #expect((try store.loadPreviousSession())?.elapsedSeconds == 18)

        // Second call must be a no-op and preserve any new changes in targetDir
        var updated = loaded
        updated.favorites = ["freecell"]
        try store.saveProfile(updated)
        let secondMigration = GameStore.migrateLegacyStoreIfNeeded(to: targetDir, legacyDirectories: [legacyDir], fileManager: fm)
        #expect(secondMigration == false)
        #expect((try store.loadProfile()).favorites == ["freecell"])
    }

    @Test("Custom #HEX parsing handles valid, whitespace, case, invalid strings, and dark-color luminance floor")
    func customHexParsingAndLuminanceFloor() {
        #expect(FriscoGlowColor.normalizeHex("#f5df4d") == "#F5DF4D")
        #expect(FriscoGlowColor.normalizeHex("  87ced2  ") == "#87CED2")
        #expect(FriscoGlowColor.normalizeHex("#FFF") == nil)
        #expect(FriscoGlowColor.normalizeHex("#GGGGGG") == nil)
        #expect(FriscoGlowColor.normalizeHex("") == nil)

        let darkCore = FriscoGlowColor.customCoreSRGB(fromHex: "#000000")
        #expect(darkCore.x > 0.1)
        #expect(darkCore.y > 0.1)
        #expect(darkCore.z > 0.1)

        let fallback = FriscoGlowColor.customCoreSRGB(fromHex: "not-a-hex")
        #expect(fallback == FriscoGlowColor.goldenGate.coreSRGB)
    }

    @Test("PlayerProfile rejects path traversal in customTableBackground")
    func customBackgroundPathTraversalRejected() throws {
        for bad in ["../secret.jpg", "sub/photo.heic", ""] {
            let json = """
            { "customTableBackground": "\(bad)" }
            """
            let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
            #expect(profile.customTableBackground == nil, "Should reject \(bad)")
        }
        let okJSON = """
        { "customTableBackground": "custom-table-background.heic" }
        """
        let okProfile = try JSONDecoder().decode(PlayerProfile.self, from: Data(okJSON.utf8))
        #expect(okProfile.customTableBackground == "custom-table-background.heic")
    }

    @Test("legacyDirectories only references accessible Application Support paths, not foreign sandbox containers")
    func legacyDirectoriesAreSandboxHonest() {
        let dirs = GameStore.legacyDirectories()
        for url in dirs {
            #expect(!url.path.contains("org.pysolfc.native"), "Must not query unreachable foreign sandbox container: \(url.path)")
        }
    }
}
